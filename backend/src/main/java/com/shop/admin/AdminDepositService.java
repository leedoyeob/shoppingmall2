package com.shop.admin;

import com.shop.common.AppException;
import com.shop.common.CipherBinding;
import com.shop.common.FieldCrypto;
import com.shop.order.CancelService;
import com.shop.order.DepositMapper;
import com.shop.order.DepositPayService;
import com.shop.order.OrderMapper;
import com.shop.order.PaymentService;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;

import java.time.LocalDateTime;
import java.util.List;

/**
 * 관리자 메뉴 '결제': 무통장 입금 확인 · 계좌로 직접 보내는 환불 · PG 알림(웹훅) 확인.
 *
 * 입금 확인 한 트랜잭션: 결제 잠금 → 은행입금 1행(관리자입력·매칭완료) → 결제상세 승인(입금확인관리자) → 결제완료 처리.
 *   입금 합계가 결제금액보다 적으면 DB가 승인을 막음(-20033). 재고가 모자라면 전체 롤백 → 입금은 그대로 두고 고객에게 연락.
 * 계좌 환불: 고객이 1원 인증한 계좌로 은행에서 보낸 뒤, 송금번호를 넣으면 결제취소 완료 (확인된 계좌가 없으면 DB가 막음 -20534).
 */
@Slf4j
@Service
@RequiredArgsConstructor
public class AdminDepositService {

    private final DepositMapper deposits;
    private final OrderMapper orders;
    private final PaymentService payments;
    private final DepositPayService depositPay;
    private final CancelService cancels;
    private final AdminMapper admins;
    private final AdminActor actor;
    private final FieldCrypto crypto;
    private final com.shop.order.PgReconcileService reconciler;
    private final com.shop.order.ReconMapper recons;

    // ── 무통장 입금 확인

    public List<DepositMapper.WaitingRow> waiting(LoginAdmin a) {
        a.requireView("결제");
        return deposits.findBankWaitingList();
    }

    public void confirm(LoginAdmin a, String orderNo, long amount, String depositorName, LocalDateTime depositedAt, String ip) {
        a.requireDo("결제");
        String name = depositorName == null ? "" : depositorName.trim();
        if (name.isEmpty()) throw bad("통장에 찍힌 입금자 이름을 적어 주세요.");
        if (amount <= 0) throw bad("입금 금액을 확인해 주세요.");
        LocalDateTime at = depositedAt == null ? LocalDateTime.now().withNano(0) : depositedAt.withNano(0);
        if (at.isAfter(LocalDateTime.now().plusMinutes(1))) throw bad("입금 시각이 지금보다 뒤입니다.");
        try {
            actor.run(a.adminId(), ip, () -> {
                OrderMapper.PayState s = orders.lockPayment(orderNo);
                if (s == null) throw new AppException(HttpStatus.NOT_FOUND, "NOT_FOUND", "주문을 찾을 수 없습니다.");
                if (!"주문접수".equals(s.orderStatus())) {
                    throw conflict("DEPOSIT_STATE", "입금을 기다리는 주문이 아닙니다 (" + s.orderStatus() + "). 잘못 들어온 돈이면 고객에게 돌려주세요.");
                }
                DepositMapper.Waiting w = deposits.findWaiting(s.paymentId());
                if (w == null || !"무통장입금".equals(w.payMethod())) throw conflict("DEPOSIT_STATE", "입금을 기다리는 무통장입금 결제가 없습니다.");
                if (amount < w.amount()) {
                    throw conflict("DEPOSIT_SHORT", "입금액(" + String.format("%,d", amount) + "원)이 결제금액(" + String.format("%,d", w.amount())
                            + "원)보다 적습니다. 모자란 금액은 고객에게 연락해 주세요.");
                }
                deposits.insertBankDeposit(w.bankAccountId(), w.paymentDetailId(), amount, name, at, "관리자 입금 확인", a.adminId());
                deposits.approveBank(w.paymentDetailId(), a.adminId());
                payments.complete(s);
                admins.insertLog(a.adminId(), "수정", "결제", "주문번호", orderNo, null, ip);
            });
        } catch (PaymentService.Shortage e) {
            throw conflict("DEPOSIT_SHORTAGE", "결제완료 처리를 못 했습니다: " + e.getMessage() + " 입금은 확인하지 않았습니다. 고객에게 연락해 주세요.");
        }
    }

    // ── 계좌 환불 (무통장입금)

    public record TransferView(long paymentCancelId, String orderNo, String ordererName, long amount, LocalDateTime requestedAt,
                               LocalDateTime refundDueDate, boolean accountReady, String bankName, String accountNo, String holderName,
                               String madeBy, boolean madeByMe) {
    }

    public List<TransferView> transfers(LoginAdmin a, String ip) {
        a.requireView("결제");
        boolean full = a.canDo("결제");   // 송금할 사람만 전체 번호를 봄
        List<TransferView> rows = deposits.findTransferQueue().stream().map(r -> view(r, full, a.adminId())).toList();
        if (full && rows.stream().anyMatch(TransferView::accountReady)) {
            actor.run(a.adminId(), ip, () -> admins.insertLog(a.adminId(), "조회", "결제", "환불계좌", "계좌환불 목록", rows.size(), ip));
        }
        return rows;
    }

    public void transferDone(LoginAdmin a, long paymentCancelId, String transferNo, String ip) {
        a.requireDo("결제");
        String no = transferNo == null ? "" : transferNo.trim();
        if (no.isEmpty() || no.length() > 50) throw bad("은행 송금번호를 적어 주세요.");
        String orderNo = actor.run(a.adminId(), ip, () -> {
            DepositMapper.TransferRow r = deposits.lockTransfer(paymentCancelId);
            if (r == null) throw conflict("TRANSFER_STATE", "보낼 계좌 환불이 아닙니다 (이미 끝났거나 없음).");
            if (!r.accountReady()) throw conflict("TRANSFER_NO_ACCOUNT", "고객이 아직 환불 계좌를 인증하지 않았습니다.");
            if (openAccount(r) == null) {
                log.error("환불계좌 암호문이 이 환불 건({})의 것이 아님: DB에서 바꿔치기됐을 수 있음", paymentCancelId);
                throw conflict("TRANSFER_ACCOUNT_BROKEN", "환불 계좌를 확인할 수 없습니다 (저장된 값이 바뀜). 보내지 말고 고객에게 계좌를 다시 확인해 주세요.");
            }
            deposits.transferDone(paymentCancelId, a.adminId(), no);   // 같은 송금번호 두 번은 DB가 막음 (UQ_PCANCEL_TRANSFER)
            cancels.syncPayStatus(r.orderNo());
            admins.insertLog(a.adminId(), "수정", "결제", "결제취소", String.valueOf(paymentCancelId), null, ip);
            return r.orderNo();
        });
        if (orderNo == null) throw new IllegalStateException();
    }

    // ── PG 알림

    public List<DepositMapper.WebhookRow> webhooks(LoginAdmin a, String status) {
        a.requireView("결제");
        return deposits.findWebhooks(status);
    }

    public DepositPayService.Handled retryWebhook(LoginAdmin a, long id, String ip) {
        a.requireDo("결제");
        DepositPayService.Handled h = depositPay.retryWebhook(id);
        actor.run(a.adminId(), ip, () -> admins.insertLog(a.adminId(), "수정", "결제", "PG알림", String.valueOf(id), null, ip));
        return h;
    }

    /** PG 대사: 마지막 실행 결과 + 미처리 수 + 목록 (status: 미처리 · 불일치 · 전체) */
    public record ReconView(com.shop.order.PgReconcileService.Summary last, com.shop.order.ReconMapper.Counts counts,
                            List<com.shop.order.ReconMapper.ReconRow> rows) {
    }

    public ReconView recon(LoginAdmin a, String status) {
        a.requireView("결제");
        return new ReconView(reconciler.last(), recons.counts(), recons.list(status == null ? "미처리" : status));
    }

    public com.shop.order.PgReconcileService.Summary runRecon(LoginAdmin a, String ip) {
        a.requireDo("결제");
        var s = reconciler.run(a.adminId());
        actor.run(a.adminId(), ip, () -> admins.insertLog(a.adminId(), "등록", "결제", "PG대사", "실행", null, ip));
        return s;
    }

    /** 안 맞은 줄을 확인·조치했다고 닫음 (메모 필수, 닫은 줄은 DB가 못 고치게 막음 -20031) */
    public void resolveRecon(LoginAdmin a, long id, String memo, String ip) {
        a.requireDo("결제");
        actor.run(a.adminId(), ip, () -> {
            if (recons.resolve(id, memo, a.adminId()) != 1) throw new com.shop.common.AppException(org.springframework.http.HttpStatus.CONFLICT, "RECON_DONE", "이미 처리됐거나 없는 대사 줄입니다.");
            admins.insertLog(a.adminId(), "수정", "결제", "PG대사", String.valueOf(id), null, ip);
        });
    }

    /** 이 환불 건에 묶인 암호문이 아니면(다른 행에서 옮겨 옴·고쳐짐) null */
    private String openAccount(DepositMapper.TransferRow r) {
        return crypto.decrypt(r.accountNoEnc(), CipherBinding.refundAccount(r.paymentCancelId(), r.bankCode()));
    }

    private TransferView view(DepositMapper.TransferRow r, boolean full, String me) {
        String no = null;
        if (r.accountNoEnc() != null) {
            String plain = openAccount(r);
            if (plain == null) no = "(확인 불가 · 보내지 마세요)";
            else no = full ? plain : "*".repeat(Math.max(0, plain.length() - 4)) + plain.substring(Math.max(0, plain.length() - 4));
        }
        return new TransferView(r.paymentCancelId(), r.orderNo(), r.ordererName(), r.amount(), r.requestedAt(), r.refundDueDate(),
                r.accountReady(), r.bankName(), no, r.holderName(), madeBy(r.createdBy()), me.equals(r.createdBy()));
    }

    /** 누가 만든 환불인지 (화면용): 고객 신청 · 시스템 · 관리자 아이디. 만든 관리자는 송금 승인 못 함 (요청·승인 분리, DB -20611) */
    private static String madeBy(String createdBy) {
        if (createdBy == null) return "-";
        if (createdBy.startsWith("member:") || createdBy.startsWith("guest:")) return "고객 신청";
        if ("SYSTEM".equals(createdBy)) return "시스템";
        return createdBy;
    }

    private static AppException bad(String m) {
        return new AppException(HttpStatus.BAD_REQUEST, "VALIDATION", m);
    }

    private static AppException conflict(String code, String m) {
        return new AppException(HttpStatus.CONFLICT, code, m);
    }
}

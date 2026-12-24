package com.shop.order;

import com.shop.common.AppException;
import com.shop.common.CipherBinding;
import com.shop.common.FieldCrypto;
import com.shop.common.NotFoundException;
import com.shop.config.ShopProperties;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.support.TransactionTemplate;

import java.security.SecureRandom;
import java.time.LocalDateTime;
import java.util.List;
import java.util.UUID;

/**
 * 가상계좌·무통장입금으로 낸 돈을 돌려받을 계좌 (1원 인증).
 *
 * ① 요청: 은행·계좌번호·예금주 → 돌려줄 환불(결제취소 '요청')마다 계좌인증요청 1행 → 1원 송금(입금자 칸에 확인 코드 4자리) → 송금완료
 * ② 확인: 고객이 통장에서 본 코드를 넣음 → 맞으면 인증완료. 은행이 알려 준 예금주가 주문자와 같아야 함 (다른 사람 계좌는 고객센터: 그 사람 본인확인이 필요해서)
 *    → 환불계좌 1행씩 (DB가 인증 결과와 같은 계좌인지 확인, -20531)
 * ③ 가상계좌: PG 취소로 바로 환불 / 무통장입금: 관리자가 송금하고 송금번호를 넣으면 완료 (AdminDepositService)
 * 코드는 10분 안에, 5번 틀리면 실패 → 처음부터 다시. 모든 단계는 계좌인증이력에 남음.
 */
@Service
@RequiredArgsConstructor
public class RefundAccountService {

    private static final int VALID_MINUTES = 10;
    private static final int MAX_TRIES = 5;

    private final DepositMapper deposits;
    private final BankClient bank;
    private final FieldCrypto crypto;
    private final RefundRunner refunds;
    private final CancelService cancels;
    private final TransactionTemplate tx;
    private final ShopProperties props;
    private final SecureRandom random = new SecureRandom();

    /** 주문 상세 화면: 계좌로 돌려줄 환불과 진행 중 인증 */
    public record Info(List<DepositMapper.PendingRefund> pending, boolean needAccount, long waitingAmount, Verifying verifying) {
    }

    public record Verifying(String bankName, String maskedAccountNo, String holderName, LocalDateTime expiresAt) {
    }

    public record Requested(Verifying verifying, String devCode) {
    }

    public record Verified(boolean refunded, String message) {
    }

    public Info info(String orderNo) {
        List<DepositMapper.PendingRefund> pending = deposits.findPendingRefunds(orderNo);
        if (pending.isEmpty()) return null;
        boolean need = pending.stream().anyMatch(p -> !p.accountReady());
        long waiting = pending.stream().mapToLong(DepositMapper.PendingRefund::amount).sum();
        Verifying v = deposits.findOpenVerifies(orderNo, false).stream()
                .filter(o -> "송금완료".equals(o.verifyStatus()) && !o.expired()).findFirst().map(this::view).orElse(null);
        return new Info(pending, need, waiting, v);
    }

    // ── ① 1원 보내기

    public Requested request(Owner owner, String orderNo, String bankCode, String accountNo, String holderName, String ip) {
        String no = accountNo == null ? "" : accountNo.replaceAll("[\\s-]", "");
        if (!no.matches("\\d{10,16}")) throw bad("계좌번호는 숫자 10~16자리로 적어 주세요.");
        String holder = holderName == null ? "" : holderName.trim();
        if (holder.isEmpty() || holder.length() > 50) throw bad("예금주를 50자 안으로 적어 주세요.");
        if (deposits.banks().stream().noneMatch(b -> b.code().equals(bankCode))) throw bad("은행을 골라 주세요.");

        String code = String.format("%04d", random.nextInt(10_000));
        String memo = "쇼핑" + code;
        String hash = crypto.accountHash(bankCode, no);
        String actor = owner.isGuest() ? "비회원" : "회원";
        String[] failed = new String[1];
        tx.executeWithoutResult(st -> {
            ownedOrder(owner, orderNo);
            List<DepositMapper.PendingRefund> todo = deposits.findPendingRefunds(orderNo).stream().filter(p -> !p.accountReady()).toList();
            if (todo.isEmpty()) throw new AppException(HttpStatus.CONFLICT, "REFUND_NONE", "환불 계좌가 필요한 환불이 없습니다.");
            // 앞서 하던 인증은 접음 (새 계좌로 다시)
            for (DepositMapper.OpenVerify o : deposits.findOpenVerifies(orderNo, true)) {
                deposits.cancelVerify(o.accountVerifyId(), "취소");
                deposits.insertVerifyHistory(o.accountVerifyId(), "취소", o.verifyStatus(), "취소", null, "성공", null, actor, ip, null);
            }
            List<Long> ids = new java.util.ArrayList<>();
            for (DepositMapper.PendingRefund p : todo) {
                DepositMapper.NewVerify v = DepositMapper.NewVerify.builder().memberId(owner.memberId()).guestId(owner.guestId())
                        .orderNo(orderNo).paymentCancelId(p.paymentCancelId()).bankCode(bankCode)
                        .accountNoEnc(crypto.encrypt(no, CipherBinding.accountVerification(p.paymentCancelId(), owner.memberId(), owner.guestId(), bankCode))).accountHash(hash)
                        .holderName(holder).validMinutes(VALID_MINUTES).idempotencyKey("avr-" + UUID.randomUUID()).by(owner.by()).build();
                deposits.insertVerify(v);
                deposits.insertVerifyHistory(v.getAccountVerifyId(), "요청", null, "요청", null, "성공", null, actor, ip, null);
                ids.add(v.getAccountVerifyId());
            }
            // 1원은 한 번만 보냄 (같은 계좌·같은 코드로 이번 환불을 모두 확인)
            BankClient.Transfer t;
            try {
                t = bank.sendOneWon(bankCode, no, holder, memo);
            } catch (BankClient.NoAccount e) {
                for (long id : ids) {
                    deposits.markVerifyFailed(id, e.getMessage());
                    deposits.insertVerifyHistory(id, "인증실패", "요청", "실패", null, "실패", "NO_ACCOUNT", "인증기관", ip, null);
                }
                failed[0] = e.getMessage();
                return;   // 실패 기록은 남기고 (커밋) 고객에게 알림
            }
            String codeHash = crypto.codeHash("refund-account", code);
            for (long id : ids) {
                deposits.markTransferred(id, codeHash, memo, t.txId(), t.holderName());
                deposits.insertVerifyHistory(id, "송금완료", "요청", "송금완료", null, "성공", null, "인증기관", ip, t.txId());
            }
        });
        if (failed[0] != null) throw new AppException(HttpStatus.CONFLICT, "ACCOUNT_NOT_FOUND", "계좌를 확인하지 못했습니다: " + failed[0]);
        Verifying v = deposits.findOpenVerifies(orderNo, false).stream().findFirst().map(this::view).orElse(null);
        return new Requested(v, props.phone().exposeCode() ? code : null);
    }

    // ── ② 코드 확인 → ③ 환불

    public Verified verify(Owner owner, String orderNo, String code, String ip) {
        String actor = owner.isGuest() ? "비회원" : "회원";
        String typed = code == null ? "" : code.replaceAll("\\s", "");
        String[] error = new String[1];
        List<DepositMapper.PendingRefund> toRun = tx.execute(st -> {
            DepositMapper.OrderOwner o = ownedOrder(owner, orderNo);
            List<DepositMapper.OpenVerify> open = deposits.findOpenVerifies(orderNo, true).stream()
                    .filter(v -> "송금완료".equals(v.verifyStatus())).toList();
            if (open.isEmpty()) throw new AppException(HttpStatus.CONFLICT, "VERIFY_NONE", "먼저 환불 계좌로 1원 보내기를 해 주세요.");
            if (open.getFirst().expired()) {
                for (DepositMapper.OpenVerify v : open) {
                    deposits.cancelVerify(v.accountVerifyId(), "만료");
                    deposits.insertVerifyHistory(v.accountVerifyId(), "만료", "송금완료", "만료", null, "실패", "EXPIRED", "시스템", ip, null);
                }
                error[0] = "확인 시간(" + VALID_MINUTES + "분)이 지났습니다. 1원 보내기를 다시 해 주세요.";
                return null;
            }
            String expected = crypto.codeHash("refund-account", typed);
            if (!expected.equals(open.getFirst().codeHash())) {
                int attempt = open.getFirst().failCount() + 1;
                boolean last = attempt >= MAX_TRIES;
                for (DepositMapper.OpenVerify v : open) {
                    deposits.addVerifyFail(v.accountVerifyId(), "확인 코드 틀림", last);
                    deposits.insertVerifyHistory(v.accountVerifyId(), "코드입력", "송금완료", last ? "실패" : "송금완료", attempt, "실패",
                            "CODE_MISMATCH", actor, ip, null);
                }
                error[0] = last ? "확인 코드를 " + MAX_TRIES + "번 틀렸습니다. 1원 보내기를 다시 해 주세요."
                        : "확인 코드가 맞지 않습니다. (" + attempt + "/" + MAX_TRIES + ")";
                return null;
            }
            DepositMapper.OpenVerify first = open.getFirst();
            boolean same = normalize(first.verifiedHolderName()).equals(normalize(o.ordererName()));
            for (DepositMapper.OpenVerify v : open) {
                deposits.verifyDone(v.accountVerifyId(), same ? "동일" : "불일치");
                deposits.insertVerifyHistory(v.accountVerifyId(), "인증성공", "송금완료", "인증완료", first.failCount() + 1, "성공", null, actor, ip, null);
            }
            if (!same) {
                error[0] = "은행에 등록된 예금주(" + first.verifiedHolderName() + ")가 주문하신 분과 다릅니다. 주문자 본인 명의 계좌를 등록해 주세요. "
                        + "다른 분 계좌로 받으시려면 고객센터로 연락해 주세요.";
                return null;
            }
            for (DepositMapper.OpenVerify v : open) {
                String no = open(v);
                if (no == null) throw new AppException(HttpStatus.CONFLICT, "ACCOUNT_UNREADABLE", "계좌를 다시 확인해야 합니다. 1원 보내기부터 다시 해 주세요.");
                String enc = crypto.encrypt(no, CipherBinding.refundAccount(v.paymentCancelId(), v.bankCode()));   // 이제부터 이 환불 건에 묶임
                deposits.insertRefundAccount(v.paymentCancelId(), v.accountVerifyId(), v.bankCode(), enc, v.accountHash(),
                        v.verifiedHolderName(), owner.by());
            }
            return deposits.findPendingRefunds(orderNo);
        });
        if (toRun == null) throw new AppException(HttpStatus.CONFLICT, "VERIFY_FAILED", error[0]);

        boolean allDone = true, anyBank = false;
        for (DepositMapper.PendingRefund p : toRun) {
            if (!p.accountReady()) continue;
            if ("가상계좌".equals(p.payMethod())) {
                if (refunds.pgCancel(p.paymentCancelId(), p.pgTid(), p.amount(), "환불 계좌 확인 후 환불") != RefundRunner.Outcome.DONE) allDone = false;
            } else {
                anyBank = true;
                allDone = false;
            }
        }
        tx.executeWithoutResult(st -> cancels.syncPayStatus(orderNo));
        String msg = allDone ? "계좌를 확인했고 환불을 마쳤습니다. 은행에 따라 바로 또는 1영업일 안에 들어옵니다."
                : anyBank ? "계좌를 확인했습니다. 3영업일 안에 이 계좌로 보내 드립니다."
                : "계좌는 확인했지만 환불이 늦어지고 있습니다. 3영업일 안에 처리해 드립니다.";
        return new Verified(allDone, msg);
    }

    private DepositMapper.OrderOwner ownedOrder(Owner owner, String orderNo) {
        DepositMapper.OrderOwner o = deposits.lockOrderOwner(orderNo);
        if (o == null || !owner.owns(o.memberId(), o.guestId())) throw new NotFoundException("주문을 찾을 수 없습니다.");
        return o;
    }

    private String open(DepositMapper.OpenVerify o) {
        return crypto.decrypt(o.accountNoEnc(), CipherBinding.accountVerification(o.paymentCancelId(), null, null, o.bankCode()));
    }

    private Verifying view(DepositMapper.OpenVerify o) {
        String plain = open(o);
        String masked = plain == null ? "(확인 불가)" : "*".repeat(Math.max(0, plain.length() - 4)) + plain.substring(Math.max(0, plain.length() - 4));
        return new Verifying(o.bankName(), masked, o.inputHolderName(), o.expiresAt());
    }

    private static String normalize(String s) {
        return s == null ? "" : s.replaceAll("\\s", "");
    }

    private static AppException bad(String message) {
        return new AppException(HttpStatus.BAD_REQUEST, "VALIDATION", message);
    }
}

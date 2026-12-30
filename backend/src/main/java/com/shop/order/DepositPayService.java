package com.shop.order;

import com.shop.common.AppException;
import com.shop.common.NotFoundException;
import javax.crypto.Mac;
import javax.crypto.spec.SecretKeySpec;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.support.TransactionTemplate;
import tools.jackson.databind.ObjectMapper;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.time.LocalDateTime;
import java.util.HexFormat;
import java.util.List;
import java.util.Set;
import java.util.UUID;

import static com.shop.common.AppException.bad;
import static com.shop.common.Texts.trimToNull;

/**
 * 입금으로 내는 결제: 가상계좌 · 무통장입금.
 *
 * 결제 버튼 → 결제상세 '승인대기' (주문은 주문접수 그대로, 재고는 아직 안 뺌) → 입금 확인 때 '승인' + 결제완료 처리(PaymentService.complete)
 *   - 가상계좌: PG가 이 주문 전용 계좌를 발급. 입금되면 PG가 웹훅(VBANK_DEPOSIT)으로 알려 줌 → handleWebhook
 *   - 무통장입금: 쇼핑몰 계좌로 입금 → 관리자가 통장을 보고 은행입금 1건을 맞춤 (AdminDepositService)
 * 결제기한이 지나면 주문이 자동취소되고(PR_AUTO_CANCEL_UNPAID) 남은 승인대기는 입금기한만료로 (OrderJobs)
 *
 * 웹훅: 받은 그대로 PG웹훅 표에 남기고(알림번호로 중복 막음), 서명이 틀리면 '무시'. 처리에 실패하면 '실패' + 이유 → 관리자 화면에 보임.
 */
@Slf4j
@Service
@RequiredArgsConstructor
public class DepositPayService {

    public static final Set<String> METHODS = Set.of("가상계좌", "무통장입금");
    /** 더 많이 입금된 알림의 실패 이유 앞부분 (DepositMapper.xml의 overpaid 조건과 같은 글자) */
    static final String OVER = "입금 초과";
    public static final String VBANK_DEPOSIT = "VBANK_DEPOSIT";

    private final OrderMapper orders;
    private final DepositMapper deposits;
    private final PaymentService payments;
    private final PgClient pg;
    private final VirtualAccounts virtualAccounts;
    private final com.shop.inquiry.InquiryMapper inquiries;
    private final TransactionTemplate tx;
    private final ObjectMapper json;

    @Value("${shop.pg.webhook-secret:}")
    private String webhookSecret;

    public record DepositRequest(String method, String bankCode, String depositorName, String receiptType, String receiptNo,
                                 String idempotencyKey) {
    }

    public record Issued(String orderNo, DepositMapper.DepositInfo deposit, String message) {
    }

    public List<DepositMapper.Bank> banks() {
        return deposits.banks();
    }

    /** 주문서·결제창에 보일 무통장 계좌 (없으면 무통장입금을 숨김) */
    public DepositMapper.ShopAccount shopAccount() {
        return deposits.findShopAccount();
    }

    /** 가상계좌를 쓸 수 있는 결제사인지 · 결제창 공개 키 (가짜 결제사면 null) */
    public boolean virtualAccounts() {
        return pg.virtualAccounts();
    }

    public String windowClientKey() {
        return pg.windowClientKey();
    }

    // ── 입금 계좌 받기

    public Issued issue(Owner owner, String orderNo, DepositRequest req, String ip) {
        if (req.method() == null || !METHODS.contains(req.method())) {
            throw bad("결제수단을 골라 주세요.");
        }
        if ("가상계좌".equals(req.method()) && !pg.virtualAccounts()) throw bad("지금은 가상계좌를 쓸 수 없습니다. 다른 결제수단을 골라 주세요.");
        String depositor = req.depositorName() == null ? "" : req.depositorName().trim();
        if (depositor.isEmpty() || depositor.length() > 50) throw bad("입금자 이름을 50자 안으로 적어 주세요.");
        String receiptType = trimToNull(req.receiptType());
        String receiptNo = req.receiptNo() == null ? "" : req.receiptNo().replaceAll("\\D", "");
        if (receiptType != null) {
            if (!Set.of("소득공제", "지출증빙").contains(receiptType)) throw bad("현금영수증 종류를 확인해 주세요.");
            if (receiptNo.length() < 10 || receiptNo.length() > 13) throw bad("현금영수증 번호(휴대폰 또는 사업자번호)를 확인해 주세요.");
        }
        if ("가상계좌".equals(req.method()) && deposits.banks().stream().noneMatch(b -> b.code().equals(req.bankCode()))) {
            throw bad("입금할 은행을 골라 주세요.");
        }
        tx.executeWithoutResult(st -> {
            OrderMapper.PayState s = ownedLocked(owner, orderNo);
            OrderMapper.PayDetail same = orders.findDetailByKey(req.idempotencyKey());
            if (same != null) {
                if (same.paymentId() != s.paymentId()) throw new AppException(HttpStatus.CONFLICT, "PAY_KEY", "결제 요청 번호가 겹칩니다. 다시 시도해 주세요.");
                return;   // 같은 요청을 다시 보냄 → 이미 만든 입금 계좌를 그대로 보여 줌
            }
            if ("결제완료".equals(s.payStatus())) throw new AppException(HttpStatus.CONFLICT, "PAY_DONE", "이미 결제된 주문입니다.");
            if ("주문취소".equals(s.orderStatus())) throw new AppException(HttpStatus.CONFLICT, "ORDER_CANCELED", "취소된 주문입니다.");
            if (s.expired()) throw new AppException(HttpStatus.CONFLICT, "PAY_EXPIRED", "결제기한이 지났습니다. 다시 주문해 주세요.");
            if (s.pendingCount() > 0) throw new AppException(HttpStatus.CONFLICT, "PAY_PENDING", "결제를 확인하고 있습니다. 잠시 뒤 주문내역을 확인해 주세요.");
            if (deposits.countWaiting(s.paymentId()) > 0) {
                throw new AppException(HttpStatus.CONFLICT, "PAY_WAITING", "입금을 기다리는 결제가 있습니다. 결제수단을 바꾸려면 '결제수단 바꾸기'를 눌러 주세요.");
            }
            if (s.finalAmount() <= 0) throw new AppException(HttpStatus.CONFLICT, "PAY_ZERO", "결제할 금액이 없습니다.");
            payments.precheck(s);

            DepositMapper.NewDeposit.NewDepositBuilder d = DepositMapper.NewDeposit.builder().paymentId(s.paymentId())
                    .idempotencyKey(req.idempotencyKey()).payMethod(req.method()).amount(s.finalAmount()).ip(ip).depositorName(depositor);
            if ("가상계좌".equals(req.method())) {
                // 가짜 PG라 트랜잭션 안에서 부름. 실제 PG면 발급만 되고 저장이 실패해도 그 계좌는 기한이 지나면 없어짐
                PgClient.VirtualAccount va = pg.issueVirtualAccount(req.idempotencyKey(), orderNo, s.finalAmount(), req.bankCode());
                d.pgProvider(pg.provider()).pgTid(va.pgTid()).depositBankCode(req.bankCode()).depositAccountNo(va.accountNo());
            } else {
                DepositMapper.ShopAccount acct = deposits.findShopAccount();
                if (acct == null) throw new AppException(HttpStatus.CONFLICT, "BANK_NONE", "지금은 무통장입금을 받을 계좌가 없습니다. 다른 결제수단을 골라 주세요.");
                d.bankAccountId(acct.bankAccountId());
            }
            deposits.insertDeposit(d.build());   // 실패 5번이면 DB가 막음 (-20017)
            if (receiptType != null) {
                deposits.setReceipt(s.paymentId(), "지출증빙".equals(receiptType) ? "현금영수증지출증빙" : "현금영수증소득공제", receiptNo);
            }
        });
        DepositMapper.DepositInfo info = deposits.findDepositInfo(orderNo);
        return new Issued(orderNo, info, info == null ? "입금 대기 중인 결제가 없습니다." : "아래 계좌로 결제기한 안에 입금해 주세요.");
    }

    /** 입금 대기를 접고 다른 결제수단으로 (승인대기 → 실패·사용자취소) */
    public void changeMethod(Owner owner, String orderNo) {
        tx.executeWithoutResult(st -> {
            OrderMapper.PayState s = ownedLocked(owner, orderNo);
            if (virtualAccounts.close(s.paymentId(), "결제수단 변경") == 0) {
                throw new AppException(HttpStatus.CONFLICT, "PAY_NOT_WAITING", "입금을 기다리는 결제가 없습니다.");
            }
        });
    }

    // ── PG 웹훅

    /** PG가 보내는 알림 본문 (가짜 PG 형식. 실제 PG로 바꾸면 그 형식에 맞춰 이 부분만) */
    public record PgEvent(String eventId, String type, String pgTid, Long amount) {
    }

    public enum WebhookResult { PROCESSED, DUPLICATE, IGNORED, BAD_SIGNATURE, FAILED }

    public record Handled(WebhookResult result, String message) {
    }

    public Handled handleWebhook(String body, String signature) {
        String provider = pg.provider();
        PgEvent ev;
        try {
            ev = json.readValue(body, PgEvent.class);
        } catch (RuntimeException e) {
            throw bad("알림 형식이 맞지 않습니다.");
        }
        if (ev == null || ev.eventId() == null || ev.eventId().isBlank() || ev.type() == null || ev.type().isBlank()) throw bad("알림번호·종류가 없습니다.");
        boolean valid = !webhookSecret.isBlank() && signature != null && MessageDigest.isEqual(sign(body).getBytes(StandardCharsets.UTF_8), signature.trim().getBytes(StandardCharsets.UTF_8));

        // ① 받은 그대로 남김 (서명이 틀리면 바로 '무시')
        Boolean fresh = tx.execute(st -> deposits.insertWebhook(DepositMapper.NewWebhook.builder().provider(provider)
                .eventId(ev.eventId()).eventType(ev.type()).payload(body).signatureValid(valid ? "Y" : "N")
                .status(valid ? "수신" : "무시").processedAt(valid ? null : LocalDateTime.now()).build()) == 1);
        if (!valid) {
            log.warn("PG 웹훅 서명 틀림 event={}", ev.eventId());
            return new Handled(WebhookResult.BAD_SIGNATURE, "서명이 맞지 않습니다.");
        }
        // ② 처리 (같은 알림이 다시 오면: 끝난 것은 그대로, 실패한 것은 다시)
        String[] error = new String[1];
        Long[] detailId = new Long[1];
        String[] overNote = new String[1];   // 더 많이 입금됨 → 관리자에게 보낼 문의 내용
        OrderMapper.PayState[] overOrder = new OrderMapper.PayState[1];
        Handled h;
        try {
            h = tx.execute(st -> {
                DepositMapper.Webhook w = deposits.findWebhook(provider, ev.eventId());
                if (w == null) throw new IllegalStateException("웹훅 행이 없음 " + ev.eventId());
                if (!Set.of("수신", "실패").contains(w.processStatus())) return new Handled(WebhookResult.DUPLICATE, "이미 처리한 알림입니다.");
                if (!VBANK_DEPOSIT.equals(ev.type())) {
                    deposits.webhookDone(w.webhookEventId(), null, "무시");
                    return new Handled(WebhookResult.IGNORED, "처리하지 않는 알림 종류입니다.");
                }
                DepositMapper.TidDetail d = ev.pgTid() == null ? null : deposits.findByTid(provider, ev.pgTid());
                if (d == null) {
                    error[0] = "이 거래번호의 결제가 없음 (" + ev.pgTid() + ")";
                    return null;
                }
                detailId[0] = d.paymentDetailId();
                OrderMapper.PayState s = orders.lockPayment(d.orderNo());
                if ("승인".equals(d.approvalStatus())) {
                    deposits.webhookDone(w.webhookEventId(), d.paymentDetailId(), "처리완료");
                    return new Handled(WebhookResult.DUPLICATE, "이미 입금 확인된 결제입니다.");
                }
                if (!"가상계좌".equals(d.payMethod()) || !"승인대기".equals(d.approvalStatus()) || !"주문접수".equals(s.orderStatus())) {
                    error[0] = "입금을 기다리는 결제가 아님 (결제 " + d.approvalStatus() + ", 주문 " + s.orderStatus() + ") — 들어온 돈은 관리자가 돌려줘야 함";
                    return null;
                }
                long amount = ev.amount() == null ? 0 : ev.amount();
                if (amount < d.amount()) {
                    error[0] = "입금액(" + amount + ")이 결제금액(" + d.amount() + ")보다 적음";
                    return null;
                }
                if (amount > d.amount()) {   // 금액이 같을 때만 결제완료. 많으면 사람이 확인하고 돌려줌
                    error[0] = OVER + ": 입금액(" + amount + ")이 결제금액(" + d.amount() + ")보다 많음 — 들어온 돈은 관리자가 돌려줘야 함";
                    overNote[0] = String.format("[자동 접수] 가상계좌에 결제 금액보다 많이 입금되었습니다. 결제 금액 %,d원 / 입금액 %,d원 / 차액 %,d원. "
                            + "결제완료로 처리하지 않았으니 확인 후 고객에게 안내해 주세요.", d.amount(), amount, amount - d.amount());
                    overOrder[0] = s;
                    return null;
                }
                deposits.approveVbank(d.paymentDetailId(), amount);
                payments.complete(s);
                deposits.webhookDone(w.webhookEventId(), d.paymentDetailId(), "처리완료");
                return new Handled(WebhookResult.PROCESSED, "입금이 확인되어 결제가 완료되었습니다.");
            });
        } catch (RuntimeException e) {
            log.warn("PG 웹훅 처리 실패 event={}", ev.eventId(), e);
            error[0] = e instanceof PaymentService.Shortage ? "결제완료 처리 실패: " + e.getMessage() + " — 들어온 돈은 관리자가 돌려줘야 함"
                    : "처리 오류: " + e.getClass().getSimpleName();
            h = null;
        }
        if (h != null) return h;
        tx.executeWithoutResult(st -> {
            DepositMapper.Webhook w = deposits.findWebhook(provider, ev.eventId());
            deposits.webhookFailed(w.webhookEventId(), detailId[0], error[0]);
            if (overNote[0] != null && Boolean.TRUE.equals(fresh)) {   // 같은 알림이 다시 와도 문의는 한 번만
                OrderMapper.PayState o = overOrder[0];
                var row = new com.shop.inquiry.InquiryMapper.NewRow("주문", o.orderNo(), null, "Y", overNote[0]);
                if (o.memberId() != null) inquiries.insert(o.memberId(), row, "SYSTEM");
                else inquiries.insertGuest(o.guestId(), row);
            }
        });
        log.warn("PG 웹훅 실패로 남김 event={} fresh={} reason={}", ev.eventId(), fresh, error[0]);
        return new Handled(WebhookResult.FAILED, error[0]);
    }

    /** 가짜 PG: 고객이 가상계좌로 입금한 것처럼 PG 웹훅을 만들어 보냄 (실제 돈 없음) */
    public Handled fakeDeposit(Owner owner, String orderNo) {
        if (!pg.test()) throw new NotFoundException("없는 기능입니다.");   // 진짜 결제사면 돈 없이 결제완료가 되므로 막음
        DepositMapper.Waiting w = tx.execute(st -> {
            OrderMapper.PayState s = ownedLocked(owner, orderNo);
            DepositMapper.Waiting x = deposits.findWaiting(s.paymentId());
            if (x == null || !"가상계좌".equals(x.payMethod())) {
                throw new AppException(HttpStatus.CONFLICT, "PAY_NOT_WAITING", "입금을 기다리는 가상계좌가 없습니다.");
            }
            return x;
        });
        String body = json.writeValueAsString(new PgEvent("EVT-" + UUID.randomUUID(), VBANK_DEPOSIT, w.pgTid(), w.amount()));
        Handled h = handleWebhook(body, sign(body));
        if (h.result() == WebhookResult.FAILED) throw new AppException(HttpStatus.CONFLICT, "PAY_DEPOSIT_FAILED", "입금은 들어왔지만 결제를 마치지 못했습니다. 고객센터에서 확인해 드립니다.");
        return h;
    }

    /** 관리자: 실패한 알림을 받은 원문 그대로 다시 처리 (원인을 고친 뒤. 예: 재고를 채움) */
    public Handled retryWebhook(long webhookEventId) {
        String payload = deposits.findWebhookPayload(webhookEventId);
        if (payload == null) throw new AppException(HttpStatus.CONFLICT, "WEBHOOK_STATE", "다시 처리할 수 있는 실패 알림이 아닙니다.");
        return handleWebhook(payload, sign(payload));
    }

    /** HMAC-SHA256(비밀값, 본문) 16진수 — 가짜 PG와 우리 서버가 같은 비밀값을 앎 */
    String sign(String body) {
        if (webhookSecret.isBlank()) throw new AppException(HttpStatus.SERVICE_UNAVAILABLE, "PG_SECRET", "PG 알림 비밀값(PG_WEBHOOK_SECRET)이 없습니다.");
        try {
            Mac mac = Mac.getInstance("HmacSHA256");
            mac.init(new SecretKeySpec(webhookSecret.getBytes(StandardCharsets.UTF_8), "HmacSHA256"));
            return HexFormat.of().formatHex(mac.doFinal(body.getBytes(StandardCharsets.UTF_8)));
        } catch (java.security.GeneralSecurityException e) {
            throw new IllegalStateException(e);
        }
    }

    private OrderMapper.PayState ownedLocked(Owner owner, String orderNo) {
        OrderMapper.PayState s = orders.lockPayment(orderNo);
        if (s == null || !owner.owns(s.memberId(), s.guestId())) throw new NotFoundException("주문을 찾을 수 없습니다.");
        return s;
    }
}

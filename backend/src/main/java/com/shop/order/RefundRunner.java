package com.shop.order;

import com.shop.common.DbRuleError;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.stereotype.Component;
import org.springframework.transaction.support.TransactionTemplate;

/**
 * 결제취소 '요청' 1행을 실제 환불로 (트랜잭션 밖에서 부름).
 *   - 카드·간편결제: PG 승인취소 → 완료 / 실패
 *   - 가상계좌·무통장입금: 돌려줄 계좌가 있어야 함 → '요청'으로 둠 (고객이 환불 계좌를 1원 인증하면 RefundAccountService가 이어서)
 */
@Slf4j
@Component
@RequiredArgsConstructor
public class RefundRunner {

    public enum Outcome { DONE, FAILED, WAITING_ACCOUNT }

    private final ClaimMapper claims;
    private final DepositMapper deposits;
    private final PgClient pg;
    private final TransactionTemplate tx;

    public Outcome run(long paymentCancelId, String pgTid, long amount, String reason) {
        String method = deposits.findCancelPayMethod(paymentCancelId);
        if (DepositPayService.METHODS.contains(method)) return Outcome.WAITING_ACCOUNT;
        return pgCancel(paymentCancelId, pgTid, amount, reason);
    }

    /** PG 승인취소 (가상계좌는 환불 계좌를 확인한 뒤 여기로) */
    public Outcome pgCancel(long paymentCancelId, String pgTid, long amount, String reason) {
        try {
            String cancelTid = pg.cancel(pgTid, amount, reason);
            tx.executeWithoutResult(st -> claims.refundDone(paymentCancelId, cancelTid));
            return Outcome.DONE;
        } catch (RuntimeException e) {
            log.error("PG 승인취소 실패 cancelId={}", paymentCancelId, e);
            tx.executeWithoutResult(st -> claims.refundFailed(paymentCancelId, "PG 승인취소 실패: " + DbRuleError.reason(e)));
            return Outcome.FAILED;
        }
    }

    public static boolean waitsForAccount(String payMethod) {
        return DepositPayService.METHODS.contains(payMethod);
    }
}

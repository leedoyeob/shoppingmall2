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

    /** CHECKING: 결제사 응답이 끊겨 돌려줬는지 모름 → PgRecovery가 같은 번호로 확인 */
    public enum Outcome { DONE, FAILED, WAITING_ACCOUNT, CHECKING }

    private static final int RECORD_TRIES = 3;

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
        String key = claims.findCancelKey(paymentCancelId);
        String cancelTid;
        try {
            cancelTid = pg.cancel(new PgClient.CancelRequest(key, pgTid, amount, reason));
        } catch (PgClient.CancelRejected | PgClient.NotSent e) {
            log.error("PG 승인취소 실패 cancelId={}", paymentCancelId, e);
            tx.executeWithoutResult(st -> claims.refundFailed(paymentCancelId, "PG 승인취소 실패: " + DbRuleError.reason(e)));
            return Outcome.FAILED;
        } catch (RuntimeException e) {   // 돌려줬는지 모름: '실패'로 적으면 다시 눌러 두 번 환불될 수 있음
            log.error("PG 승인취소 응답을 받지 못함 → 조회 cancelId={}", paymentCancelId, e);
            cancelTid = lookup(key, pgTid);
            if (cancelTid == null) return Outcome.CHECKING;
        }
        recordDone(paymentCancelId, cancelTid);
        return Outcome.DONE;
    }

    /**
     * 돈은 이미 돌아감. 여기서 DB 기록이 안 됐다고 '실패'로 남기면 관리자가 환불을 다시 눌러 두 번 돌려주게 됨
     * → 몇 번 더 적어 보고, 그래도 안 되면 '요청' 그대로 둠 (다시 하기 버튼이 안 나옴, PgRecovery가 결제사에 물어 완료로 적음)
     */
    boolean recordDone(long paymentCancelId, String cancelTid) {
        for (int left = RECORD_TRIES - 1; ; left--) {
            try {
                tx.executeWithoutResult(st -> claims.refundDone(paymentCancelId, cancelTid));
                return true;
            } catch (RuntimeException e) {
                if (left > 0) continue;
                log.error("환불은 됐는데 기록하지 못함 — 다시 환불하지 말 것 cancelId={} 결제사취소번호={}", paymentCancelId, cancelTid, e);
                return false;
            }
        }
    }

    private String lookup(String key, String pgTid) {
        try {
            return pg.findCancel(key, pgTid).orElse(null);
        } catch (RuntimeException e) {
            log.warn("결제사 조회도 실패 key={}", key, e);
            return null;
        }
    }

    public static boolean waitsForAccount(String payMethod) {
        return DepositPayService.METHODS.contains(payMethod);
    }
}

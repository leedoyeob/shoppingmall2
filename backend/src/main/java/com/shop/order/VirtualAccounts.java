package com.shop.order;

import com.shop.common.AfterCommit;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.stereotype.Component;

/** 입금 대기를 접을 때: 우리 기록을 접고, 결제사에도 계좌를 닫아 달라고 함 (안 닫으면 다른 수단으로 결제한 뒤 또 입금될 수 있음) */
@Slf4j
@Component
@RequiredArgsConstructor
public class VirtualAccounts {

    private final DepositMapper deposits;
    private final PgClient pg;

    /** 부르는 쪽 트랜잭션 안에서. 접은 건수 (기다리던 것이 없으면 0) */
    public int close(long paymentId, String reason) {
        if (deposits.isOverpaid(paymentId)) {   // 돈이 이미 들어와 있음 → 접고 다른 수단으로 내면 두 번 내게 됨
            throw com.shop.common.AppException.conflict("DEPOSIT_OVER", "결제 금액보다 많이 입금되어 관리자가 확인하고 있습니다. 확인이 끝날 때까지 결제수단을 바꾸거나 취소할 수 없습니다.");
        }
        DepositMapper.Waiting w = deposits.findWaiting(paymentId);
        int n = deposits.failWaiting(paymentId, reason);
        if (n > 0 && w != null && "가상계좌".equals(w.payMethod())) {
            AfterCommit.run(() -> {
                try {
                    pg.closeVirtualAccount(w.pgTid());
                } catch (RuntimeException e) {   // 못 닫아도 늦은 입금은 결제로 치지 않고 'PG알림처리실패'로 남아 관리자가 돌려줌
                    log.error("가상계좌를 닫지 못함 tid={}", w.pgTid(), e);
                }
            });
        }
        return n;
    }
}

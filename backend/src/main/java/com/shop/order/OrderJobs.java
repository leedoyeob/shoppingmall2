package com.shop.order;

import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;

import java.util.HashMap;
import java.util.Map;

/**
 * 10분마다: 결제기한 지난 미결제 주문 자동취소 → 예약 기한 지난 쿠폰 해제 (sql/mysql/03c_rules.sql 주석의 주기)
 * + 받은 날부터 반품 기간이 지난 주문 자동 구매확정 (ConfirmService, 주문마다 자기 트랜잭션).
 * 취소 판단·잠금 순서는 DB 프로시저 PR_AUTO_CANCEL_UNPAID가 함 (주문마다 자기 트랜잭션).
 */
@Slf4j
@Component
@RequiredArgsConstructor
public class OrderJobs {

    private final OrderMapper orders;
    private final ConfirmService confirms;
    private final DepositMapper deposits;

    @Scheduled(fixedDelayString = "${shop.order.job-delay-ms:600000}", initialDelayString = "${shop.order.job-initial-ms:60000}")
    public void cancelUnpaid() {
        try {
            Map<String, Object> p = new HashMap<>();
            orders.autoCancelUnpaid(p);
            Map<String, Object> c = new HashMap<>();
            orders.releaseExpiredCoupons(c);
            int expired = deposits.expireWaitingOfCanceled();   // 자동취소된 주문의 입금 대기 → 입금기한만료
            if (expired > 0) log.info("입금기한만료 {}건", expired);
            if (toInt(p.get("count")) > 0 || toInt(c.get("count")) > 0) {
                log.info("자동취소 {}건, 쿠폰 해제 {}건", p.get("count"), c.get("count"));
            }
        } catch (RuntimeException e) {
            log.error("결제기한 자동취소 실패", e);
        }
    }

    @Scheduled(fixedDelayString = "${shop.order.job-delay-ms:600000}", initialDelayString = "${shop.order.job-initial-ms:90000}")
    public void autoConfirm() {
        try {
            int n = confirms.autoConfirm();
            if (n > 0) log.info("자동 구매확정 {}건", n);
        } catch (RuntimeException e) {
            log.error("자동 구매확정 실패", e);
        }
    }

    private static int toInt(Object o) {
        return o instanceof Number n ? n.intValue() : 0;
    }
}

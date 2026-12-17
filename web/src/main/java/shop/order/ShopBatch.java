package shop.order;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.context.annotation.Configuration;
import org.springframework.scheduling.annotation.EnableScheduling;
import org.springframework.scheduling.annotation.Scheduled;

import shop.Db;

/**
 * 자동 처리 (shop.batch-interval마다, 기본 1분). 주문마다 따로 처리해서 하나가 실패해도 나머지는 계속.
 *   1) 결제 기한이 지난 미결제 주문 자동 취소 (쿠폰 예약 풀기·적립금 복원까지)
 *   2) 배송완료 7일 뒤 자동 구매확정 (적립금 지급)
 *   3) 기간이 지난 쿠폰 만료
 * DB에도 같은 일을 하는 이벤트(EV_ORDER_TIMEOUT)가 있지만 적립금 복원을 안 해서 꺼 둠 → 프로그램이 함
 */
@Configuration
@EnableScheduling
public class ShopBatch {
    private static final Logger log = LoggerFactory.getLogger(ShopBatch.class);
    private final OrderService orders;

    public ShopBatch(OrderService orders) {
        this.orders = orders;
    }

    @Scheduled(initialDelay = 20_000, fixedDelayString = "${shop.batch-interval:60000}")
    public void run() {
        int canceled = 0, confirmed = 0;
        for (String no : orders.overdueOrders()) {
            try {
                orders.cancel(OrderService.Who.auto(), no, "결제 기한이 지나 자동 취소");
                canceled++;
            } catch (RuntimeException e) {
                log.warn("자동 취소 실패 {}: {}", no, Db.friendly(e));
            }
        }
        for (String no : orders.autoConfirmOrders()) {
            try {
                orders.confirm(OrderService.Who.auto(), no);
                confirmed++;
            } catch (RuntimeException e) {
                log.warn("자동 구매확정 실패 {}: {}", no, Db.friendly(e));
            }
        }
        int expired = orders.expireCoupons();
        if (canceled + confirmed + expired > 0) log.info("자동 처리: 결제기한 취소 {}건, 구매확정 {}건, 쿠폰 만료 {}장", canceled, confirmed, expired);
    }
}

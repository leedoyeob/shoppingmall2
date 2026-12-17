package com.shop.order;

import org.junit.jupiter.api.Test;

import java.math.BigDecimal;
import java.util.List;

import static org.junit.jupiter.api.Assertions.assertEquals;

/** DB가 확인하는 합계 식(CK_ODETAIL_PAY, CK_ORDERS_FINAL, TRG_PAY_ORDER_SUMS)에 맞는지 */
class OrderPricingTest {

    private static final BigDecimal SILVER = new BigDecimal("2.50");

    @Test
    void sumsMatchLines() {
        var lines = List.of(new OrderPricing.Line(39_001, false), new OrderPricing.Line(15_000, false), new OrderPricing.Line(5_000, false));
        var r = OrderPricing.of(lines, SILVER, SILVER, false, 1_001, 10_000, 3_000, 3_000, 50_000);
        long g = 0, p = 0, pay = 0, pt = 0;
        for (var l : r.lines()) { g += l.gradeDiscount(); p += l.usedPoint(); pay += l.payAmount(); pt += l.point(); }
        assertEquals(59_001, r.productAmount());
        assertEquals(r.gradeDiscount(), g);
        assertEquals(1_001, p);
        assertEquals(r.productAmount() - g - p, pay);
        assertEquals(r.expectedPoint(), pt);
        assertEquals(r.productAmount() - r.gradeDiscount() - r.usedPoint() + r.deliveryFee() + r.remoteAreaFee(), r.finalAmount());
        assertEquals("기준금액충족", r.freeShippingReason());
        assertEquals(3_000, r.remoteAreaFee());
    }

    @Test
    void gradeDiscountRoundsDownPerLine() {
        // 39,001 × 2.5% = 975.025 → 975, 5,000 → 125 (합계 44,001 < 50,000 이라 배송비 있음)
        var r = OrderPricing.of(List.of(new OrderPricing.Line(39_001, false), new OrderPricing.Line(5_000, false)),
                SILVER, BigDecimal.ZERO, false, 0, 0, 0, 3_000, 50_000);
        assertEquals(975 + 125, r.gradeDiscount());
        assertEquals(3_000, r.deliveryFee());
    }

    @Test
    void pointCannotExceedBalanceOrAmount() {
        var r = OrderPricing.of(List.of(new OrderPricing.Line(10_000, false)), BigDecimal.ZERO, BigDecimal.ONE, false, 0, 50_000, 0, 3_000, 50_000);
        assertEquals(10_000, r.maxUsablePoint());
        var r2 = OrderPricing.of(List.of(new OrderPricing.Line(10_000, false)), BigDecimal.ZERO, BigDecimal.ONE, false, 0, 700, 0, 3_000, 50_000);
        assertEquals(700, r2.maxUsablePoint());
    }

    @Test
    void allPointsLeavesOnlyShipping() {
        var r = OrderPricing.of(List.of(new OrderPricing.Line(7_000, false), new OrderPricing.Line(3_000, false)),
                BigDecimal.ZERO, BigDecimal.ONE, false, 10_000, 10_000, 0, 3_000, 50_000);
        assertEquals(3_000, r.finalAmount());
        assertEquals(0, r.lines().get(0).payAmount());
        assertEquals(0, r.lines().get(1).payAmount());
        assertEquals(0, r.expectedPoint());
    }

    @Test
    void couponsThenGradeThenPoint() {
        // 줄1 39,000 (상품쿠폰 3,000), 줄2 15,000. 주문쿠폰 10% → (36,000 + 15,000) × 10% = 5,100
        var lines = List.of(new OrderPricing.Line(39_000, false, 3_000), new OrderPricing.Line(15_000, false));
        var r = OrderPricing.of(lines, new OrderPricing.CouponRule("정률", 10, null), SILVER, BigDecimal.ONE, false, 500, 10_000, 0, 3_000, 50_000);
        assertEquals(3_000 + 5_100, r.couponDiscount());
        long ic = r.lines().get(0).itemCouponDiscount() + r.lines().get(1).itemCouponDiscount();
        assertEquals(5_100, ic);
        assertEquals(3_000, r.lines().get(0).productCouponDiscount());
        // 등급할인은 쿠폰 뒤 남은 금액 기준: (51,000 − 5,100) × 2.5% 줄마다 버림
        long left0 = 36_000 - r.lines().get(0).itemCouponDiscount(), left1 = 15_000 - r.lines().get(1).itemCouponDiscount();
        assertEquals(left0 * 25 / 1000 + left1 * 25 / 1000, r.gradeDiscount());
        assertEquals(54_000 - r.couponDiscount() - r.gradeDiscount() - 500, r.finalAmount());   // 54,000 ≥ 50,000 무료배송
        long pay = r.lines().stream().mapToLong(OrderPricing.LineResult::payAmount).sum();
        assertEquals(r.productAmount() - r.couponDiscount() - r.gradeDiscount() - r.usedPoint(), pay);
    }

    @Test
    void couponLimits() {
        assertEquals(3_000, OrderPricing.couponDiscount(39_000, "정액", 3_000, null));
        assertEquals(1_000, OrderPricing.couponDiscount(1_000, "정액", 3_000, null));     // 줄 금액을 넘지 않음
        assertEquals(2_000, OrderPricing.couponDiscount(39_000, "정률", 10, 2_000L));     // 최대할인금액
        assertEquals(3_900, OrderPricing.couponDiscount(39_000, "정률", 10, null));
    }
}

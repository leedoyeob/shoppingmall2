package com.shop.order;

import org.junit.jupiter.api.Test;

import static org.junit.jupiter.api.Assertions.*;

class ReturnCalcTest {

    // 줄: 15,000 × 3 (결제 40,001, 적립금 1,001). 기준금액충족 무료배송, 반품비 3,000 / 교환 6,000
    private static final ReturnCalc.Line LINE = new ReturnCalc.Line(3, 0, 40_001, 1_001);

    private static ReturnCalc.Order order(long remaining, boolean whole, long extra) {
        return new ReturnCalc.Order(0, 0, "기준금액충족", 0, 0, 3_000, 50_000, 3_000, 6_000, extra, remaining, whole);
    }

    @Test
    void customerReturnPaysFeeFromRefund() {
        var r = ReturnCalc.of("반품", LINE, 1, false, "환불금차감", order(60_000, false, 0));
        assertEquals(13_333, r.refund());
        assertEquals(333, r.point());
        assertEquals(3_000, r.returnFee());
        assertEquals(0, r.shippingDeduction());            // 남은 60,000 ≥ 50,000
        assertEquals(13_333 - 3_000, r.refundAmount());
        assertEquals("환불금차감", r.feeMethod());
    }

    @Test
    void belowFreeThresholdDeductsBaseFeeAndEnclosedFeeIsNotSubtracted() {
        var r = ReturnCalc.of("반품", LINE, 1, false, "동봉", order(30_000, false, 3_000));
        assertEquals(3_000, r.shippingDeduction());
        assertEquals(3_000, r.remoteReturnFee());           // 제주 회수 추가비
        assertEquals(13_333 - 3_000, r.refundAmount());     // 동봉이라 반품비는 안 뺌
    }

    @Test
    void separatePaymentIsNotSubtracted() {
        var r = ReturnCalc.of("반품", LINE, 1, false, "별도결제", order(60_000, false, 0));
        assertEquals("별도결제", r.feeMethod());
        assertEquals(3_000, r.returnFee());
        assertEquals(13_333, r.refundAmount());            // 카드로 따로 내서 환불금에서 안 뺌
        var x = ReturnCalc.of("교환", LINE, 1, false, "별도결제", order(60_000, false, 3_000));
        assertEquals("별도결제", x.feeMethod());
        assertEquals(6_000 + 6_000, x.returnFee() + x.remoteReturnFee());
        assertEquals("동봉", ReturnCalc.of("교환", LINE, 1, false, "환불금차감", order(60_000, false, 0)).feeMethod());
    }

    @Test
    void sellerFaultIsFreeAndRefundsPaidShipping() {
        var paid = new ReturnCalc.Order(3_000, 0, null, 0, 0, 3_000, 50_000, 3_000, 6_000, 3_000, 30_000, false);
        var r = ReturnCalc.of("반품", LINE, 1, true, "환불금차감", paid);
        assertEquals(0, r.returnFee());
        assertEquals(0, r.remoteReturnFee());
        assertEquals(3_000, r.shippingRefund());
        assertNull(r.feeMethod());
        assertEquals(13_333 + 3_000, r.refundAmount());
    }

    @Test
    void lastReturnOfWholeOrderGivesBackEarlierDeduction() {
        var after = new ReturnCalc.Line(3, 1, 40_001, 1_001);
        var o = new ReturnCalc.Order(0, 0, "기준금액충족", 0, 3_000, 3_000, 50_000, 3_000, 6_000, 0, 0, true);
        var r = ReturnCalc.of("반품", after, 2, false, "환불금차감", o);
        assertEquals(40_001 - 13_333, r.refund());          // 다 돌려주면 줄 결제금액과 정확히 같음
        assertEquals(3_000, r.shippingRefund());
        assertEquals(40_001 - 13_333 + 3_000 - 3_000, r.refundAmount());
    }

    @Test
    void exchangeHasNoRefundAndRoundTripFeeEnclosed() {
        var r = ReturnCalc.of("교환", LINE, 1, false, "환불금차감", order(60_000, false, 3_000));
        assertEquals(0, r.refundAmount());
        assertEquals(6_000, r.returnFee());
        assertEquals(6_000, r.remoteReturnFee());           // 왕복
        assertEquals("동봉", r.feeMethod());
        var seller = ReturnCalc.of("교환", LINE, 1, true, null, order(60_000, false, 3_000));
        assertEquals(0, seller.returnFee() + seller.remoteReturnFee());
    }

    @Test
    void feeLargerThanRefundCannotBeSubtracted() {
        var cheap = new ReturnCalc.Line(1, 0, 2_000, 0);
        assertThrows(ReturnCalc.Invalid.class, () -> ReturnCalc.of("반품", cheap, 1, false, "환불금차감", order(60_000, false, 0)));
        assertEquals(2_000, ReturnCalc.of("반품", cheap, 1, false, "동봉", order(60_000, false, 0)).refundAmount());
    }
}

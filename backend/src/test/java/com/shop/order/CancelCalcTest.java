package com.shop.order;

import org.junit.jupiter.api.Test;

import java.util.List;
import java.util.Map;

import static org.junit.jupiter.api.Assertions.*;

class CancelCalcTest {

    // 줄1: 39,000 × 1 (결제 35,000, 적립금 1,000) / 줄2: 15,000 × 3 (결제 40,001, 적립금 1,001). 기준금액충족 무료배송
    private static final List<CancelCalc.LineState> LINES = List.of(
            new CancelCalc.LineState(1, 1, 0, 1, 39_000, 35_000, 1_000),
            new CancelCalc.LineState(2, 3, 0, 3, 15_000, 40_001, 1_001));
    private static final CancelCalc.OrderState FREE = new CancelCalc.OrderState(0, 0, "기준금액충족", 0, 0, 3_000, 50_000);

    @Test
    void partialCancelSplitsByQuantityAndSumsExactly() {
        var one = CancelCalc.of(LINES, Map.of(2, 1), FREE);
        assertEquals(13_333, one.lines().get(0).refund());      // 40,001 × 1/3 버림
        assertEquals(333, one.restoredPoint());
        assertFalse(one.fullCancel());
        // 남은 상품 39,000 + 30,000 = 69,000 ≥ 50,000 → 배송비 차감 없음
        assertEquals(0, one.shippingDeduction());

        // 같은 줄의 나머지 2개 (앞서 1개 취소)
        var lines2 = List.of(LINES.get(0), new CancelCalc.LineState(2, 3, 1, 2, 15_000, 40_001, 1_001));
        var rest = CancelCalc.of(lines2, Map.of(2, 2), FREE);
        assertEquals(40_001 - 13_333, rest.lines().get(0).refund());   // 다 취소하면 줄 결제금액과 정확히 같음
        assertEquals(1_001 - 333, rest.restoredPoint());
    }

    @Test
    void dropBelowFreeThresholdDeductsBaseFeeOnce() {
        var r = CancelCalc.of(LINES, Map.of(1, 1), FREE);           // 남은 상품 45,000 < 50,000
        assertEquals(3_000, r.shippingDeduction());
        assertEquals(35_000 - 3_000, r.refundAmount());
        var again = CancelCalc.of(LINES, Map.of(1, 1), new CancelCalc.OrderState(0, 0, "기준금액충족", 0, 3_000, 3_000, 50_000));
        assertEquals(0, again.shippingDeduction());                  // 이미 한 번 뺐으면 다시 안 뺌
    }

    @Test
    void fullCancelRefundsShippingAndEarlierDeduction() {
        var paid = new CancelCalc.OrderState(3_000, 3_000, null, 0, 0, 3_000, 50_000);
        var r = CancelCalc.of(LINES, Map.of(1, 1, 2, 3), paid);
        assertTrue(r.fullCancel());
        assertEquals(6_000, r.shippingRefund());
        assertEquals(35_000 + 40_001 + 6_000, r.refundAmount());
        assertEquals(6_000, r.lines().get(0).shippingRefund());      // 배송비는 첫 건에

        // 앞서 1번 줄 취소 때 3,000을 뺐으면 마지막 전체 취소 때 돌려줌
        var after = List.of(new CancelCalc.LineState(1, 1, 1, 0, 39_000, 35_000, 1_000), LINES.get(1));
        var last = CancelCalc.of(after, Map.of(2, 3), new CancelCalc.OrderState(0, 0, "기준금액충족", 0, 3_000, 3_000, 50_000));
        assertEquals(3_000, last.shippingRefund());
        assertEquals(40_001 + 3_000, last.refundAmount());
    }

    @Test
    void rejectsTooManyOrUnknownLines() {
        assertThrows(CancelCalc.Invalid.class, () -> CancelCalc.of(LINES, Map.of(2, 4), FREE));
        assertThrows(CancelCalc.Invalid.class, () -> CancelCalc.of(LINES, Map.of(9, 1), FREE));
        assertThrows(CancelCalc.Invalid.class, () -> CancelCalc.of(LINES, Map.of(), FREE));
    }
}

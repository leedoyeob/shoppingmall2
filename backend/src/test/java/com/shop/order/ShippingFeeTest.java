package com.shop.order;

import org.junit.jupiter.api.Test;

import static org.junit.jupiter.api.Assertions.assertEquals;

/** 방문수령은 늘 이유 방문수령 (DB CK_ORDERS_RECEIPT), 택배는 회원등급 → 무료배송상품 → 기준금액충족 */
class ShippingFeeTest {

    private static ShippingFee.Result fee(boolean grade, boolean freeProduct, long amount, boolean pickup) {
        return ShippingFee.of(grade, freeProduct, amount, pickup, 3000, 50000);
    }

    @Test
    void paid() {
        assertEquals(new ShippingFee.Result(3000, null), fee(false, false, 49999, false));
    }

    @Test
    void thresholdIsInclusive() {
        assertEquals(new ShippingFee.Result(0, "기준금액충족"), fee(false, false, 50000, false));
    }

    @Test
    void priority() {
        assertEquals("회원등급", fee(true, true, 90000, false).freeReason());
        assertEquals("무료배송상품", fee(false, true, 90000, false).freeReason());
        assertEquals("기준금액충족", fee(false, false, 90000, false).freeReason());
    }

    @Test
    void pickupAlwaysPickup() {
        assertEquals(new ShippingFee.Result(0, "방문수령"), fee(false, false, 1000, true));
        assertEquals("방문수령", fee(true, true, 90000, true).freeReason());
        assertEquals("방문수령", fee(false, false, 0, true).freeReason());
    }

    @Test
    void emptySelectionHasNoFee() {
        assertEquals(new ShippingFee.Result(0, null), fee(false, false, 0, false));
    }
}

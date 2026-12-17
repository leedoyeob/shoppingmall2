package com.shop.order;

/**
 * 기본 배송비 계산 (장바구니 예상 금액과 주문서가 같은 규칙을 씀).
 * 설계 (mmd 주문.FREE_SHIPPING_REASON, CHECK CK_ORDERS_FREESHIP):
 *   방문수령이면 늘 무료·이유 방문수령 (DB CK_ORDERS_RECEIPT: 방문수령 ⇔ 이유 방문수령, 2026-12-12).
 *   택배면 무료 이유가 여럿일 때 이 순서로 하나 — 회원등급 → 무료배송상품(포함) → 기준금액충족(할인 전 상품금액 ≥ 기준)
 *   무료면 배송비 0, 유료면 지금 시행 중인 기본 배송비. 도서산간 추가 배송비는 따로(주소가 정해진 뒤, 면제돼도 붙음)
 */
public final class ShippingFee {
    private ShippingFee() {
    }

    public record Result(long fee, String freeReason) {
    }

    /**
     * @param gradeFree         회원 등급의 무료배송여부 = Y (비회원은 false)
     * @param anyFreeProduct    무료배송 상품이 하나라도 들어 있음
     * @param productAmount     할인 전 상품금액 (판매가 + 옵션 추가금) × 수량 합
     * @param pickup            방문수령
     */
    public static Result of(boolean gradeFree, boolean anyFreeProduct, long productAmount, boolean pickup,
                            long baseFee, long freeThreshold) {
        if (pickup) return new Result(0, "방문수령");   // 방문수령이면 이유는 늘 방문수령 (DB CK_ORDERS_RECEIPT)
        if (productAmount <= 0) return new Result(0, null);
        if (gradeFree) return new Result(0, "회원등급");
        if (anyFreeProduct) return new Result(0, "무료배송상품");
        if (productAmount >= freeThreshold) return new Result(0, "기준금액충족");
        return new Result(baseFee, null);
    }
}

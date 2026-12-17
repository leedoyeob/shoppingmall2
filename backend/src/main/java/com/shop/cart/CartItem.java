package com.shop.cart;

import com.fasterxml.jackson.annotation.JsonProperty;

/** 장바구니 한 줄 + 지금 상품 상태 */
public record CartItem(
        Long cartId,
        Long productId,
        Integer optionSeq,
        String productName,
        String colorName,
        String sizeName,
        String imageUrl,        // 그 색 사진, 없으면 대표 사진
        Integer quantity,
        Long unitPrice,         // 지금 1개 가격 (판매가 + 옵션 추가금)
        Long originalUnitPrice, // 정가 + 옵션 추가금
        Long priceWhenAdded,
        String selectedYn,
        String freeShippingYn,
        boolean buyable,        // 상품·옵션 판매중이고 재고 있음
        Integer stockQty,
        String promoLabel) {   // 진행 중 행사: 1+1 (같은 옵션을 같은 수만큼 더 줌) · 특가 (unitPrice가 이미 특가)

    @JsonProperty
    public boolean priceChanged() {
        return priceWhenAdded != null && !priceWhenAdded.equals(unitPrice);
    }

    @JsonProperty
    public boolean stockShort() {
        return buyable && quantity > stockQty;
    }

    /** 주문할 수 있는 줄: 살 수 있고 수량이 재고 안 */
    @JsonProperty
    public boolean orderable() {
        return buyable && !stockShort();
    }

    @JsonProperty
    public boolean selected() {
        return "Y".equals(selectedYn);
    }
}

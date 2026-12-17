package com.shop.product;

/** 상품 목록 한 칸 (고객 화면). 칸 순서 = ProductMapper.xml summaryCols 순서 */
public record ProductSummary(
        Long productId,
        String productName,
        String summary,
        Long originalPrice,
        Long salePrice,
        Integer discountRate,   // 정가 대비 % (할인 없으면 0)
        String productStatus,   // 판매중 / 품절 (판매중지·비매품은 목록에 안 나옴)
        boolean soldOut,        // 상품이 품절이거나 살 수 있는 옵션이 하나도 없음
        Integer colorCount,
        String freeShippingYn,
        Integer reviewCount,
        Double rating,
        String mainImageUrl,
        String hoverImageUrl,   // 마우스를 올리면 보이는 사진 (없으면 null)
        String colors,          // 색 이름을 쉼표로 (카드 아래 색 점)
        boolean isNew,          // 등록 21일 이내
        String promoLabel) {    // 진행 중 행사: 1+1 · 특가 (판매가는 이미 특가) · 없으면 null
}

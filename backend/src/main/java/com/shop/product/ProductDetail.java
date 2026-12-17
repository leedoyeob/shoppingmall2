package com.shop.product;

import java.math.BigDecimal;
import java.time.LocalDateTime;
import java.util.List;

/** 상품 상세 (고객 화면): 상품 + 사진 + 옵션 + 실측 + 함께 볼 상품 + 배송 안내 */
public record ProductDetail(
        Product product,
        List<Image> images,
        List<Option> options,
        List<SizeSpec> sizeSpecs,
        List<ProductSummary> coordinates,   // 함께 코디하기 좋은 상품
        List<ProductSummary> similar,       // 비슷한 상품
        Shipping shipping,
        List<Promo> promotions) {   // 진행 중 행사 (이 상품 1+1·특가 + 사은품). 후기는 GET /api/products/{id}/reviews (쪽 나눔·정렬, ReviewController)

    public record Product(Long productId, Long categoryId, String categoryName, String productName, String summary,
                          String productDesc, Long originalPrice, Long salePrice, Integer discountRate,
                          String productStatus, String freeShippingYn,
                          // 상품정보고시 (전자상거래법)
                          String material, String madeIn, String manufacturer, String madeYm, String careInstruction,
                          String qualityGuarantee, String asPhone,
                          // 모델 착용 정보
                          Integer modelHeight, Integer modelWeight, String modelTopSize, String modelBottomSize,
                          String modelWearSize,
                          Integer reviewCount, Double rating,
                          String productCode, Integer modelShoeSize,
                          Long parentCategoryId, String parentCategoryName, String seasonCode,
                          Long normalPrice) {   // 특가가 아닐 때 판매가 (특가 중이면 salePrice가 특가)
    }

    /** 진행 중 행사. type: 1+1 · 특가 · 사은품(minOrderAmount 이상 사면 giftName 1개) */
    public record Promo(long promotionId, String name, String type, Long specialPrice, Long minOrderAmount, String giftName,
                        LocalDateTime endAt) {
    }

    /** colorName이 null이면 모든 색 공통 사진. imageType: 대표 · 추가 · 컬러 · 상세 */
    public record Image(Integer imageSeq, String imageType, String colorName, String imageUrl, String altText) {
    }

    /** buyable = 상품 판매중 + 옵션 판매중 + 재고 1개 이상 (주문 가능 조건과 같음) */
    public record Option(Integer optionSeq, String colorName, String sizeName, Long addPrice, String optionStatus,
                         boolean buyable, Integer stockLeft, LocalDateTime expectedShipDate, String delayNotice) {
    }

    /** 사이즈 실측 (cm, 해당 없는 칸은 null) */
    public record SizeSpec(String sizeName, BigDecimal totalLength, BigDecimal chest, BigDecimal shoulder, BigDecimal sleeve,
                           BigDecimal waist, BigDecimal thigh, BigDecimal rise, BigDecimal hem) {
    }

    /** 배송 정책(기본)의 고객 안내 값 */
    public record Shipping(Long baseFee, Long freeThreshold, Long returnFee, Long exchangeFee, String returnAddress, String returnPhone,
                           String shippingGuide, String returnGuide) {
    }
}

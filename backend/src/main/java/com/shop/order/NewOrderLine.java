package com.shop.order;

import lombok.Builder;
import lombok.Getter;

/** 주문상세 한 줄. 상품명·옵션명·가격·원가·사진은 주문할 때 값 그대로 남김 */
@Getter
@Builder
public class NewOrderLine {
    private String orderNo;
    private int orderCode;
    private long productId;
    private int optionSeq;
    private String productName;
    private String optionName;
    private String optionCode;
    private String imageUrl;
    private long originalPrice;
    private long optionAddPrice;
    private long salePrice;
    private long unitCost;
    private int quantity;
    private long itemAmount;
    private Long memberCouponId;
    private long productCouponDiscount;
    private long itemCouponDiscount;
    private long itemGradeDiscount;
    private long itemUsedPoint;
    private long itemPayAmount;
    private long itemPoint;
    /** 1+1·사은품 증정 줄 (0원): Y */
    @Builder.Default
    private String bonusYn = "N";
    /** 1+1 증정이면 원래 상품 줄번호 */
    private Integer parentOrderCode;
    /** 증정 근거 행사 (1+1·사은품) */
    private Long promotionId;
    /** 특가로 팔았으면 그 행사 · 특가로 깎인 금액 (줄 전체) */
    private Long specialPromotionId;
    private Long specialDiscount;
}

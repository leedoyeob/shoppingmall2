package com.shop.order;

import lombok.Builder;
import lombok.Getter;

import java.math.BigDecimal;

/** 주문 행 (주문접수). 금액은 OrderPricing 결과, 받는 곳은 주문서 입력값 그대로 */
@Getter
@Builder
public class NewOrder {
    private String orderNo;
    private String requestKey;
    private String entryPath;      // 장바구니 / 바로구매
    private String channel;        // PC웹 / 모바일웹 / 앱
    private String ip;
    private Long memberId;
    private Long guestId;
    private String by;            // 만든사람·고친사람 (member:번호 / GUEST)
    private String ordererName;
    private String ordererPhoneEnc;
    private String ordererPhoneHash;
    private String ordererEmailEnc;
    private String ordererEmailHash;
    private String gradeName;
    private BigDecimal gradeDiscountRate;
    private BigDecimal pointRate;
    private long productAmount;
    private Long orderCouponId;
    private long couponDiscount;
    private long gradeDiscount;
    private long usedPoint;
    private long deliveryFee;
    private String freeShippingReason;
    private long remoteAreaFee;
    private long finalAmount;
    private long expectedPoint;
    private String receiverName;
    private String receiverPhone;
    private String receiptMethod;  // 택배 / 방문수령
    private String zipcode;
    private String roadAddress;
    private String addressDetail;
    private String deliveryMessage;
    private int paymentDueHours;
    private long termsId;
    private String minorYn;
    private String orderMemo;
}

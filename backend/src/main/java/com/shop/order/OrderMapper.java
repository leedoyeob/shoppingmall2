package com.shop.order;

import com.shop.common.Masks;
import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Param;

import java.math.BigDecimal;
import java.time.LocalDate;
import java.time.LocalDateTime;
import java.util.List;

/** 주문서·주문 저장·결제완료 처리. SQL은 mapper/order/OrderMapper.xml, 시각은 DB NOW() */
@Mapper
public interface OrderMapper {

    // ── 주문서

    /** 주문할 옵션 한 줄의 지금 값 (상품·옵션 상태, 가격, 원가, 재고, 그 색 사진) */
    OptionRow findOption(@Param("productId") long productId, @Param("optionSeq") int optionSeq);

    /** 진행 중 사은품 행사 (기준 금액 낮은 것부터) */
    record GiftPromo(long promotionId, String promotionName, long minOrderAmount, long giftProductId, int giftOptionSeq) {
    }

    List<GiftPromo> findActiveGifts();

    String findPromotionName(@Param("id") long id);

    record OptionRow(long productId, int optionSeq, String productName, String colorName, String sizeName, String optionCode,
                     String imageUrl, long unitPrice, long originalUnitPrice, long addPrice, long unitCost,
                     String freeShippingYn, String productStatus, String saleType, String optionStatus, int stockQty,
                     long categoryId, Long parentCategoryId,
                     /** 진행 중 특가 (없으면 null) · 특가로 1개당 깎인 금액 · 진행 중 1+1 (없으면 null) */
                     Long specialPromotionId, long specialUnitDiscount, Long bogoPromotionId) {
        boolean buyable() {
            return "판매".equals(saleType) && "판매중".equals(productStatus) && "판매중".equals(optionStatus) && stockQty > 0;
        }

        /** 사은품으로 줄 수 있는지 (비매품도 됨) */
        boolean giftable() {
            return "판매중".equals(productStatus) && "판매중".equals(optionStatus) && stockQty > 0;
        }

        String optionName() {
            return colorName + " / " + sizeName;
        }
    }

    /** 회원의 장바구니 줄 (주인 조건). 없는 번호는 빠짐 */
    List<CartPick> findCartPicks(@Param("memberId") Long memberId, @Param("guestKey") String guestKey, @Param("cartIds") List<Long> cartIds);

    /** 비회원 장바구니에서 주문한 줄 지우기 (주문을 만들 때. 회원은 결제완료 때 deleteOrderedCartLines) */
    int deleteGuestCartLines(@Param("guestKey") String guestKey, @Param("cartIds") List<Long> cartIds);

    record CartPick(long cartId, long productId, int optionSeq, int quantity) {
    }

    Buyer findBuyer(@Param("memberId") long memberId);

    record Buyer(long memberId, String memberName, String memberPhone, String memberEmail, LocalDate birthDate,
                 String memberStatus, String gradeName, BigDecimal discountRate, BigDecimal pointRate,
                 String gradeFreeShippingYn, long totalPoint, LocalDate today) {
        boolean gradeFree() {
            return "Y".equals(gradeFreeShippingYn);
        }

        /** 만 19세 미만 (생일이 없으면 알 수 없어 N) */
        boolean minor() {
            return birthDate != null && birthDate.plusYears(19).isAfter(today);
        }
    }

    List<Address> findAddresses(@Param("memberId") long memberId);

    record Address(long addressId, String defaultYn, String addressAlias, String receiverName, String zipcode,
                   String baseAddress, String detailAddress, String receiverPhone) {
    }

    /** 지금 시행 중인 주문 안내문 (약관종류 주문고지) */
    Notice findOrderNotice();

    record Notice(long termsId, String termsContent) {
    }

    /** 제주·도서산간 추가 배송비 (DB 함수 FN_REMOTE_FEE, 배송지 바꿀 때 DB가 쓰는 것과 같은 계산) */
    long remoteFee(@Param("zipcode") String zipcode);

    // ── 쿠폰

    /** 지금 쓸 수 있는 내 쿠폰 (사용가능, 만료 전, 쿠폰의 사용 기간 안) */
    List<MyCoupon> findUsableCoupons(@Param("memberId") long memberId);

    /** 주문에 쓸 쿠폰을 잠그고 다시 읽음 (두 주문이 같은 쿠폰을 동시에 잡지 못하게) */
    List<MyCoupon> lockCoupons(@Param("memberId") long memberId, @Param("ids") List<Long> ids);

    record MyCoupon(long memberCouponId, long couponId, String couponName, String holdStatus, java.time.LocalDateTime expiresAt,
                    String targetType, Long targetCategoryId, Long targetProductId, String stackableYn,
                    String discountType, long discountValue, long minOrderAmount, Long maxDiscountAmount, boolean usable) {
        /** 주문 전체에 쓰는 쿠폰 (적용대상 전체). 상품·카테고리 쿠폰은 상품 줄에 */
        public boolean forOrder() {
            return "전체".equals(targetType);
        }

        public boolean stackable() {
            return "Y".equals(stackableYn);
        }

        boolean fits(OptionRow o) {
            return switch (targetType) {
                case "상품" -> targetProductId != null && targetProductId == o.productId();
                case "카테고리" -> targetCategoryId != null && (targetCategoryId == o.categoryId() || targetCategoryId.equals(o.parentCategoryId()));
                default -> true;
            };
        }

        OrderPricing.CouponRule rule() {
            return new OrderPricing.CouponRule(discountType, discountValue, maxDiscountAmount);
        }
    }

    /** 주문 접수 때 잡아 둠 (결제기한까지). 사용가능일 때만 → 1행이어야 함 */
    int reserveCoupon(@Param("id") long memberCouponId, @Param("memberId") long memberId, @Param("orderNo") String orderNo);

    /** 결제완료 때: 이 주문에 잡아 둔 쿠폰을 사용완료로. 바뀐 행 수 */
    int useReservedCoupons(@Param("orderNo") String orderNo);

    /** 이 주문이 쓴 쿠폰 수 (주문쿠폰 + 상품 줄 쿠폰) */
    int countOrderCoupons(@Param("orderNo") String orderNo);

    // ── 주문 저장

    /** YYYYMMDD-NNNNNN (날짜는 DB 시각, 번호는 시퀀스 SEQ_ORDER_NO) */
    String nextOrderNo();

    String findOrderNoByRequestKey(@Param("requestKey") String requestKey, @Param("memberId") long memberId);

    void insertOrder(NewOrder o);

    void insertOrderLine(NewOrderLine l);

    void insertPayment(@Param("orderNo") String orderNo);

    void insertOrderHistory(@Param("orderNo") String orderNo, @Param("before") String before, @Param("after") String after,
                            @Param("actor") String actor, @Param("reason") String reason, @Param("ip") String ip);

    // ── 결제

    /** 결제 행 → 주문 행 순서로 잠금 (결제완료 처리·자동취소와 같은 순서, docs/결제완료_배송생성_트랜잭션.md (1)) */
    PayState lockPayment(@Param("orderNo") String orderNo);

    record PayState(long paymentId, String orderNo, String payStatus, String orderStatus, Long memberId, Long guestId, long finalAmount,
                    long usedPoint, String entryPath, boolean expired, int pendingCount, int failCount) {
    }

    /** 주문 결제의 승인요청이 결과 없이 남아 있는지 */
    boolean isPayChecking(@Param("orderNo") String orderNo);

    PayDetail findDetailByKey(@Param("idempotencyKey") String idempotencyKey);

    record PayDetail(long paymentDetailId, long paymentId, String approvalStatus) {
    }

    void insertPayDetail(NewPayDetail d);

    int approveDetail(@Param("id") long id, @Param("approvalNo") String approvalNo, @Param("pgTid") String pgTid,
                      @Param("maskedCardNo") String maskedCardNo, @Param("cardType") String cardType,
                      @Param("receiptUrl") String receiptUrl, @Param("resultCode") String resultCode);

    int failDetail(@Param("id") long id, @Param("failType") String failType, @Param("reason") String reason,
                   @Param("pgTid") String pgTid, @Param("resultCode") String resultCode);

    // ── 결제완료 처리 (한 트랜잭션)

    int markPaid(@Param("orderNo") String orderNo);

    List<StockLine> findStockLines(@Param("orderNo") String orderNo);

    /** bonus: 1+1·사은품으로 0원에 준 줄 */
    record StockLine(int orderCode, long productId, int optionSeq, int quantity, String productName, String optionName, boolean bonus) {
    }

    Integer lockStock(@Param("productId") long productId, @Param("optionSeq") int optionSeq);

    void insertStockOut(@Param("l") StockLine l, @Param("stockAfter") int stockAfter, @Param("orderNo") String orderNo);

    /** 적립금 잔액 (회원 행을 잠그고 변동 합계로 셈. TRG_POINT_BALANCE와 같은 기준) */
    long lockPointBalance(@Param("memberId") long memberId);

    /** 적립예정 1행 (회원 주문·적립예정금액 > 0, 이미 있으면 0행). 잔액은 그대로 (적립예정은 잔액에 안 넣음) */
    int insertPointPending(@Param("orderNo") String orderNo, @Param("balance") long balance, @Param("payDays") int payDays);

    void insertPointUse(NewPointUse u);

    /** 아직 남은 적립·복원 건 (먼저 끝나는 것부터) */
    List<PointSource> findPointSources(@Param("memberId") long memberId);

    record PointSource(long pointHistoryId, long remain) {
    }

    void insertPointUseDetail(@Param("useId") long useId, @Param("sourceId") long sourceId, @Param("amount") long amount);

    int markPreparing(@Param("orderNo") String orderNo);

    int insertShipment(@Param("orderNo") String orderNo, @Param("withinDays") int withinDays);

    void deleteOrderedCartLines(@Param("orderNo") String orderNo);

    int cancelOrder(@Param("orderNo") String orderNo, @Param("cancelType") String cancelType);

    // ── 배치 (DB 프로시저, 결과 건수는 p.count)

    void autoCancelUnpaid(java.util.Map<String, Object> p);

    void releaseExpiredCoupons(java.util.Map<String, Object> p);

    // ── 조회

    List<CardCompany> cardCompanies();

    record CardCompany(String code, String name) {
    }


    List<OrderSummary> findMyOrders(@Param("memberId") long memberId);

    record OrderSummary(String orderNo, LocalDateTime orderedAt, String orderStatus, String payStatus, long finalAmount,
                        String firstProductName, String firstImageUrl, int lineCount, int totalQuantity) {
    }

    /** memberId가 null이면 회원 확인 없이 (관리자 화면) */
    OrderHead findOrderHead(@Param("orderNo") String orderNo, @Param("memberId") Long memberId, @Param("guestId") Long guestId);

    record OrderHead(String orderNo, LocalDateTime orderedAt, String orderStatus, String payStatus, LocalDateTime paidAt,
                     LocalDateTime paymentDueAt, String cancelType, LocalDateTime canceledAt,
                     long productAmount, long couponDiscount, long gradeDiscount, long usedPoint, long deliveryFee,
                     String freeShippingReason, long remoteAreaFee, long finalAmount, long expectedPoint, String gradeName,
                     String receiverName, String receiverPhone, String zipcode, String roadAddress, String addressDetail,
                     String deliveryMessage, LocalDateTime promisedShipDate,
                     String payMethod, String cardName, String maskedCardNo, Integer installmentMonths, String approvalNo,
                     String failReason, long remainingPoint, String ordererName) {
        // remainingPoint: 적립 예정 중 취소·반품하지 않은 수량 몫 (주문 때 정한 적립예정 금액은 그대로 두고 화면에서만 다시 계산)

        /** 비회원 조회용: 받는 사람·주문자 정보를 일부만 (보안 기준서 6.8) */
        OrderHead masked() {
            return new OrderHead(orderNo, orderedAt, orderStatus, payStatus, paidAt, paymentDueAt, cancelType, canceledAt,
                    productAmount, couponDiscount, gradeDiscount, usedPoint, deliveryFee, freeShippingReason, remoteAreaFee, finalAmount,
                    expectedPoint, gradeName, Masks.name(receiverName), Masks.phone(receiverPhone), zipcode == null ? null : "*****",
                    Masks.address(roadAddress), addressDetail == null ? null : "***", deliveryMessage == null ? null : "***", promisedShipDate,
                    payMethod, cardName, maskedCardNo, installmentMonths, approvalNo, failReason, remainingPoint, Masks.name(ordererName));
        }
    }

    List<OrderLineView> findOrderLines(@Param("orderNo") String orderNo);

    record OrderLineView(int orderCode, long productId, String productName, String optionName, String imageUrl,
                         long salePrice, int quantity, long itemAmount, long itemPayAmount, String itemStatus,
                         /** 구매확정한 줄인지 (후기는 이 줄만) · 쓴 후기 (없으면 null) */
                         boolean confirmed, Long reviewId,
                         /** 0원 증정 줄(1+1·사은품) · 1+1이면 원래 줄번호 · 행사 종류(1+1·사은품·특가)·이름 */
                         boolean bonus, Integer parentOrderCode, String promoType, String promoName) {
    }
}

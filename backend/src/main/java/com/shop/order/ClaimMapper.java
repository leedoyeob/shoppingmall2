package com.shop.order;

import lombok.Builder;
import lombok.Getter;
import lombok.Setter;
import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Param;

import java.time.LocalDateTime;
import java.util.List;

/** 결제 뒤 취소 신청 (취소교환반품 · 결제취소 · 재고·적립금·쿠폰 되돌림). SQL은 mapper/order/ClaimMapper.xml */
@Mapper
public interface ClaimMapper {

    /** 취소할 수 있는지 볼 주문 값 (결제 행은 OrderMapper.lockPayment로 먼저 잠금) */
    CancelHead findCancelHead(@Param("orderNo") String orderNo);

    record CancelHead(String orderNo, Long memberId, Long guestId, String orderStatus, String payStatus, long deliveryFee, long remoteAreaFee,
                      String freeShippingReason, Long orderCouponId, long priorShippingRefund, long priorShippingDeduction) {
    }

    /** 주문 줄 + 지금 취소할 수 있는 수량 재료 (lock = true면 줄을 잠금) */
    List<CancelLine> findCancelLines(@Param("orderNo") String orderNo, @Param("lock") boolean lock);

    record CancelLine(int orderCode, long productId, int optionSeq, String productName, String optionName, int quantity,
                      int canceledQty, int returnedQty, int activeClaimQty, int dispatchedQty, long salePrice,
                      long itemPayAmount, long itemUsedPoint, Long memberCouponId, String itemStatus,
                      /** 0원 증정 줄 (1+1·사은품) · 1+1이면 원래 줄번호 (사은품은 null) */
                      boolean bonus, Integer parentOrderCode) {
        public int cancelable() {
            return Math.max(0, quantity - canceledQty - returnedQty - activeClaimQty - dispatchedQty);
        }

        CancelCalc.LineState state() {
            return new CancelCalc.LineState(orderCode, quantity, canceledQty, cancelable(), salePrice, itemPayAmount, itemUsedPoint);
        }
    }

    /** 이 주문의 승인된 주문결제 (환불할 카드 승인). 없으면 null (적립금으로만 낸 0원 주문) */
    Approved findApproved(@Param("orderNo") String orderNo);

    record Approved(long paymentDetailId, String pgTid, long payAmount, long canceledAmount) {
    }

    @Getter
    @Setter
    @Builder
    class NewClaim {
        private Long claimId;
        private String orderNo;
        private int orderCode;
        private int qty;
        private String reasonDetail;
        private long shippingRefund;
        private long shippingDeduction;
        private long refundAmount;
        private long restoredPoint;
        private String createdBy;
    }

    int insertClaim(NewClaim c);

    int completeClaim(@Param("claimId") long claimId, @Param("couponRestored") boolean couponRestored, @Param("by") String by);

    int cancelLine(@Param("orderNo") String orderNo, @Param("orderCode") int orderCode, @Param("qty") int qty, @Param("by") String by);

    int insertStockBack(@Param("productId") long productId, @Param("optionSeq") int optionSeq, @Param("qty") int qty,
                        @Param("stockAfter") int stockAfter, @Param("orderNo") String orderNo, @Param("orderCode") int orderCode,
                        @Param("claimId") long claimId);

    java.time.LocalDate findPointBackExpiry(@Param("orderNo") String orderNo);

    int insertPointBack(@Param("memberId") long memberId, @Param("orderNo") String orderNo, @Param("amount") long amount, @Param("reason") String reason,
                        @Param("balanceAfter") long balanceAfter, @Param("expireDate") java.time.LocalDate expireDate);

    /** 쿠폰 되돌림: 만료 전이면 사용가능 (1), 아니면 0 → expireCoupon */
    int restoreCoupon(@Param("id") long memberCouponId, @Param("by") String by);

    int expireCoupon(@Param("id") long memberCouponId, @Param("by") String by);

    int cancelPaidOrder(@Param("orderNo") String orderNo, @Param("by") String by);

    int insertHistory(@Param("orderNo") String orderNo, @Param("orderCode") Integer orderCode, @Param("claimId") Long claimId,
                      @Param("type") String type, @Param("before") String before, @Param("after") String after,
                      @Param("reason") String reason, @Param("ip") String ip);

    @Getter
    @Setter
    @Builder
    class NewRefund {
        private Long paymentCancelId;
        private long paymentDetailId;
        private long claimId;
        private String requestKey;
        private long amount;
        private String createdBy;
    }

    int insertRefund(NewRefund r);

    /** 중복환불방지키 (결제사에 보내는 번호) */
    String findCancelKey(@Param("id") long paymentCancelId);

    int refundDone(@Param("id") long paymentCancelId, @Param("pgCancelTid") String pgCancelTid);

    int refundFailed(@Param("id") long paymentCancelId, @Param("reason") String reason);

    /** 결제 상태 맞추기: 승인 합계·완료된 취소 합계 */
    PayMoney findPayMoney(@Param("orderNo") String orderNo);

    record PayMoney(String payStatus, String orderStatus, long approved, long canceled) {
    }

    int setPayStatus(@Param("orderNo") String orderNo, @Param("status") String status);

    /** 주문 상세 화면의 취소·반품 기록 */
    List<ClaimView> findClaims(@Param("orderNo") String orderNo);

    record ClaimView(long claimId, int orderCode, String productName, String optionName, String claimType, String claimStatus,
                     int claimQty, long refundAmount, long restoredPoint, LocalDateTime requestedAt, LocalDateTime completedAt,
                     String refundStatus, LocalDateTime refundedAt, String reasonType, String reasonDetail, String faultParty,
                     long returnFee, long remoteReturnFee, String feeMethod, long shippingRefund, long shippingDeduction,
                     String exchangeOptionName, String rejectReason, java.time.LocalDate returnDueDate, LocalDateTime receivedAt,
                     long feePaid, String photo1, String photo2, String photo3, String pickupStatus, String pickupAddress) {
        // feePaid: 따로 낸 배송비 중 안 돌려준 금액 / photo: 첨부 사진 / pickupStatus·pickupAddress: 마지막 회수 상자 상태·바꾼 회수지 (받는 곳이면 null)

        /** 비회원 조회용: 바꾼 회수지를 지역까지만 */
        ClaimView masked() {
            return new ClaimView(claimId, orderCode, productName, optionName, claimType, claimStatus, claimQty, refundAmount, restoredPoint,
                    requestedAt, completedAt, refundStatus, refundedAt, reasonType, reasonDetail, faultParty, returnFee, remoteReturnFee, feeMethod,
                    shippingRefund, shippingDeduction, exchangeOptionName, rejectReason, returnDueDate, receivedAt, feePaid, photo1, photo2, photo3,
                    pickupStatus, com.shop.common.Masks.address(pickupAddress));
        }
    }
}

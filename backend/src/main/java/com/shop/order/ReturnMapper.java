package com.shop.order;

import lombok.Builder;
import lombok.Getter;
import lombok.Setter;
import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Param;

import java.time.LocalDateTime;
import java.util.List;

/**
 * 반품·교환 (고객 신청 → 관리자 승인·회수·검수·재발송·완료). SQL은 mapper/order/ReturnMapper.xml
 * 환불·적립금·쿠폰·결제상태·주문이력은 ClaimMapper(취소와 같은 것)를 같이 씀.
 */
@Mapper
public interface ReturnMapper {

    /** 반품 계산에 쓰는 주문 값. 회수지 = 배송 받는 곳 */
    ReturnHead findReturnHead(@Param("orderNo") String orderNo);

    record ReturnHead(String orderNo, Long memberId, Long guestId, String orderStatus, String payStatus, long deliveryFee, long remoteAreaFee,
                      String freeShippingReason, Long orderCouponId, long priorShippingRefund, long priorShippingDeduction,
                      Long shipmentId, String receiverName, String receiverPhone, String zipcode, String roadAddress,
                      String addressDetail, long extraReturnFee) {
    }

    /**
     * 줄마다 반품·교환 재료. deliveredQty = 받은 출고 상자에 든 수량, claimedQty = 철회·거절 아닌 반품·교환 신청 합
     * (DB도 신청 합계 ≤ 주문수량으로 막음 -20039)
     */
    List<ReturnLine> findReturnLines(@Param("orderNo") String orderNo, @Param("lock") boolean lock);

    record ReturnLine(int orderCode, long productId, int optionSeq, String productName, String optionName, int quantity,
                      int canceledQty, int returnedQty, long salePrice, long itemPayAmount, long itemUsedPoint,
                      Long memberCouponId, String itemStatus, int deliveredQty, int claimedQty, LocalDateTime lastDeliveredAt,
                      /** 0원 증정 줄 (1+1·사은품) · 1+1이면 원래 줄번호 */
                      boolean bonus, Integer parentOrderCode) {
        public int refundedQty() {
            return canceledQty + returnedQty;
        }
    }

    /** 교환으로 받을 수 있는 옵션: 같은 상품, 옵션 추가금 같음, 판매중, 재고 ≥ qty */
    List<ExchangeOption> findExchangeOptions(@Param("orderNo") String orderNo, @Param("orderCode") int orderCode, @Param("qty") int qty);

    /** 정확한 재고는 고객에게 안 보냄 (stockLeft: 10개 이하일 때만) */
    record ExchangeOption(long productId, int optionSeq, String optionName, @com.fasterxml.jackson.annotation.JsonIgnore int stockQty) {
        @com.fasterxml.jackson.annotation.JsonProperty
        public Integer stockLeft() {
            return com.shop.common.StockNotice.left(stockQty);
        }
    }

    @Getter
    @Setter
    @Builder
    class NewReturn {
        private Long claimId;
        private String orderNo;
        private int orderCode;
        private String type;
        private int qty;
        private String reasonType;
        private String reasonDetail;
        private String faultParty;
        private long returnFee;
        private long remoteReturnFee;
        private String feeMethod;
        private long shippingRefund;
        private long shippingDeduction;
        private long refundAmount;
        private long restoredPoint;
        private Long exchangeProductId;
        private Integer exchangeOptionSeq;
        private String createdBy;
    }

    int insertReturn(NewReturn c);

    String findOrderNo(@Param("claimId") long claimId);

    /** 이 신청의 검수 합계 */
    int sumInspected(@Param("claimId") long claimId);

    /** 신청 한 건 (잠금) */
    ClaimRow lockClaim(@Param("claimId") long claimId);

    record ClaimRow(long claimId, String orderNo, int orderCode, String claimType, String claimStatus, int claimQty, String reasonType,
                    String faultParty, String feeMethod, Long exchangeProductId, Integer exchangeOptionSeq, LocalDateTime receivedAt,
                    Long memberId, Long guestId, long productId, int optionSeq) {
    }

    int approve(@Param("claimId") long claimId, @Param("dueDays") int dueDays, @Param("by") String by);

    int reject(@Param("claimId") long claimId, @Param("reason") String reason, @Param("by") String by);

    int withdraw(@Param("claimId") long claimId, @Param("by") String by);

    int markCollecting(@Param("claimId") long claimId, @Param("by") String by);

    int setReceived(@Param("claimId") long claimId, @Param("at") LocalDateTime at, @Param("by") String by);

    int setFault(@Param("claimId") long claimId, @Param("faultParty") String faultParty, @Param("by") String by);

    int completeReturn(@Param("claimId") long claimId, @Param("r") ReturnCalc.Result r, @Param("couponRestored") boolean couponRestored,
                       @Param("by") String by);

    int completeExchange(@Param("claimId") long claimId, @Param("by") String by);

    int returnLine(@Param("orderNo") String orderNo, @Param("orderCode") int orderCode, @Param("qty") int qty, @Param("by") String by);

    int exchangeLine(@Param("orderNo") String orderNo, @Param("orderCode") int orderCode, @Param("qty") int qty, @Param("by") String by);

    // ── 회수·재발송 상자

    /** 받은 출고 상자의 이 줄 상품 중 아직 회수(또는 재발송)에 안 쓴 수량 */
    List<Original> findOriginals(@Param("orderNo") String orderNo, @Param("orderCode") int orderCode, @Param("shipmentType") String shipmentType);

    record Original(long dispatchItemId, int quantity, int used) {
        public int left() {
            return quantity - used;
        }
    }

    @Getter
    @Setter
    @Builder
    class NewBox {
        private Long dispatchId;
        private long shipmentId;
        private String shipmentType;
        private String by;
    }

    int insertBox(NewBox b);

    int insertBoxItem(@Param("dispatchId") long dispatchId, @Param("orderNo") String orderNo, @Param("orderCode") int orderCode,
                      @Param("original") long originalDispatchItemId, @Param("claimId") long claimId, @Param("qty") int qty, @Param("by") String by);

    /** 이 신청의 상자 (회수 / 재발송, 배송취소 아님) */
    List<ClaimBox> findClaimBoxes(@Param("claimId") long claimId);

    record ClaimBox(long dispatchId, long dispatchItemId, String shipmentType, String shipmentStatus, int quantity,
                    long originalDispatchItemId, LocalDateTime deliveredAt) {
    }

    int cancelOpenBoxes(@Param("claimId") long claimId, @Param("by") String by);

    // ── 검수·재고

    int nextInspectionNo(@Param("claimId") long claimId);

    int insertInspection(@Param("claimId") long claimId, @Param("no") int no, @Param("dispatchItemId") long dispatchItemId,
                         @Param("qty") int qty, @Param("result") String result, @Param("grade") String grade,
                         @Param("restock") int restock, @Param("quarantine") int quarantine, @Param("memo") String memo,
                         @Param("by") String by);

    String findGradeRestock(@Param("grade") String grade);

    int insertRestock(@Param("productId") long productId, @Param("optionSeq") int optionSeq, @Param("qty") int qty, @Param("stockAfter") int stockAfter,
                      @Param("orderNo") String orderNo, @Param("orderCode") int orderCode, @Param("claimId") long claimId,
                      @Param("no") int inspectionNo, @Param("by") String by);

    @Getter
    @Setter
    @Builder
    class NewNonsale {
        private Long nonsaleStockId;
        private long productId;
        private int optionSeq;
        private long claimId;
        private int inspectionNo;
        private String reason;
        private String by;
    }

    int insertNonsale(NewNonsale n);

    int insertNonsaleHistory(@Param("id") long nonsaleStockId, @Param("qty") int qty, @Param("reason") String reason, @Param("by") String by);

    int insertExchangeStock(@Param("productId") long productId, @Param("optionSeq") int optionSeq, @Param("change") int change,
                            @Param("stockAfter") int stockAfter, @Param("orderNo") String orderNo, @Param("orderCode") int orderCode,
                            @Param("claimId") long claimId, @Param("type") String type, @Param("actor") String actor, @Param("by") String by);

    int countExchangeTaken(@Param("claimId") long claimId);

    List<InspectionRow> findInspections(@Param("orderNo") String orderNo);

    record InspectionRow(long claimId, int inspectionNo, long dispatchItemId, int inspectedQty, String result, String grade,
                         int restockQty, int quarantineQty, String memo, String adminId, LocalDateTime inspectedAt) {
    }

    List<Grade> findGrades();

    record Grade(String gradeCode, String gradeName, String restockYn) {
    }

    int insertAdminHistory(@Param("orderNo") String orderNo, @Param("orderCode") Integer orderCode, @Param("claimId") Long claimId,
                           @Param("type") String type, @Param("before") String before, @Param("after") String after,
                           @Param("reason") String reason, @Param("adminId") String adminId, @Param("ip") String ip);
}

package com.shop.admin;

import lombok.Builder;
import lombok.Getter;
import lombok.Setter;
import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Param;

import java.time.LocalDateTime;
import java.util.List;

/** 관리자 주문관리: 목록·상세 추가 정보·발송 상자 처리·환불 다시 하기. SQL은 mapper/admin/AdminOrderMapper.xml */
@Mapper
public interface AdminOrderMapper {

    /** 목록 조건. view: 전체 / 발송대기(결제됐는데 아직 다 못 보낸) / 배송중 / 환불지연 / 주문취소 등 주문상태 값 */
    /**
     * from·to = 날짜 범위 (대시보드에서 눌러 들어올 때, 둘 다 없으면 전체).
     * by = 어떤 날짜로 거를지: ordered 주문일(기본) · paid 결제일 · cancel 취소 신청일 · claim 반품·교환 신청일 · shipped 발송일 · delivered 배송완료일
     *      (대시보드 숫자가 세는 기준과 같게 → 눌렀을 때 숫자와 목록이 맞음)
     */
    record Filter(String view, String q, String phoneHash, java.time.LocalDate from, java.time.LocalDate to, String by, int offset, int size) {
    }

    List<OrderRow> findOrders(Filter f);

    long countOrders(Filter f);

    record OrderRow(String orderNo, LocalDateTime orderedAt, String ordererName, String loginId, String firstProductName,
                    int lineCount, long finalAmount, String orderStatus, String payStatus, LocalDateTime promisedShipDate,
                    int unsentQty, int refundFailCount, int refundStuckCount, int openClaimCount) {
    }

    /** 화면 위 숫자 (할 일) */
    Counts findCounts();

    record Counts(long toShip, long overdue, long shipping, long refundFailed, long openClaims) {
    }

    Orderer findOrderer(@Param("orderNo") String orderNo);

    record Orderer(String orderNo, Long memberId, String loginId, Long guestId, String ordererName, String phoneEnc, String emailEnc,
                   String orderMemo, String adminMemo, String receiptMethod, Long shipmentId, LocalDateTime promisedShipDate) {
    }

    List<RefundRow> findRefunds(@Param("orderNo") String orderNo);

    record RefundRow(long paymentCancelId, Long claimId, String cancelMethod, String requestedBy, long amount, String status,
                     String failReason, String pgCancelTid, LocalDateTime createdAt, LocalDateTime canceledAt, boolean retryable) {
    }

    List<HistoryRow> findHistory(@Param("orderNo") String orderNo);

    record HistoryRow(LocalDateTime occurredAt, Integer orderCode, String historyType, String beforeValue, String afterValue,
                      String actor, String adminId, String reason) {
    }

    List<ShipLogRow> findShipLog(@Param("orderNo") String orderNo);

    record ShipLogRow(LocalDateTime occurredAt, Long dispatchId, String source, String oldStatus, String newStatus, String content, String adminId) {
    }

    List<Carrier> findCarriers();

    record Carrier(String carrierCode, String carrierName, String carrierType, boolean contracted) {
    }

    int updateAdminMemo(@Param("orderNo") String orderNo, @Param("memo") String memo, @Param("by") String by);

    /** 주문을 잠그고 상태 확인 (고객 취소와 동시에 상자를 만들지 않게) */
    String lockOrderStatus(@Param("orderNo") String orderNo);

    @Getter
    @Setter
    @Builder
    class NewBox {
        private Long dispatchId;
        private long shipmentId;
        private String deliveryMethod;
        private String by;
    }

    int insertBox(NewBox b);

    int insertBoxItem(@Param("dispatchId") long dispatchId, @Param("orderNo") String orderNo, @Param("orderCode") int orderCode,
                      @Param("qty") int qty, @Param("by") String by);

    BoxLock lockBox(@Param("dispatchId") long dispatchId);

    record BoxLock(long dispatchId, String orderNo, String shipmentType, String deliveryMethod, String shipmentStatus, String carrierCode, String trackingNo) {
    }

    int setTracking(@Param("dispatchId") long dispatchId, @Param("carrierCode") String carrierCode, @Param("trackingNo") String trackingNo,
                    @Param("by") String by);

    int markShipped(@Param("dispatchId") long dispatchId, @Param("by") String by);

    int markDelivered(@Param("dispatchId") long dispatchId, @Param("by") String by);

    /** 방문수령: 창고에서 건넴 (배송준비중 → 배송완료) */
    int handOver(@Param("dispatchId") long dispatchId, @Param("by") String by);

    int cancelBox(@Param("dispatchId") long dispatchId, @Param("by") String by);

    /** 다시 할 실패 환불 (같은 신청에 아직 살아 있거나 끝난 환불이 있으면 null) */
    RetryRow lockRetryable(@Param("id") long paymentCancelId);

    record RetryRow(long paymentCancelId, long paymentDetailId, Long claimId, long amount, String cancelType, String orderNo, String pgTid) {
    }

    int insertRetry(@Param("r") RetryRow r, @Param("requestKey") String requestKey, @Param("by") String by);

    long lastInsertId();
}

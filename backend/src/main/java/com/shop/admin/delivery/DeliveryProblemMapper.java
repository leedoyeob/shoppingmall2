package com.shop.admin.delivery;

import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Param;

import java.time.LocalDateTime;
import java.util.List;

/** 배송 문제 (배송문제·배송문제유형·배송문제처리단계 + 배송이력의 문제 처리 기록) */
@Mapper
public interface DeliveryProblemMapper {

    record Type(String code, String name, String category, String scope, boolean needsResend, String defaultResponsible, boolean beforeShip) {
    }

    List<Type> findTypes();

    record Step(String typeCode, int stepNo, String actionType, Integer dueHours, boolean required, String guide) {
    }

    List<Step> findSteps(@Param("typeCode") String typeCode);

    record Row(long problemId, String orderNo, long dispatchId, String shipmentType, String shipmentStatus, String carrierName, String trackingNo,
               Long dispatchItemId, String productName, String optionName, String typeCode, String typeName, String category,
               String detail, LocalDateTime occurredAt, String status, LocalDateTime nextActionAt, String resolutionType,
               LocalDateTime resolvedAt, String cancelReason, String responsible, String adminId, String adminName,
               String nextStep, LocalDateTime nextStepDueAt) {   // 아직 안 한 첫 필수 단계와 그 기한 (2026-12-22)
    }

    /** status: 'open' = 접수·처리중·보류, '' = 전체, 그 밖은 그 상태 */
    List<Row> findList(@Param("status") String status, @Param("q") String q, @Param("limit") int limit);

    Row findOne(@Param("id") long id);

    record Locked(long problemId, long shipmentId, long dispatchId, String typeCode, String status, LocalDateTime occurredAt) {
    }

    Locked lock(@Param("id") long id);

    record History(LocalDateTime occurredAt, String source, String actionType, String oldStatus, String newStatus, String content, String adminId) {
    }

    List<History> findHistory(@Param("id") long id);

    record Box(long dispatchId, long shipmentId, String orderNo, String shipmentStatus) {
    }

    Box findBox(@Param("dispatchId") long dispatchId);

    int countOpenSame(@Param("dispatchId") long dispatchId, @Param("itemId") Long itemId, @Param("typeCode") String typeCode);

    void insert(ProblemInsert p);

    /** INSERT 후 번호를 받으려고 (MyBatis useGeneratedKeys) */
    class ProblemInsert {
        public Long problemId;
        public long dispatchId;
        public Long dispatchItemId;
        public String typeCode;
        public String detail;
        public LocalDateTime occurredAt;
        public String responsible;
        public String adminId;
    }

    void logAction(@Param("shipmentId") long shipmentId, @Param("dispatchId") long dispatchId, @Param("problemId") long problemId,
                   @Param("action") String action, @Param("content") String content);

    int setState(@Param("id") long id, @Param("status") String status, @Param("nextActionAt") LocalDateTime nextActionAt,
                 @Param("adminId") String adminId);

    int resolve(@Param("id") long id, @Param("resolution") String resolution, @Param("responsible") String responsible,
                @Param("adminId") String adminId);

    int cancel(@Param("id") long id, @Param("reason") String reason, @Param("adminId") String adminId);

    record Summary(int open, int overdue, int held) {
    }

    Summary summary();
}

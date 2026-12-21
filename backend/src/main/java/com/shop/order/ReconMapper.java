package com.shop.order;

import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Param;

import java.time.LocalDateTime;
import java.util.List;

/** PG 대사(정산 대조): 결제 회사 거래 목록과 우리 결제·취소 기록을 맞춰 PG대조(PG_RECONCILIATION)에 남김 */
@Mapper
public interface ReconMapper {

    /** PG 거래번호로 찾은 우리 결제상세 (승인·실패 모두) */
    record DetailRef(long paymentDetailId, String approvalStatus, long payAmount, String orderNo) {
    }

    DetailRef findDetailByTid(@Param("tid") String tid);

    /** PG 취소번호로 찾은 우리 결제취소 */
    record CancelRef(long paymentCancelId, String cancelStatus, long cancelAmount) {
    }

    CancelRef findCancelByTid(@Param("tid") String tid);

    int countRecon(@Param("provider") String provider, @Param("type") String type, @Param("tid") String tid);

    /** 우리 쪽 승인 (카드·간편결제, 아직 대사 안 한 것) */
    record OurApproval(long paymentDetailId, String pgTid, long payAmount, LocalDateTime approvedAt) {
    }

    List<OurApproval> ourApprovals(@Param("provider") String provider, @Param("from") LocalDateTime from, @Param("to") LocalDateTime to);

    /** 우리 쪽 PG 취소 완료 (아직 대사 안 한 것) */
    record OurCancel(long paymentCancelId, String pgCancelTid, long cancelAmount, LocalDateTime canceledAt) {
    }

    List<OurCancel> ourCancels(@Param("provider") String provider, @Param("from") LocalDateTime from, @Param("to") LocalDateTime to);

    record NewRecon(Long paymentDetailId, Long paymentCancelId, String provider, LocalDateTime settlementDate, String txType,
                    String pgTid, String approvalNo, Long pgAmount, String result, String status, String memo, String by) {
    }

    int insert(@Param("r") NewRecon r);

    /** 관리자 목록: 우리 쪽 주문번호·금액을 같이 보여 줌 */
    record ReconRow(long id, LocalDateTime settlementDate, String txType, String pgTid, String orderNo, Long pgAmount, Long ourAmount,
                    String result, String status, String memo, LocalDateTime processedAt, String updatedBy, LocalDateTime createdAt) {
    }

    List<ReconRow> list(@Param("status") String status);

    record Counts(int unresolved, int matchedToday) {
    }

    Counts counts();

    int resolve(@Param("id") long id, @Param("memo") String memo, @Param("by") String by);
}

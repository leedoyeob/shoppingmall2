package com.shop.order;

import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Param;

import java.util.List;

/** 결과를 모르는 채 남은 결제·환불 (PgRecovery) */
@Mapper
public interface PgRecoveryMapper {

    record StuckApproval(long paymentDetailId, String requestKey, long payAmount, Long claimId, String orderNo) {
    }

    List<StuckApproval> stuckApprovals(@Param("provider") String provider, @Param("seconds") int olderThanSeconds);

    record StuckRefund(long paymentCancelId, String requestKey, long amount, String pgTid, String payMethod, String orderNo) {
    }

    List<StuckRefund> stuckRefunds(@Param("provider") String provider, @Param("seconds") int olderThanSeconds);

    /** 이 번호로 아직 결과를 기다리는 승인·환불이 있는지 (PG 대사가 먼저 건드리지 않게) */
    int countPending(@Param("key") String key);
}

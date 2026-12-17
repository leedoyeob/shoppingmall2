package com.shop.order;

import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Param;

import java.time.LocalDate;
import java.time.LocalDateTime;
import java.util.List;

/** 구매확정 (고객·자동). SQL: mapper/order/ConfirmMapper.xml */
@Mapper
public interface ConfirmMapper {

    /**
     * 구매확정 판단에 필요한 것 한 번에.
     * openClaims: 진행 중(접수·승인·회수중)인 반품·교환 / keptLines: 취소·반품하지 않고 남은 수량이 있는 줄
     * earnPoint: 줄마다 적립예정금액 × 남은 수량 / 주문 수량 (원 단위 내림) / lastDeliveredAt: 출고·재발송 상자 중 마지막으로 받은 때
     * earnedPoint: 이 주문으로 이미 적립된 금액 (구매확정 뒤 화면용)
     */
    State findState(@Param("orderNo") String orderNo);

    record State(String orderNo, String orderStatus, Long memberId, Long guestId, int openClaims, int keptLines, long earnPoint,
                 LocalDateTime lastDeliveredAt, LocalDateTime confirmedAt, long earnedPoint) {
    }

    /** 남은 줄에 줄구매확정일시 (DB가 배송완료된 줄인지 다시 확인 -20047) */
    int confirmLines(@Param("orderNo") String orderNo, @Param("by") String by);

    /** 배송완료 → 구매확정 (화면에서 본 상태 조건, 상태 순서는 DB TRG_ORDERS_STATUS_FLOW) */
    int confirmOrder(@Param("orderNo") String orderNo, @Param("by") String by);

    void insertEarn(@Param("memberId") long memberId, @Param("orderNo") String orderNo, @Param("amount") long amount,
                    @Param("balanceAfter") long balanceAfter, @Param("expireDate") LocalDate expireDate, @Param("by") String by);

    /** 자동 구매확정 대상: 배송완료 · 진행 중인 반품·교환 없음 · 남은 줄 있음 · 마지막으로 받은 날 + days일이 지남 */
    List<String> findAutoTargets(@Param("days") int days, @Param("limit") int limit);
}

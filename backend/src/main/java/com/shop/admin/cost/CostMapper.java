package com.shop.admin.cost;

import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Param;

import java.time.LocalDate;
import java.time.LocalDateTime;
import java.util.List;

/** 기타비용 (택배운임·포장재·광고비 등 상품 원가 말고 든 돈). 바꾸기는 DB 프로시저 PR_COST_* 로만 (이력·관리자기록을 DB가 남김) */
@Mapper
public interface CostMapper {

    record Row(long costId, LocalDate costDate, String costType, long amount, String memo, String adminId, String adminName, String status,
               LocalDateTime canceledAt, String cancelAdminId, String cancelReason, LocalDateTime createdAt, LocalDateTime updatedAt) {
    }

    List<Row> findList(@Param("from") LocalDate from, @Param("to") LocalDate to, @Param("type") String type, @Param("status") String status);

    Row findOne(@Param("id") long id);

    record TypeSum(String costType, long amount, int count) {
    }

    List<TypeSum> sumByType(@Param("from") LocalDate from, @Param("to") LocalDate to);

    record History(String changeType, LocalDate beforeCostDate, String beforeCostType, Long beforeAmount, String beforeMemo,
                   LocalDate afterCostDate, String afterCostType, Long afterAmount, String afterMemo, String changeAdminId,
                   String changeReason, LocalDateTime changedAt) {
    }

    List<History> findHistory(@Param("id") long id);

    /** PR_COST_ADD 의 OUT 번호를 받으려고 */
    class Add {
        public LocalDate date;
        public String type;
        public long amount;
        public String memo;
        public Long costId;
    }

    void add(Add a);

    void update(@Param("id") long id, @Param("date") LocalDate date, @Param("type") String type, @Param("amount") long amount,
                @Param("memo") String memo, @Param("reason") String reason);

    void cancel(@Param("id") long id, @Param("reason") String reason);
}

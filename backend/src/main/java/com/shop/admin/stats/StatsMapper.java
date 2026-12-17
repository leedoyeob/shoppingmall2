package com.shop.admin.stats;

import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Param;

import java.time.LocalDate;
import java.time.LocalDateTime;
import java.util.List;

/**
 * 관리자 통계: 오늘 요약·운영 이상은 원본에서 바로(V_TODAY_SUMMARY·V_OPS_ALERT), 기간 통계는 1시간마다 새로 고치는 요약 표(MV_*)에서 읽음.
 * 칸 순서 = 레코드 순서 (MyBatis 생성자 자동 연결).
 */
@Mapper
public interface StatsMapper {

    record Today(LocalDate baseDate, long payAmount, long payCount, long refundAmount, long netSales, long cancelRequests,
                 long exchangeRequests, long returnRequests, long shippedCount, long deliveredCount, long newProblems,
                 long openProblems, long overdueProblems) {
    }

    Today today();

    record RefreshStatus(LocalDateTime baseAt, LocalDateTime lastSuccessAt, LocalDateTime dataAsOf, String lastRunStatus,
                         LocalDateTime lastFailedAt, String lastErrorCode, String showingOldYn, String delayedYn) {
    }

    RefreshStatus refreshStatus();

    record Alert(String alertType, int sortNo, long alertCount, LocalDateTime oldestAt) {
    }

    List<Alert> alerts();

    /** 날짜별 매출 (판매경로 합침). 판매가 없는 날은 행이 없음 → 화면이 0으로 채움 */
    record DailySales(LocalDate salesDate, long payAmount, long refundAmount, long netSales, long payCount, long orderCount,
                      long refundCount, long usedPoint, long productAmount, long discountAmount, long shippingFee) {
    }

    List<DailySales> dailySales(@Param("from") LocalDate from, @Param("to") LocalDate to);

    record Share(String name, long amount, long refund, long net) {
    }

    List<Share> byMethod(@Param("from") LocalDate from, @Param("to") LocalDate to);

    List<Share> byChannel(@Param("from") LocalDate from, @Param("to") LocalDate to);

    record ProductRank(long productId, String productCode, String productName, String topCategory, long paidQty, long netQty,
                       long netAmount, long profit, long refundQty, String mainImage) {
    }

    /** 상품 순위: sort = amount(순매출) · qty(순수량) */
    List<ProductRank> productRank(@Param("from") LocalDate from, @Param("to") LocalDate to, @Param("sort") String sort,
                                  @Param("limit") int limit);

    record CategoryShare(String topCategory, long netQty, long netAmount) {
    }

    List<CategoryShare> byCategory(@Param("from") LocalDate from, @Param("to") LocalDate to);

    record Hourly(int hourOfDay, long todayCount, double avg7days) {
    }

    List<Hourly> hourly();

    record DailyMembers(LocalDate actDate, long joinCount, long loginMembers) {
    }

    List<DailyMembers> dailyMembers(@Param("from") LocalDate from, @Param("to") LocalDate to);

    record CartTop(long productId, String productName, long addCount, long addQty, long addPeople) {
    }

    /** 기간 안에 장바구니에 많이 담긴 상품 */
    List<CartTop> cartTop(@Param("from") LocalDate from, @Param("to") LocalDate to, @Param("limit") int limit);

    record Conversion(long productId, String productName, long addMembers, long orderMembers, Double conversionRate) {
    }

    /** 담고 7일 안에 결제했는지 (기준일 −37 ~ −7일에 담은 것, V_CART_CONVERSION을 상품 단위로) */
    List<Conversion> conversion(@Param("limit") int limit);

    record Profit(LocalDate salesDate, long netSales, long salesCost, long otherCost, long profit) {
    }

    List<Profit> dailyProfit(@Param("from") LocalDate from, @Param("to") LocalDate to);

    record Cost(String costType, long amount) {
    }

    List<Cost> costByType(@Param("from") LocalDate from, @Param("to") LocalDate to);

    void refresh(@Param("jobName") String jobName);
}

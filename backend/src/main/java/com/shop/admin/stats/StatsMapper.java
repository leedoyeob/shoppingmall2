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

    // ── 더 보기 (2026-12-22): 주문 흐름 · 배송 · 고객

    record StatusCount(String status, long count) {
    }

    /** 기간 안에 들어온 주문이 지금 어느 상태인지 (원본 ORDERS, 지금 기준) */
    List<StatusCount> orderStatus(@Param("from") LocalDate from, @Param("to") LocalDate to);

    record DeliveryDaily(LocalDate statDate, long shipCount, long onTimeCount, double shipHours, long deliveredCount, double deliveryHours) {
    }

    /** 날짜별 발송·배송완료 (택배사 합침). 시간은 합계 → 화면이 건수로 나눔 */
    List<DeliveryDaily> deliveryDaily(@Param("from") LocalDate from, @Param("to") LocalDate to);

    record CarrierStat(String carrierName, long shipCount, long onTimeCount, double shipHours, long deliveredCount, double deliveryHours,
                       long problems) {
    }

    /** 택배사별 발송·약속 지킴·걸린 시간·배송 문제 */
    List<CarrierStat> byCarrier(@Param("from") LocalDate from, @Param("to") LocalDate to);

    record Monthly(LocalDate month, long buyers, long newBuyers, long returningBuyers, long repeatBuyers, double repeatRate,
                   long memberAmount, long guestAmount) {
    }

    /** 달별 구매 회원 (처음 산 회원 · 다시 산 회원) + 회원·비회원 주문 금액. to가 든 달까지 6달 */
    List<Monthly> monthly(@Param("from") LocalDate from, @Param("to") LocalDate to);

    record GradeCount(String gradeName, long members) {
    }

    /** 지금 등급별 회원 수 (정상·휴면) */
    List<GradeCount> grades();

    // ── 재고 (2026-12-29): 판매 가능 · 비판매 추이 (MV_DAILY_STOCK)

    /** 재고가 바뀐 날만 1행 (모든 옵션 합). 나간 수는 양수. 끝 재고 = 그날 끝 전체 합 → 바뀌지 않은 날은 화면이 앞날 값으로 채움 */
    record DailyStock(LocalDate statDate, long inQty, long outQty, long restoreQty, long adjustQty, long toNonsaleQty,
                      long fromNonsaleQty, long nonsaleInQty, long releaseQty, long refurbQty, long disposeQty, long nonsaleFixQty,
                      long saleableEnd, long nonsaleEnd) {
    }

    List<DailyStock> dailyStock(@Param("from") LocalDate from, @Param("to") LocalDate to);

    record StockLevel(long saleable, long nonsale) {
    }

    /** from 전날 끝 재고 (기간 시작 값) */
    StockLevel stockBefore(@Param("from") LocalDate from);

    record NonsaleReason(String sourceType, long qty, long batches) {
    }

    /** 지금 따로 둔 물건: 생긴 이유별 남은 수 (원본 비판매재고, 지금 기준) */
    List<NonsaleReason> nonsaleNow();

    void refresh(@Param("jobName") String jobName);
}

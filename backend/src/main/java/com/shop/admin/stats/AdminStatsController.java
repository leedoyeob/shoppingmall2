package com.shop.admin.stats;

import com.shop.admin.AdminMapper;
import com.shop.admin.LoginAdmin;
import com.shop.common.AppException;
import com.shop.common.ClientInfo;
import jakarta.servlet.http.HttpServletRequest;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

import java.time.LocalDate;
import java.time.LocalDateTime;
import java.time.temporal.ChronoUnit;
import java.util.List;

/**
 * 관리자 대시보드·통계 (메뉴 '통계', 이익은 '손익통계').
 * 오늘 숫자·운영 이상은 원본에서 바로 세고, 기간 통계는 1시간마다 새로 고치는 요약 표를 읽음 → 화면에 '언제 기준'을 같이 보여 줌.
 * 기간은 최대 1년. 조회마다 관리자기록(조회) 1행.
 */
@RestController
@RequestMapping("/api/admin/stats")
@RequiredArgsConstructor
public class AdminStatsController {

    private static final String MENU = "통계";
    private static final String PROFIT_MENU = "손익통계";
    private static final int MAX_DAYS = 366;

    private final StatsMapper stats;
    private final AdminMapper admins;
    private final com.shop.admin.audit.AuditSealer sealer;
    /** 현황판 조회를 마지막으로 기록한 시각 (관리자+날짜) */
    private final java.util.Map<String, LocalDateTime> boardLogged = new java.util.concurrent.ConcurrentHashMap<>();

    public record Overview(StatsMapper.Today today, StatsMapper.RefreshStatus refresh, List<StatsMapper.Alert> alerts,
                           List<StatsMapper.Hourly> hourly) {
    }

    /** 첫 화면: 오늘 요약 + 통계 기준 시각 + 운영 이상 + 오늘 시간대별 결제 */
    @GetMapping("/overview")
    public Overview overview(@AuthenticationPrincipal LoginAdmin a, HttpServletRequest http) {
        a.requireView(MENU);
        var alerts = new java.util.ArrayList<>(stats.alerts());
        // 관리자 낯선 곳 로그인 (24시간): '관리자' 메뉴를 볼 수 있는 사람에게만 (누가·어디서는 작업 기록에서)
        if (a.canView("관리자")) {
            var seal = sealer.last();
            if (seal != null && !seal.ok()) alerts.add(new StatsMapper.Alert("관리자기록어긋남", 0, Math.max(1, seal.problemCount() + seal.late()), null));
            var np = admins.newPlaceLogins(null, 24);
            if (!np.isEmpty()) alerts.add(new StatsMapper.Alert("관리자낯선곳로그인", 0, np.size(), np.get(np.size() - 1).occurredAt()));
        }
        var o = new Overview(stats.today(), stats.refreshStatus(), alerts, stats.hourly());
        admins.insertLog(a.adminId(), "조회", MENU, "대시보드", String.valueOf(o.today().baseDate()), 1, ClientInfo.ip(http));
        return o;
    }

    public record Board(LocalDate date, LocalDate lastPaidDate, LocalDateTime asOf, StatsMapper.DaySum now, StatsMapper.DaySum prev,
                        List<StatsMapper.DayHour> hours, List<StatsMapper.DayHour> prevHours, List<StatsMapper.StatusCount> statuses,
                        List<StatsMapper.DayShare> categories, List<StatsMapper.DayProduct> products, List<StatsMapper.Activity> activity) {
    }

    /** 하루 현황판. 화면이 30초마다 다시 부름 → 관리자기록은 같은 날짜를 10분에 한 번만 남김. 활동(주문번호)은 '주문' 메뉴를 볼 수 있는 사람만 */
    @GetMapping("/board")
    public Board board(@AuthenticationPrincipal LoginAdmin a, @RequestParam(required = false) LocalDate date, HttpServletRequest http) {
        a.requireView(MENU);
        LocalDateTime now = LocalDateTime.now();
        LocalDate d = date != null ? date : now.toLocalDate();
        if (d.isAfter(now.toLocalDate())) throw new AppException(HttpStatus.BAD_REQUEST, "VALIDATION", "오늘까지만 볼 수 있습니다.");
        LocalDateTime from = d.atStartOfDay(), to = from.plusDays(1);
        // 오늘은 아직 안 끝났으니 어제 같은 시각까지와 비교
        LocalDateTime prevTo = d.equals(now.toLocalDate()) ? now.minusDays(1) : from;
        var r = new Board(d, stats.lastPaidDate(), now, stats.daySum(from, to), stats.daySum(from.minusDays(1), prevTo),
                stats.dayHours(from, to), stats.dayHours(from.minusDays(1), from), stats.orderStatus(d, d),
                stats.dayCategories(from, to), stats.dayProducts(from, to, 5), a.canView("주문") ? stats.dayActivity(from, to, 30) : List.of());
        LocalDateTime logged = boardLogged.get(a.adminId() + d);
        if (logged == null || logged.isBefore(now.minusMinutes(10))) {
            boardLogged.values().removeIf(t -> t.isBefore(now.minusMinutes(10)));
            boardLogged.put(a.adminId() + d, now);
            admins.insertLog(a.adminId(), "조회", MENU, "현황판", String.valueOf(d), r.hours().size(), ClientInfo.ip(http));
        }
        return r;
    }

    public record Period(LocalDate from, LocalDate to, int days) {
    }

    public record Sales(Period period, List<StatsMapper.DailySales> daily, List<StatsMapper.Share> byMethod,
                        List<StatsMapper.Share> byChannel, List<StatsMapper.CategoryShare> byCategory,
                        List<StatsMapper.ProductRank> products, List<StatsMapper.DailyMembers> members) {
    }

    /** 기간 매출: 일별·결제수단별·판매경로별·대분류별·상품 순위·가입 */
    @GetMapping("/sales")
    public Sales sales(@AuthenticationPrincipal LoginAdmin a, @RequestParam(required = false) LocalDate from,
                       @RequestParam(required = false) LocalDate to, @RequestParam(defaultValue = "amount") String sort,
                       HttpServletRequest http) {
        a.requireView(MENU);
        Period p = period(from, to);
        String s = "qty".equals(sort) ? "qty" : "amount";
        var r = new Sales(p, stats.dailySales(p.from(), p.to()), stats.byMethod(p.from(), p.to()), stats.byChannel(p.from(), p.to()),
                stats.byCategory(p.from(), p.to()), stats.productRank(p.from(), p.to(), s, 10), stats.dailyMembers(p.from(), p.to()));
        admins.insertLog(a.adminId(), "조회", MENU, "매출통계", p.from() + "~" + p.to(), r.daily().size(), ClientInfo.ip(http));
        return r;
    }

    public record Cart(Period period, List<StatsMapper.CartTop> top, List<StatsMapper.Conversion> conversion) {
    }

    /** 장바구니: 기간 안에 많이 담긴 상품 + 담고 7일 안 결제 비율 */
    @GetMapping("/cart")
    public Cart cart(@AuthenticationPrincipal LoginAdmin a, @RequestParam(required = false) LocalDate from,
                     @RequestParam(required = false) LocalDate to, HttpServletRequest http) {
        a.requireView(MENU);
        Period p = period(from, to);
        var r = new Cart(p, stats.cartTop(p.from(), p.to(), 10), stats.conversion(10));
        admins.insertLog(a.adminId(), "조회", MENU, "장바구니통계", p.from() + "~" + p.to(), r.top().size(), ClientInfo.ip(http));
        return r;
    }

    public record ProfitPage(Period period, List<StatsMapper.Profit> daily, List<StatsMapper.Cost> costs) {
    }

    /** 손익: 순매출 − 판매원가 − 기타비용 (메뉴 '손익통계') */
    @GetMapping("/profit")
    public ProfitPage profit(@AuthenticationPrincipal LoginAdmin a, @RequestParam(required = false) LocalDate from,
                             @RequestParam(required = false) LocalDate to, HttpServletRequest http) {
        a.requireView(PROFIT_MENU);
        Period p = period(from, to);
        var r = new ProfitPage(p, stats.dailyProfit(p.from(), p.to()), stats.costByType(p.from(), p.to()));
        admins.insertLog(a.adminId(), "조회", PROFIT_MENU, "손익통계", p.from() + "~" + p.to(), r.daily().size(), ClientInfo.ip(http));
        return r;
    }

    public record Insights(Period period, Period prevPeriod, List<StatsMapper.DailySales> prevDaily,
                           List<StatsMapper.DailyMembers> prevMembers, List<StatsMapper.StatusCount> orderStatus,
                           List<StatsMapper.DeliveryDaily> delivery, List<StatsMapper.CarrierStat> carriers,
                           List<StatsMapper.Monthly> monthly, List<StatsMapper.GradeCount> grades) {
    }

    /** 더 보기: 바로 앞 같은 길이 기간(비교용) · 주문 상태 · 배송 · 택배사 · 달별 구매 회원 · 등급별 회원 */
    @GetMapping("/insights")
    public Insights insights(@AuthenticationPrincipal LoginAdmin a, @RequestParam(required = false) LocalDate from,
                             @RequestParam(required = false) LocalDate to, HttpServletRequest http) {
        a.requireView(MENU);
        Period p = period(from, to);
        Period prev = new Period(p.from().minusDays(p.days()), p.from().minusDays(1), p.days());
        var r = new Insights(p, prev, stats.dailySales(prev.from(), prev.to()), stats.dailyMembers(prev.from(), prev.to()),
                stats.orderStatus(p.from(), p.to()), stats.deliveryDaily(p.from(), p.to()), stats.byCarrier(p.from(), p.to()),
                stats.monthly(p.from(), p.to()), stats.grades());
        admins.insertLog(a.adminId(), "조회", MENU, "운영통계", p.from() + "~" + p.to(), r.delivery().size(), ClientInfo.ip(http));
        return r;
    }

    /** 요약 표 지금 새로 고침 (보통은 1시간마다 DB가 함). 실패해도 이전 결과는 그대로 남음 */
    @PostMapping("/refresh")
    public StatsMapper.RefreshStatus refresh(@AuthenticationPrincipal LoginAdmin a, HttpServletRequest http) {
        a.requireDo(MENU);
        stats.refresh("관리자 " + a.adminId());
        admins.insertLog(a.adminId(), "수정", MENU, "통계새로고침", "전체", 1, ClientInfo.ip(http));
        return stats.refreshStatus();
    }

    /** 기본 = 오늘까지 30일. from만 오면 to = 오늘 */
    private static Period period(LocalDate from, LocalDate to) {
        LocalDate t = to != null ? to : LocalDate.now();
        LocalDate f = from != null ? from : t.minusDays(29);
        if (f.isAfter(t)) throw new AppException(HttpStatus.BAD_REQUEST, "VALIDATION", "시작일이 끝날보다 늦습니다.");
        long days = ChronoUnit.DAYS.between(f, t) + 1;
        if (days > MAX_DAYS) throw new AppException(HttpStatus.BAD_REQUEST, "VALIDATION", "기간은 1년(366일)까지 볼 수 있습니다.");
        return new Period(f, t, (int) days);
    }
}

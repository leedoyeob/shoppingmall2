package com.shop.admin.cost;

import com.shop.admin.AdminActor;
import com.shop.admin.AdminMapper;
import com.shop.admin.LoginAdmin;
import com.shop.common.AppException;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;

import java.time.LocalDate;
import java.util.List;
import java.util.Objects;

/**
 * 관리자 메뉴 '비용관리': 택배운임·포장재·광고비·인건비·임대료·기타 비용을 날짜별로 넣음 → 대시보드 손익(이익 = 순매출 - 상품원가 - 기타비용).
 * 지우지 않음: 고치기·취소는 이유를 받고, 바뀌기 전·후를 기타비용이력에 남김 (DB 프로시저 PR_COST_*, 관리자기록도 DB가 남김).
 * 대시보드 숫자는 통계를 새로 고칠 때 반영됨 (자동 또는 대시보드 '지금 새로 고침').
 */
@Service
@RequiredArgsConstructor
public class CostService {

    public static final List<String> TYPES = List.of("택배운임", "포장재", "광고비", "인건비", "임대료", "기타");
    static final long MAX_AMOUNT = 10_000_000_000L;   // 한 건 100억 원까지 (잘못 친 자릿수 막기)

    private final CostMapper costs;
    private final AdminMapper admins;
    private final AdminActor actor;

    public record ListView(List<String> types, LocalDate from, LocalDate to, long total, List<CostMapper.TypeSum> byType,
                           List<CostMapper.Row> rows) {
    }

    public ListView list(LoginAdmin a, LocalDate from, LocalDate to, String type, String status, String ip) {
        a.requireView("비용관리");
        LocalDate t = to == null ? LocalDate.now() : to;
        LocalDate f = from == null ? t.withDayOfMonth(1) : from;
        if (f.isAfter(t)) throw bad("기간을 확인해 주세요 (시작이 끝보다 뒤).");
        if (f.plusYears(1).isBefore(t)) throw bad("기간은 1년까지 볼 수 있어요.");
        if (type != null && !type.isEmpty() && !TYPES.contains(type)) throw bad("비용 종류를 확인해 주세요.");
        if (status != null && !status.isEmpty() && !"정상".equals(status) && !"취소".equals(status)) throw bad("상태를 확인해 주세요.");
        List<CostMapper.TypeSum> sums = costs.sumByType(f, t);
        List<CostMapper.Row> rows = costs.findList(f, t, type, status);
        admins.insertLog(a.adminId(), "조회", "비용관리", "기타비용", f + "~" + t, rows.size(), ip);
        return new ListView(TYPES, f, t, sums.stream().mapToLong(CostMapper.TypeSum::amount).sum(), sums, rows);
    }

    public record Detail(CostMapper.Row cost, List<CostMapper.History> history) {
    }

    public Detail detail(LoginAdmin a, long id) {
        a.requireView("비용관리");
        CostMapper.Row c = costs.findOne(id);
        if (c == null) throw notFound();
        return new Detail(c, costs.findHistory(id));
    }

    public long add(LoginAdmin a, LocalDate date, String type, long amount, String memo, String ip) {
        a.requireDo("비용관리");
        CostMapper.Add x = new CostMapper.Add();
        x.date = checkDate(date);
        x.type = checkType(type);
        x.amount = checkAmount(amount);
        x.memo = text(memo, 200, "내용");
        actor.run(a.adminId(), ip, () -> costs.add(x));
        return x.costId;
    }

    public void update(LoginAdmin a, long id, LocalDate date, String type, long amount, String memo, String reason, String ip) {
        a.requireDo("비용관리");
        LocalDate d = checkDate(date);
        String ty = checkType(type);
        long amt = checkAmount(amount);
        String m = text(memo, 200, "내용");
        String why = text(reason, 500, "고치는 이유");
        if (why == null) throw bad("왜 고치는지 적어 주세요 (기록에 남아요).");
        actor.run(a.adminId(), ip, () -> {
            CostMapper.Row c = costs.findOne(id);
            if (c == null) throw notFound();
            if ("취소".equals(c.status())) throw conflict("COST_CANCELED", "취소한 비용은 고치지 않습니다. 새로 넣어 주세요.");
            if (c.costDate().equals(d) && c.costType().equals(ty) && c.amount() == amt && Objects.equals(c.memo(), m)) {
                throw bad("바뀐 내용이 없습니다.");
            }
            costs.update(id, d, ty, amt, m, why);
        });
    }

    public void cancel(LoginAdmin a, long id, String reason, String ip) {
        a.requireDo("비용관리");
        String why = text(reason, 500, "취소 이유");
        if (why == null) throw bad("왜 취소하는지 적어 주세요 (기록에 남아요).");
        actor.run(a.adminId(), ip, () -> {
            CostMapper.Row c = costs.findOne(id);
            if (c == null) throw notFound();
            if ("취소".equals(c.status())) throw conflict("COST_CANCELED", "이미 취소한 비용입니다.");
            costs.cancel(id, why);
        });
    }

    private static LocalDate checkDate(LocalDate d) {
        if (d == null) throw bad("비용이 생긴 날을 넣어 주세요.");
        if (d.isAfter(LocalDate.now())) throw bad("비용일이 오늘보다 뒤입니다. 실제로 쓴 날에 넣어 주세요.");
        if (d.isBefore(LocalDate.now().minusYears(5))) throw bad("비용일을 확인해 주세요 (5년보다 전).");
        return d;
    }

    private static String checkType(String t) {
        if (t == null || !TYPES.contains(t)) throw bad("비용 종류를 골라 주세요.");
        return t;
    }

    private static long checkAmount(long v) {
        if (v < 1) throw bad("금액은 1원 이상이어야 해요.");
        if (v > MAX_AMOUNT) throw bad("금액이 너무 큽니다. 자릿수를 확인해 주세요.");
        return v;
    }

    private static String text(String s, int max, String label) {
        if (s == null || s.isBlank()) return null;
        String t = s.trim();
        if (t.length() > max) throw bad(label + "은(는) " + max + "자까지 적을 수 있어요.");
        return t;
    }

    private static AppException notFound() {
        return new AppException(HttpStatus.NOT_FOUND, "NOT_FOUND", "비용을 찾을 수 없습니다.");
    }

    private static AppException bad(String m) {
        return new AppException(HttpStatus.BAD_REQUEST, "VALIDATION", m);
    }

    private static AppException conflict(String code, String m) {
        return new AppException(HttpStatus.CONFLICT, code, m);
    }
}

package shop;

import java.util.List;
import java.util.Map;
import java.util.function.Supplier;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Component;
import org.springframework.transaction.support.TransactionTemplate;

/**
 * DB 접근 도우미.
 * shopweb DB의 트리거는 세션 변수로 "누가·어디서" 바꾸는지 기록하고 검사함 (@admin_id, @access_ip, @load_mode).
 * 그래서 모든 쓰기는 tx(...) 안에서: 한 트랜잭션 = 한 접속이라 SET한 변수가 그 트랜잭션의 문장에만 적용됨.
 * 시각은 전부 DB의 NOW()를 씀 (DB 시간대 = 한국, 프로그램 시간대와 상관없게).
 */
@Component
public class Db {
    public final JdbcTemplate jdbc;
    private final TransactionTemplate tx;

    public Db(JdbcTemplate jdbc, TransactionTemplate tx) {
        this.jdbc = jdbc;
        this.tx = tx;
    }

    /** adminId: 관리자가 하는 일이면 관리자 아이디, 고객이면 null. ip: 요청한 곳 */
    public <T> T tx(String adminId, String ip, Supplier<T> work) {
        return tx.execute(status -> {
            jdbc.update("SET @admin_id = ?, @access_ip = ?, @load_mode = 0, @delivery_load = 0", adminId, ip);
            try {
                return work.get();
            } finally {
                jdbc.update("SET @admin_id = NULL, @access_ip = NULL");
            }
        });
    }

    public void txRun(String adminId, String ip, Runnable work) {
        tx(adminId, ip, () -> { work.run(); return null; });
    }

    /** 번호표 (web/db/seed.sql의 SEQ_WEB_*, 공통 SEQ_ORDER_HISTORY 등) */
    public long next(String seq) {
        return jdbc.queryForObject("SELECT NEXTVAL(?)", Long.class, seq);
    }

    public List<Map<String, Object>> list(String sql, Object... args) {
        return jdbc.queryForList(sql, args);
    }

    public Map<String, Object> one(String sql, Object... args) {
        List<Map<String, Object>> r = jdbc.queryForList(sql, args);
        return r.isEmpty() ? null : r.get(0);
    }

    public int update(String sql, Object... args) {
        return jdbc.update(sql, args);
    }

    public long num(String sql, Object... args) {
        Number n = jdbc.queryForObject(sql, Number.class, args);
        return n == null ? 0 : n.longValue();
    }

    private static final org.slf4j.Logger LOG = org.slf4j.LoggerFactory.getLogger(Db.class);
    private static final Pattern RULE = Pattern.compile("^(-20\\d{3})\\s+(?:TRG_\\w+\\s+|PR_\\w+\\s+)?(.*)$", Pattern.DOTALL);

    /** 화면에 보일 오류 문장: 프로그램 규칙(ShopException)은 그대로, DB 규칙(-20xxx)은 번호와 설명 */
    public static String friendly(Throwable e) {
        if (e instanceof ShopException) return e.getMessage();
        Throwable r = e;
        while (r.getCause() != null && r.getCause() != r) r = r.getCause();
        String m = r.getMessage() == null ? r.toString() : r.getMessage();
        Matcher x = RULE.matcher(m.trim());
        if (x.matches()) return "DB 규칙에 막혔어요 (" + x.group(1) + "): " + x.group(2);
        String ref = Long.toString(System.currentTimeMillis() % 1_000_000, 36).toUpperCase();   // 고객에게는 접수 번호만, 자세한 내용은 서버 기록에
        LOG.error("처리 실패 [{}]", ref, e);
        return "처리하지 못했어요. 잠시 뒤 다시 해 주세요 (오류 번호 " + ref + ")";
    }
}

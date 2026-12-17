package shop.auth;

import java.util.Map;
import java.util.Set;
import java.util.stream.Collectors;

import org.springframework.security.crypto.bcrypt.BCryptPasswordEncoder;
import org.springframework.stereotype.Service;

import jakarta.servlet.http.HttpSession;
import shop.Db;

/** 로그인: 회원(MEMBER.LOGIN_ID)과 관리자(ADMIN.ADMIN_ID)는 따로. 세션에 담아 둠 */
@Service
public class Auth {
    public record Member(long id, String loginId, String name, String grade) {}
    public record Admin(String id, String name, Set<String> perms) {
        /** 관리자메뉴권한: 메뉴(주문·배송…)마다 조회/처리. 처리 권한이 있어야 바꿀 수 있음 */
        public boolean can(String menu) { return perms.contains(menu + ":처리"); }
        public boolean canView(String menu) { return can(menu) || perms.contains(menu + ":조회"); }
    }

    public static final String MEMBER = "member", ADMIN = "admin";
    public static final BCryptPasswordEncoder BCRYPT = new BCryptPasswordEncoder();
    private final Db db;

    public Auth(Db db) {
        this.db = db;
    }

    /** 로그인 결과: 성공이면 member, 실패면 error (화면에 그대로) */
    public record Login(Member member, String error) {}

    public static final int MAX_FAIL = 5, LOCK_MINUTES = 30;
    private static final String DUMMY = BCRYPT.encode("no-such-user");   // 없는 아이디도 같은 시간이 걸리게

    /**
     * 회원 로그인: 5번 연속 틀리면 30분 잠금 (MEMBER.LOGIN_FAIL_COUNT·LOCKED_AT), 성공·실패 모두 로그인이력에 남김.
     * 없는 아이디와 틀린 비밀번호는 같은 문장으로 (아이디가 있는지 알려 주지 않음)
     */
    public Login loginMember(String loginId, String password, String ip, String userAgent) {
        return db.tx(null, ip, () -> {
            Map<String, Object> m = db.one("""
                    SELECT m.MEMBER_ID, m.LOGIN_ID, m.MEMBER_NAME, m.PASSWORD_HASH, m.MEMBER_STATUS, g.GRADE_NAME, m.LOGIN_FAIL_COUNT,
                           (m.LOCKED_AT IS NOT NULL AND m.LOCKED_AT > NOW() - INTERVAL %d MINUTE) LOCKED,
                           (m.LOCKED_AT IS NOT NULL AND m.LOCKED_AT <= NOW() - INTERVAL %d MINUTE) LOCK_OVER,
                           GREATEST(1, CEIL(TIMESTAMPDIFF(SECOND, NOW(), m.LOCKED_AT + INTERVAL %d MINUTE) / 60)) LEFT_MIN
                      FROM MEMBER m JOIN MEMBER_GRADE g ON g.GRADE_ID = m.GRADE_ID WHERE m.LOGIN_ID = ? FOR UPDATE""".formatted(LOCK_MINUTES, LOCK_MINUTES, LOCK_MINUTES), loginId);
            String wrong = "아이디 또는 비밀번호가 맞지 않아요";
            if (m == null) {
                BCRYPT.matches(password == null ? "" : password, DUMMY);
                return new Login(null, wrong);
            }
            Object id = m.get("MEMBER_ID");
            if (((Number) m.get("LOCKED")).intValue() == 1) {
                loginHistory(id, "잠김", ip, userAgent);
                return new Login(null, "비밀번호를 " + MAX_FAIL + "번 틀려 로그인이 잠겼어요. " + m.get("LEFT_MIN") + "분 뒤에 다시 해 주세요");
            }
            int fails = ((Number) m.get("LOCK_OVER")).intValue() == 1 ? 0 : ((Number) m.get("LOGIN_FAIL_COUNT")).intValue();
            if (!matches(password, m.get("PASSWORD_HASH"))) {
                fails++;
                boolean lock = fails >= MAX_FAIL;
                db.update("UPDATE MEMBER SET LOGIN_FAIL_COUNT = ?, LOCKED_AT = IF(?, NOW(), NULL) WHERE MEMBER_ID = ?", lock ? 0 : fails, lock, id);
                loginHistory(id, "비번오류", ip, userAgent);
                return new Login(null, lock ? "비밀번호를 " + MAX_FAIL + "번 틀려 " + LOCK_MINUTES + "분 동안 로그인이 잠겼어요"
                        : wrong + " (" + fails + "/" + MAX_FAIL + "회, " + MAX_FAIL + "회 틀리면 " + LOCK_MINUTES + "분 잠금)");
            }
            String st = (String) m.get("MEMBER_STATUS");
            if (!"정상".equals(st)) {                       // 휴면·정지·탈퇴는 로그인 못 함
                loginHistory(id, st, ip, userAgent);
                return new Login(null, switch (st) {
                    case "휴면" -> "오래 쓰지 않아 휴면 처리된 계정이에요. 고객센터(1588-0000)에서 풀어 드려요";
                    case "정지" -> "이용이 정지된 계정이에요. 고객센터(1588-0000)로 문의해 주세요";
                    default -> wrong;
                });
            }
            db.update("UPDATE MEMBER SET LOGIN_FAIL_COUNT = 0, LOCKED_AT = NULL WHERE MEMBER_ID = ? AND (LOGIN_FAIL_COUNT <> 0 OR LOCKED_AT IS NOT NULL)", id);
            loginHistory(id, null, ip, userAgent);          // 성공: DB(TRG_LOGIN_LAST)가 최종 로그인 시각을 맞춤
            return new Login(member(((Number) id).longValue()), null);
        });
    }

    /** 세션에 담을 회원 정보 (등급·이름이 바뀌면 다시 읽음) */
    public Member member(long memberId) {
        Map<String, Object> m = db.one("SELECT m.MEMBER_ID, m.LOGIN_ID, m.MEMBER_NAME, g.GRADE_NAME FROM MEMBER m JOIN MEMBER_GRADE g ON g.GRADE_ID = m.GRADE_ID WHERE m.MEMBER_ID = ?", memberId);
        return new Member(memberId, (String) m.get("LOGIN_ID"), (String) m.get("MEMBER_NAME"), (String) m.get("GRADE_NAME"));
    }

    private void loginHistory(Object memberId, String fail, String ip, String ua) {
        db.update("""
                INSERT INTO LOGIN_HISTORY (LOGIN_HISTORY_ID, MEMBER_ID, LOGIN_AT, LOGIN_METHOD, LOGIN_SUCCESS_YN, FAIL_REASON, ACCESS_IP, USER_AGENT)
                VALUES (?, ?, NOW(), '자체로그인', ?, ?, ?, ?)""",
                db.next("SEQ_WEB_LOGIN_HISTORY"), memberId, fail == null ? "Y" : "N", fail, ip, ua == null ? null : ua.substring(0, Math.min(500, ua.length())));
    }

    // 관리자: 아이디+IP마다 5번 틀리면 15분 막음 (메모리. 관리자 잠금 상태는 다른 관리자가 풀어야 해서 자동 잠금에는 안 씀)
    private final java.util.concurrent.ConcurrentHashMap<String, long[]> adminFails = new java.util.concurrent.ConcurrentHashMap<>();

    public String adminBlocked(String adminId, String ip) {
        long[] f = adminFails.get(adminId + "|" + ip);
        if (f == null || f[0] < MAX_FAIL) return null;
        long left = f[1] + 15 * 60_000L - System.currentTimeMillis();
        if (left <= 0) { adminFails.remove(adminId + "|" + ip); return null; }
        return "로그인을 " + MAX_FAIL + "번 틀려 " + (left / 60_000 + 1) + "분 동안 막혔어요";
    }

    public void adminResult(String adminId, String ip, boolean ok) {
        String k = adminId + "|" + ip;
        if (ok) { adminFails.remove(k); return; }
        adminFails.compute(k, (x, f) -> f == null ? new long[] { 1, System.currentTimeMillis() } : new long[] { f[0] + 1, System.currentTimeMillis() });
    }

    public Admin loginAdmin(String adminId, String password) {
        Map<String, Object> a = db.one("SELECT ADMIN_ID, ADMIN_NAME, PASSWORD_HASH, ADMIN_STATUS FROM ADMIN WHERE ADMIN_ID = ? AND ACCOUNT_TYPE = '사람'", adminId);
        if (a == null) { BCRYPT.matches(password == null ? "" : password, DUMMY); return null; }
        if (!matches(password, a.get("PASSWORD_HASH"))) return null;
        if (!"재직".equals(a.get("ADMIN_STATUS"))) return null;     // 휴직·잠금·퇴사는 로그인 못 함
        Set<String> perms = db.list("SELECT MENU, ACCESS_LEVEL FROM ADMIN_MENU WHERE ADMIN_ID = ?", adminId).stream()
                .map(r -> r.get("MENU") + ":" + r.get("ACCESS_LEVEL")).collect(Collectors.toSet());
        return new Admin((String) a.get("ADMIN_ID"), (String) a.get("ADMIN_NAME"), perms);
    }

    /** 비밀번호 해시는 관리자·백엔드(React)와 같은 모양 {bcrypt}$2a$… 로 저장 (같은 DB를 같이 씀) */
    public static final String PREFIX = "{bcrypt}";

    public static String hash(String raw) { return PREFIX + BCRYPT.encode(raw); }

    /** 접두어가 있든 없든(예전 $2a$…) 읽음 */
    public static boolean matches(String raw, Object hash) {
        if (raw == null || !(hash instanceof String h)) return false;
        if (h.startsWith(PREFIX)) h = h.substring(PREFIX.length());
        return h.startsWith("$2a$") && BCRYPT.matches(raw, h);
    }

    public static Member member(HttpSession s) { return (Member) s.getAttribute(MEMBER); }
    public static Admin admin(HttpSession s) { return (Admin) s.getAttribute(ADMIN); }
}

package shop.auth;

import java.util.Map;

import org.springframework.security.crypto.bcrypt.BCryptPasswordEncoder;
import org.springframework.stereotype.Service;

import jakarta.servlet.http.HttpSession;
import shop.Db;

/** 회원 로그인 (MEMBER.LOGIN_ID). 세션에 담아 둠. 관리자 로그인은 관리자 화면(React)이 맡음 */
@Service
public class Auth {
    public record Member(long id, String loginId, String name, String grade) {}

    public static final String MEMBER = "member";
    public static final BCryptPasswordEncoder BCRYPT = new BCryptPasswordEncoder();
    private final Db db;

    public Auth(Db db) {
        this.db = db;
    }

    /** 로그인 결과: 성공이면 member, 실패면 error (화면에 그대로) */
    /** member = 로그인 성공, dormantId = 비밀번호는 맞았지만 휴면 (휴대폰 본인 확인으로 풀 수 있음) */
    public record Login(Member member, String error, Long dormantId) {
        Login(Member member, String error) { this(member, error, null); }
    }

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
                if ("휴면".equals(st)) return new Login(null, "오래 로그인하지 않아 휴면 계정이 됐어요. 가입한 휴대폰으로 본인 확인을 하면 바로 다시 쓸 수 있어요", ((Number) id).longValue());
                return new Login(null, switch (st) {
                    case "휴면" -> "오래 로그인하지 않아 휴면 계정이 됐어요. 가입한 휴대폰으로 본인 확인을 하면 바로 다시 쓸 수 있어요";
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
        loginHistory(memberId, "자체로그인", fail, ip, ua);
    }

    /** 로그인이력 (방법: 자체로그인·카카오·네이버·구글). 성공이면 DB(TRG_LOGIN_LAST)가 최종 로그인 시각을 맞춤 */
    public void loginHistory(Object memberId, String method, String fail, String ip, String ua) {
        db.update("""
                INSERT INTO LOGIN_HISTORY (LOGIN_HISTORY_ID, MEMBER_ID, LOGIN_AT, LOGIN_METHOD, LOGIN_SUCCESS_YN, FAIL_REASON, ACCESS_IP, USER_AGENT)
                VALUES (?, ?, NOW(), ?, ?, ?, ?, ?)""",
                db.next("SEQ_WEB_LOGIN_HISTORY"), memberId, method, fail == null ? "Y" : "N", fail, ip, ua == null ? null : ua.substring(0, Math.min(500, ua.length())));
    }

    /** 비밀번호 해시는 관리자 화면(React) 백엔드와 같은 모양 {bcrypt}$2a$… 로 저장 (같은 DB를 같이 씀) */
    public static final String PREFIX = "{bcrypt}";

    public static String hash(String raw) { return PREFIX + BCRYPT.encode(raw); }

    /** 접두어가 있든 없든(예전 $2a$…) 읽음 */
    public static boolean matches(String raw, Object hash) {
        if (raw == null || !(hash instanceof String h)) return false;
        if (h.startsWith(PREFIX)) h = h.substring(PREFIX.length());
        return h.startsWith("$2a$") && BCRYPT.matches(raw, h);
    }

    public static Member member(HttpSession s) { return (Member) s.getAttribute(MEMBER); }
}

package shop.member;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.security.SecureRandom;
import java.util.Base64;
import java.util.HexFormat;
import java.util.List;
import java.util.Map;

import org.springframework.stereotype.Service;

import jakarta.servlet.http.HttpSession;
import shop.Db;
import shop.ShopException;
import shop.auth.Auth;
import shop.auth.PhoneCode;

/**
 * 로그인 전 계정 찾기 (관리자 화면 백엔드의 AccountService와 같은 규칙).
 * 아이디 찾기: 이름 + 휴대폰 → 인증하면 그 이름·번호의 아이디를 모두 보여 줌.
 * 비밀번호 찾기: 아이디 + 휴대폰 → 인증하고 회원 번호와 맞으면 재설정값(30분, 한 번, DB에는 해시만) → 새 비밀번호.
 *   재설정하면 로그인 실패 횟수·잠금도 풀림. 인증번호는 회원이 있든 없든 보냄 (보내기만으로 가입 여부를 알 수 없게).
 */
@Service
public class AccountService {
    public static final int RESET_MINUTES = 30;
    private static final String RESET_KEY = "resetToken";
    private static final SecureRandom RANDOM = new SecureRandom();
    private final Db db;
    private final PhoneCode phones;

    public AccountService(Db db, PhoneCode phones) {
        this.db = db;
        this.phones = phones;
    }

    public String sendFindId(HttpSession s, String name, String phone) {
        return phones.send(s, PhoneCode.FIND_ID, phone, MemberService.need(name, "이름을 적어 주세요"));
    }

    /** 한 번 보면 끝 (다시 보려면 다시 인증) */
    public List<Map<String, Object>> findId(HttpSession s, String name, String phone, String code) {
        PhoneCode.Attempt a = phones.verify(s, PhoneCode.FIND_ID, phone, MemberService.need(name, "이름을 적어 주세요"), code);
        phones.clear(s, PhoneCode.FIND_ID);
        return db.list("""
                SELECT LOGIN_ID, DATE_FORMAT(JOINED_AT, '%Y-%m-%d') JOINED, MEMBER_STATUS FROM MEMBER
                 WHERE MEMBER_NAME = ? AND MEMBER_PHONE = ? AND LOGIN_ID IS NOT NULL AND MEMBER_STATUS <> '탈퇴' ORDER BY JOINED_AT""", name.trim(), a.phone());
    }

    public String sendReset(HttpSession s, String loginId, String phone) {
        return phones.send(s, PhoneCode.RESET_PASSWORD, phone, MemberService.need(loginId, "아이디를 적어 주세요"));
    }

    /** 인증번호가 맞고 아이디·휴대폰이 같은 회원이면 재설정값을 세션에 둠. 결과(성공·실패)는 본인인증이력에 */
    public void verifyReset(HttpSession s, String loginId, String phone, String code, String ip) {
        PhoneCode.Attempt a = phones.verify(s, PhoneCode.RESET_PASSWORD, phone, MemberService.need(loginId, "아이디를 적어 주세요"), code);
        phones.clear(s, PhoneCode.RESET_PASSWORD);
        Map<String, Object> t = db.one("SELECT MEMBER_ID, MEMBER_PHONE FROM MEMBER WHERE LOGIN_ID = ? AND MEMBER_STATUS <> '탈퇴' AND PASSWORD_HASH IS NOT NULL", loginId.trim());
        boolean match = t != null && a.phone().equals(t.get("MEMBER_PHONE"));
        if (t != null) {
            db.txRun(null, ip, () -> db.update("INSERT INTO AUTH_HISTORY (MEMBER_ID, AUTH_METHOD, AUTH_PURPOSE, AUTH_SUCCESS_YN, AUTH_AT) VALUES (?, '휴대폰', '비번찾기', ?, ?)",
                    t.get("MEMBER_ID"), match ? "Y" : "N", a.verifiedAt()));
        }
        if (!match) throw new ShopException("아이디와 휴대폰 번호가 맞는 회원이 없어요");
        byte[] raw = new byte[32];
        RANDOM.nextBytes(raw);
        String token = Base64.getUrlEncoder().withoutPadding().encodeToString(raw);
        db.txRun(null, ip, () -> db.update("""
                UPDATE MEMBER SET RESET_TOKEN_HASH = ?, RESET_TOKEN_EXPIRES_AT = NOW() + INTERVAL ? MINUTE, RESET_TOKEN_USED_AT = NULL, UPDATED_BY = 'SELF'
                 WHERE MEMBER_ID = ?""", sha256(token), RESET_MINUTES, t.get("MEMBER_ID")));
        s.setAttribute(RESET_KEY, new String[]{token, loginId.trim()});
    }

    /** 재설정 단계인지 (아이디를 돌려줌, 아니면 null) */
    public String resetting(HttpSession s) {
        return s.getAttribute(RESET_KEY) instanceof String[] t ? t[1] : null;
    }

    public void resetPassword(HttpSession s, String password, String password2, String ip) {
        String[] t = s.getAttribute(RESET_KEY) instanceof String[] x ? x : null;
        if (t == null) throw new ShopException("처음부터 다시 해 주세요");
        MemberService.checkPassword(password, password2, t[1]);
        db.txRun(null, ip, () -> {
            Map<String, Object> o = db.one("""
                    SELECT MEMBER_ID, PASSWORD_HASH FROM MEMBER
                     WHERE RESET_TOKEN_HASH = ? AND RESET_TOKEN_USED_AT IS NULL AND RESET_TOKEN_EXPIRES_AT > NOW() AND MEMBER_STATUS <> '탈퇴' FOR UPDATE""", sha256(t[0]));
            if (o == null) {
                s.removeAttribute(RESET_KEY);
                throw new ShopException("비밀번호 재설정 시간이 지났거나 이미 바꿨어요. 처음부터 다시 해 주세요");
            }
            if (Auth.matches(password, o.get("PASSWORD_HASH"))) throw new ShopException("지금 비밀번호와 다른 비밀번호를 넣어 주세요");
            db.update("""
                    UPDATE MEMBER SET PASSWORD_HASH = ?, PASSWORD_CHANGED_AT = NOW(), LOGIN_FAIL_COUNT = 0, LOCKED_AT = NULL, RESET_TOKEN_USED_AT = NOW(), UPDATED_BY = 'SELF'
                     WHERE MEMBER_ID = ?""", Auth.hash(password), o.get("MEMBER_ID"));
            db.update("""
                    INSERT INTO MEMBER_HISTORY (MEMBER_HISTORY_ID, MEMBER_ID, HISTORY_TYPE, TARGET_ITEM, BEFORE_VALUE, AFTER_VALUE, ACTOR, ACCESS_IP, OCCURRED_AT, CREATED_BY)
                    VALUES (NEXTVAL('SEQ_MEMBER_HISTORY'), ?, '정보변경', '비밀번호', NULL, NULL, '본인', ?, NOW(), 'SELF')""", o.get("MEMBER_ID"), ip);
        });
        s.removeAttribute(RESET_KEY);
    }

    static String sha256(String v) {
        try {
            return HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256").digest(v.getBytes(StandardCharsets.UTF_8)));
        } catch (NoSuchAlgorithmException e) {
            throw new IllegalStateException(e);
        }
    }
}

package shop.member;

import java.util.List;
import java.util.Map;
import java.util.regex.Pattern;

import org.springframework.stereotype.Service;

import shop.Db;
import shop.ShopException;
import shop.auth.Auth;

/**
 * 회원: 가입(약관 동의 + 가입축하 쿠폰·적립금), 정보 수정, 비밀번호 변경, 배송지, 마케팅 수신 동의, 탈퇴.
 * 모든 변경은 DB 규칙 그대로 (약관동의이력은 고치지 않고 새 행, 적립금은 내역 행으로)
 */
@Service
public class MemberService {
    public record Join(String loginId, String password, String password2, String name, String phone, String email,
                       String birth, String gender, boolean agreeTerms, boolean agreePrivacy, boolean agreeMarketing, boolean over14) {}
    public record Profile(String name, String phone, String email, String nickname, Integer height, Integer weight) {}
    public record Address(String alias, String name, String phone, String zipcode, String road, String detail, boolean makeDefault) {}

    static final Pattern LOGIN_ID = Pattern.compile("^[a-z][a-z0-9_]{3,19}$");
    static final Pattern PHONE = Pattern.compile("^01[016789]-?\\d{3,4}-?\\d{4}$");
    static final Pattern EMAIL = Pattern.compile("^[\\w.+-]+@[\\w-]+(\\.[\\w-]+)+$");
    static final Pattern ZIP = Pattern.compile("^\\d{5}$");
    public static final long JOIN_POINT = 2000;

    private final Db db;
    private final boolean demo;

    public MemberService(Db db, @org.springframework.beans.factory.annotation.Value("${shop.demo:false}") boolean demo) {
        this.db = db;
        this.demo = demo;
    }

    /** 공개 데모: 여러 방문자가 함께 쓰는 샘플 계정(user1~)은 비밀번호 변경·탈퇴를 막음 (직접 가입한 계정은 그대로) */
    private void guardDemo(long memberId, String what) {
        if (!demo) return;
        Map<String, Object> m = db.one("SELECT LOGIN_ID FROM MEMBER WHERE MEMBER_ID = ?", memberId);
        if (m != null && m.get("LOGIN_ID") != null && ((String) m.get("LOGIN_ID")).matches("user\\d+") && memberId < 100)
            throw new ShopException("데모 계정은 여러 사람이 함께 써서 " + what + "을 막아 두었어요. 회원가입한 계정으로 해 보세요");
    }

    // ── 가입 ─────────────────────────────────────

    public long join(Join j, String ip) {
        String id = need(j.loginId(), "아이디를 적어 주세요").toLowerCase();
        if (!LOGIN_ID.matcher(id).matches()) throw new ShopException("아이디는 영문 소문자로 시작하는 4~20자 (영문 소문자·숫자·_)로 적어 주세요");
        checkPassword(j.password(), j.password2(), id);
        String name = need(j.name(), "이름을 적어 주세요");
        if (name.length() > 50) throw new ShopException("이름이 너무 길어요");
        String phone = phone(j.phone());
        String email = email(j.email(), true);
        if (!j.over14()) throw new ShopException("만 14세 이상만 가입할 수 있어요");
        if (!j.agreeTerms() || !j.agreePrivacy()) throw new ShopException("필수 약관(이용약관·개인정보 수집이용)에 동의해 주세요");
        String gender = j.gender() == null || j.gender().isBlank() ? null : j.gender();
        if (gender != null && !gender.equals("남") && !gender.equals("여")) gender = null;
        String birth = j.birth() == null || j.birth().isBlank() ? null : j.birth();
        if (birth != null && !birth.matches("^(19|20)\\d{2}-\\d{2}-\\d{2}$")) throw new ShopException("생년월일은 2000-01-31처럼 적어 주세요");
        final String g = gender;
        return db.tx(null, ip, () -> {
            if (db.num("SELECT COUNT(*) FROM MEMBER WHERE LOGIN_ID = ?", id) > 0) throw new ShopException("이미 쓰는 아이디예요");
            if (db.num("SELECT COUNT(*) FROM MEMBER WHERE MEMBER_PHONE = ? AND MEMBER_STATUS <> '탈퇴'", phone) > 0)
                throw new ShopException("이 휴대전화로 가입한 계정이 있어요. 아이디 찾기는 고객센터(1588-0000)로 문의해 주세요");
            long memberId = db.next("SEQ_WEB_MEMBER");
            long grade = db.num("SELECT GRADE_ID FROM MEMBER_GRADE WHERE GRADE_STATUS = '사용' ORDER BY GRADE_LEVEL LIMIT 1");
            db.update("""
                    INSERT INTO MEMBER (MEMBER_ID, MEMBER_NAME, MEMBER_PHONE, MEMBER_EMAIL, BIRTH_DATE, GENDER, PHONE_VERIFIED_YN, EMAIL_VERIFIED_YN,
                                        GRADE_ID, MEMBER_STATUS, JOIN_PATH, JOINED_AT, LOGIN_ID, PASSWORD_HASH, PASSWORD_CHANGED_AT, LOGIN_FAIL_COUNT, TOTAL_POINT)
                    VALUES (?, ?, ?, ?, ?, ?, 'N', 'N', ?, '정상', '자체가입', NOW(), ?, ?, NOW(), 0, 0)""",
                    memberId, name, phone, email, birth, g, grade, id, Auth.hash(j.password()));
            welcome(memberId, j.agreeMarketing(), ip);
            return memberId;
        });
    }

    /** 소셜 가입 (아이디·비밀번호 없음): 휴대폰 인증을 마친 번호 + 약관 동의. 가입 경로 = 업체 이름 (카카오·네이버·구글) */
    public long joinSocial(String joinPath, String name, shop.auth.PhoneCode.Attempt verified, String email, String birth, String gender,
                           boolean agreeTerms, boolean agreePrivacy, boolean agreeMarketing, boolean over14, String ip) {
        String nm = need(name, "이름을 적어 주세요");
        if (nm.length() > 50) throw new ShopException("이름이 너무 길어요");
        String em = email(email, false);
        if (!over14) throw new ShopException("만 14세 이상만 가입할 수 있어요");
        if (!agreeTerms || !agreePrivacy) throw new ShopException("필수 약관(이용약관·개인정보 수집이용)에 동의해 주세요");
        String gd = gender == null || !(gender.equals("남") || gender.equals("여")) ? null : gender;
        String bd = birth == null || birth.isBlank() ? null : birth;
        if (bd != null && !bd.matches("^(19|20)\\d{2}-\\d{2}-\\d{2}$")) throw new ShopException("생년월일은 2000-01-31처럼 적어 주세요");
        return db.tx(null, ip, () -> {
            if (db.num("SELECT COUNT(*) FROM MEMBER WHERE MEMBER_PHONE = ? AND MEMBER_STATUS <> '탈퇴'", verified.phone()) > 0)
                throw new ShopException("이 휴대전화로 가입한 계정이 있어요. 그 계정으로 로그인한 뒤 마이페이지에서 소셜 계정을 연결해 주세요");
            long memberId = db.next("SEQ_WEB_MEMBER");
            long grade = db.num("SELECT GRADE_ID FROM MEMBER_GRADE WHERE GRADE_STATUS = '사용' ORDER BY GRADE_LEVEL LIMIT 1");
            db.update("""
                    INSERT INTO MEMBER (MEMBER_ID, MEMBER_NAME, MEMBER_PHONE, MEMBER_EMAIL, BIRTH_DATE, GENDER, PHONE_VERIFIED_YN, PHONE_VERIFIED_AT, EMAIL_VERIFIED_YN,
                                        GRADE_ID, MEMBER_STATUS, JOIN_PATH, JOINED_AT, LOGIN_FAIL_COUNT, TOTAL_POINT)
                    VALUES (?, ?, ?, ?, ?, ?, 'Y', ?, 'N', ?, '정상', ?, NOW(), 0, 0)""",
                    memberId, nm, verified.phone(), em, bd, gd, verified.verifiedAt(), grade, joinPath);
            db.update("INSERT INTO AUTH_HISTORY (MEMBER_ID, AUTH_METHOD, AUTH_PURPOSE, AUTH_SUCCESS_YN, AUTH_AT) VALUES (?, '휴대폰', '가입', 'Y', ?)",
                    memberId, verified.verifiedAt());
            welcome(memberId, agreeMarketing, ip);
            return memberId;
        });
    }

    /** 가입 뒤: 약관 동의 이력 (필수 2개 동의 + 쇼핑정보 수신 동의/거부, 거부도 남김) + 가입축하 쿠폰·적립금 */
    private void welcome(long memberId, boolean marketing, String ip) {
            for (var t : db.list("SELECT TERMS_ID, TERMS_TYPE FROM TERMS WHERE TERMS_STATUS = '시행중' AND TERMS_TYPE IN ('이용약관', '개인정보', '쇼핑정보 수신')")) {
                boolean mk = "쇼핑정보 수신".equals(t.get("TERMS_TYPE"));
                agree(memberId, t.get("TERMS_ID"), !mk || marketing ? "동의" : "거부", mk && marketing ? "SMS" : null, "가입", ip);
            }
            // 가입축하: 자동 발급 쿠폰 + 적립금
            for (var c : db.list("""
                    SELECT COUPON_ID, VALIDITY_TYPE, VALID_TO, VALID_DAYS_AFTER_ISSUE FROM COUPON
                     WHERE AUTO_ISSUE_YN = 'Y' AND AUTO_ISSUE_CONDITION = '가입축하' AND COUPON_STATUS = '발급중' AND NOW() >= ISSUE_START_AT AND NOW() < ISSUE_END_AT""")) {
                db.update("""
                        INSERT INTO MEMBER_COUPON (MEMBER_COUPON_ID, MEMBER_ID, COUPON_ID, ISSUE_PATH, HOLD_STATUS, ISSUED_AT, EXPIRES_AT, CREATED_BY, UPDATED_BY)
                        VALUES (?, ?, ?, '자동', '사용가능', NOW(), IF(? = '고정기간', ?, NOW() + INTERVAL ? DAY), 'WEB', 'WEB')""",
                        db.next("SEQ_WEB_MEMBER_COUPON"), memberId, c.get("COUPON_ID"), c.get("VALIDITY_TYPE"), c.get("VALID_TO"),
                        c.get("VALID_DAYS_AFTER_ISSUE") == null ? 0 : c.get("VALID_DAYS_AFTER_ISSUE"));
            }
            db.update("""
                    INSERT INTO POINT_HISTORY (POINT_HISTORY_ID, MEMBER_ID, POINT_TYPE, POINT_AMOUNT, BALANCE_AFTER, REASON, OCCURRED_AT, EXPIRE_DATE, CREATED_BY, UPDATED_BY)
                    VALUES (?, ?, '적립', ?, ?, '가입 축하', NOW(), NOW() + INTERVAL 1 YEAR, 'WEB', 'WEB')""",
                    db.next("SEQ_WEB_POINT_HISTORY"), memberId, JOIN_POINT, JOIN_POINT);
    }

    public boolean loginIdTaken(String id) {
        return db.num("SELECT COUNT(*) FROM MEMBER WHERE LOGIN_ID = ?", id == null ? "" : id.trim().toLowerCase()) > 0;
    }

    private void agree(long memberId, Object termsId, String status, String channel, String path, String ip) {
        db.update("""
                INSERT INTO TERMS_AGREEMENT (TERMS_AGREE_ID, MEMBER_ID, TERMS_ID, AGREE_STATUS, MARKETING_CHANNEL, AGREED_AT, AGREE_IP, AGREE_PATH, WITHDRAWN_AT)
                VALUES (?, ?, ?, ?, ?, NOW(), ?, ?, IF(? = '철회', NOW(), NULL))""",
                db.next("SEQ_WEB_TERMS_AGREE"), memberId, termsId, status, channel, ip, path, status);
    }

    // ── 정보 수정 ─────────────────────────────────────

    public Map<String, Object> profile(long memberId) {
        return db.one("""
                SELECT m.LOGIN_ID, m.MEMBER_NAME, m.MEMBER_PHONE, m.MEMBER_EMAIL, DATE_FORMAT(m.BIRTH_DATE, '%Y-%m-%d') BIRTH, m.GENDER, m.NICKNAME, m.HEIGHT, m.WEIGHT,
                       DATE_FORMAT(m.JOINED_AT, '%Y-%m-%d') JOINED, DATE_FORMAT(m.PASSWORD_CHANGED_AT, '%Y-%m-%d') PW_CHANGED, m.TOTAL_POINT,
                       g.GRADE_NAME, g.DISCOUNT_RATE, g.POINT_RATE, g.FREE_SHIPPING_YN,
                       (SELECT a.AGREE_STATUS FROM TERMS_AGREEMENT a JOIN TERMS t ON t.TERMS_ID = a.TERMS_ID
                         WHERE a.MEMBER_ID = m.MEMBER_ID AND t.TERMS_TYPE = '쇼핑정보 수신' ORDER BY a.AGREED_AT DESC, a.TERMS_AGREE_ID DESC LIMIT 1) MARKETING
                  FROM MEMBER m JOIN MEMBER_GRADE g ON g.GRADE_ID = m.GRADE_ID WHERE m.MEMBER_ID = ?""", memberId);
    }

    public void updateProfile(long memberId, Profile p, String ip) {
        String name = need(p.name(), "이름을 적어 주세요");
        String phone = phone(p.phone());
        String email = email(p.email(), true);
        String nick = p.nickname() == null || p.nickname().isBlank() ? null : p.nickname().trim();
        if (nick != null && nick.length() > 30) throw new ShopException("닉네임은 30자까지예요");
        if (p.height() != null && (p.height() < 50 || p.height() > 250)) throw new ShopException("키는 50~250cm로 적어 주세요");
        if (p.weight() != null && (p.weight() < 10 || p.weight() > 300)) throw new ShopException("몸무게는 10~300kg로 적어 주세요");
        db.txRun(null, ip, () -> {
            if (nick != null && db.num("SELECT COUNT(*) FROM MEMBER WHERE NICKNAME = ? AND MEMBER_ID <> ?", nick, memberId) > 0)
                throw new ShopException("다른 회원이 쓰는 닉네임이에요");
            if (db.num("SELECT COUNT(*) FROM MEMBER WHERE MEMBER_PHONE = ? AND MEMBER_STATUS <> '탈퇴' AND MEMBER_ID <> ?", phone, memberId) > 0)
                throw new ShopException("다른 계정이 쓰는 휴대전화예요");
            db.update("""
                    UPDATE MEMBER SET MEMBER_NAME = ?, MEMBER_EMAIL = ?, NICKNAME = ?, HEIGHT = ?, WEIGHT = ?,
                           PHONE_VERIFIED_YN = IF(MEMBER_PHONE = ?, PHONE_VERIFIED_YN, 'N'), PHONE_VERIFIED_AT = IF(MEMBER_PHONE = ?, PHONE_VERIFIED_AT, NULL),
                           EMAIL_VERIFIED_YN = IF(MEMBER_EMAIL <=> ?, EMAIL_VERIFIED_YN, 'N'), EMAIL_VERIFIED_AT = IF(MEMBER_EMAIL <=> ?, EMAIL_VERIFIED_AT, NULL),
                           MEMBER_PHONE = ?
                     WHERE MEMBER_ID = ?""",
                    name, email, nick, p.height(), p.weight(), phone, phone, email, email, phone, memberId);
        });
    }

    public void changePassword(long memberId, String current, String next, String next2, String ip) {
        guardDemo(memberId, "비밀번호 변경");
        db.txRun(null, ip, () -> {
            Map<String, Object> m = db.one("SELECT LOGIN_ID, PASSWORD_HASH FROM MEMBER WHERE MEMBER_ID = ? FOR UPDATE", memberId);
            if (current == null || !Auth.matches(current, m.get("PASSWORD_HASH"))) throw new ShopException("지금 비밀번호가 맞지 않아요");
            checkPassword(next, next2, (String) m.get("LOGIN_ID"));
            if (Auth.matches(next, m.get("PASSWORD_HASH"))) throw new ShopException("지금과 다른 비밀번호를 적어 주세요");
            db.update("UPDATE MEMBER SET PASSWORD_HASH = ?, PASSWORD_CHANGED_AT = NOW(), LOGIN_FAIL_COUNT = 0, LOCKED_AT = NULL WHERE MEMBER_ID = ?",
                    Auth.hash(next), memberId);
        });
    }

    /** 쇼핑정보 수신 동의 바꾸기: 이력은 고치지 않고 새 행 (동의 / 철회) */
    public void marketing(long memberId, boolean on, String ip) {
        db.txRun(null, ip, () -> {
            Object terms = db.one("SELECT TERMS_ID FROM TERMS WHERE TERMS_TYPE = '쇼핑정보 수신' AND TERMS_STATUS = '시행중' ORDER BY TERMS_VERSION DESC LIMIT 1").get("TERMS_ID");
            agree(memberId, terms, on ? "동의" : "철회", on ? "SMS" : null, "마이페이지", ip);
        });
    }

    /** 탈퇴: 진행 중인 주문·신청이 없을 때만. 남은 적립금·쿠폰은 사라짐 (화면에서 미리 알림) */
    /** recentSocial = 아이디 없는 소셜 회원이 10분 안에 소셜 로그인했는지 (비밀번호 대신 본인 확인) */
    public void withdraw(long memberId, String password, String reason, String ip, boolean recentSocial) {
        guardDemo(memberId, "탈퇴");
        db.txRun(null, ip, () -> {
            Map<String, Object> m = db.one("SELECT PASSWORD_HASH, MEMBER_STATUS FROM MEMBER WHERE MEMBER_ID = ? FOR UPDATE", memberId);
            if (m.get("PASSWORD_HASH") == null) {
                if (!recentSocial) throw new ShopException("본인 확인을 위해 소셜 로그인을 다시 한 뒤 10분 안에 탈퇴해 주세요");
            } else if (password == null || !Auth.matches(password, m.get("PASSWORD_HASH"))) throw new ShopException("비밀번호가 맞지 않아요");
            long busy = db.num("SELECT COUNT(*) FROM ORDERS WHERE MEMBER_ID = ? AND ORDER_STATUS IN ('주문접수', '상품준비중', '배송중', '배송완료')", memberId);
            if (busy > 0) throw new ShopException("진행 중인 주문이 " + busy + "건 있어요. 배송이 끝나고 구매확정(또는 취소)한 뒤 탈퇴할 수 있어요");
            if (db.num("SELECT COUNT(*) FROM CLAIM c JOIN ORDERS o ON o.ORDER_NO = c.ORDER_NO WHERE o.MEMBER_ID = ? AND c.CLAIM_STATUS IN ('접수', '승인', '회수중')", memberId) > 0)
                throw new ShopException("진행 중인 교환·반품 신청이 있어요. 끝난 뒤 탈퇴할 수 있어요");
            db.update("""
                    UPDATE MEMBER SET MEMBER_STATUS = '탈퇴', WITHDRAWN_AT = NOW(), WITHDRAW_REASON = ?, LOGIN_ID = NULL, PASSWORD_HASH = NULL,
                           PRIVACY_PURGE_DATE = NOW() + INTERVAL 30 DAY
                     WHERE MEMBER_ID = ? AND MEMBER_STATUS = '정상'""",
                    reason == null || reason.isBlank() ? "고객 탈퇴" : reason.trim().substring(0, Math.min(200, reason.trim().length())), memberId);
            db.update("DELETE FROM ADDRESS_BOOK WHERE MEMBER_ID = ?", memberId);
            db.update("UPDATE SOCIAL_ACCOUNT SET LINK_STATUS = '해제', UNLINKED_AT = NOW(), UPDATED_BY = CONCAT('member:', ?) WHERE MEMBER_ID = ? AND LINK_STATUS = '연결중'", memberId, memberId);
        });
    }

    // ── 배송지 ─────────────────────────────────────

    public List<Map<String, Object>> addresses(long memberId) {
        return db.list("""
                SELECT ADDRESS_ID, DEFAULT_YN, ADDRESS_ALIAS, RECEIVER_NAME, RECEIVER_PHONE, ZIPCODE, BASE_ADDRESS, DETAIL_ADDRESS
                  FROM ADDRESS_BOOK WHERE MEMBER_ID = ? ORDER BY DEFAULT_YN DESC, ADDRESS_ID""", memberId);
    }

    public void addAddress(long memberId, Address a, String ip) {
        String alias = need(a.alias(), "배송지 이름을 적어 주세요 (예: 집, 회사)");
        String name = need(a.name(), "받는 분을 적어 주세요");
        String phone = phone(a.phone());
        String zip = need(a.zipcode(), "우편번호를 적어 주세요");
        if (!ZIP.matcher(zip).matches()) throw new ShopException("우편번호는 숫자 5자리예요");
        String road = need(a.road(), "주소를 적어 주세요");
        db.txRun(null, ip, () -> {
            db.one("SELECT MEMBER_ID FROM MEMBER WHERE MEMBER_ID = ? FOR UPDATE", memberId);
            if (db.num("SELECT COUNT(*) FROM ADDRESS_BOOK WHERE MEMBER_ID = ?", memberId) >= 10) throw new ShopException("배송지는 10곳까지 저장할 수 있어요");
            boolean first = db.num("SELECT COUNT(*) FROM ADDRESS_BOOK WHERE MEMBER_ID = ?", memberId) == 0;
            boolean def = first || a.makeDefault();
            if (def) db.update("UPDATE ADDRESS_BOOK SET DEFAULT_YN = 'N' WHERE MEMBER_ID = ? AND DEFAULT_YN = 'Y'", memberId);
            db.update("""
                    INSERT INTO ADDRESS_BOOK (ADDRESS_ID, MEMBER_ID, DEFAULT_YN, ADDRESS_ALIAS, RECEIVER_NAME, ZIPCODE, BASE_ADDRESS, DETAIL_ADDRESS, RECEIVER_PHONE, CREATED_BY, UPDATED_BY)
                    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, 'WEB', 'WEB')""",
                    db.next("SEQ_WEB_ADDRESS"), memberId, def ? "Y" : "N", alias, name, zip, road,
                    a.detail() == null || a.detail().isBlank() ? null : a.detail().trim(), phone);
        });
    }

    public void defaultAddress(long memberId, long addressId, String ip) {
        db.txRun(null, ip, () -> {
            if (db.num("SELECT COUNT(*) FROM ADDRESS_BOOK WHERE ADDRESS_ID = ? AND MEMBER_ID = ?", addressId, memberId) == 0) throw new ShopException("없는 배송지예요");
            db.update("UPDATE ADDRESS_BOOK SET DEFAULT_YN = 'N' WHERE MEMBER_ID = ? AND DEFAULT_YN = 'Y'", memberId);
            db.update("UPDATE ADDRESS_BOOK SET DEFAULT_YN = 'Y', UPDATED_BY = 'WEB', UPDATED_AT = NOW() WHERE ADDRESS_ID = ? AND MEMBER_ID = ?", addressId, memberId);
        });
    }

    public void deleteAddress(long memberId, long addressId, String ip) {
        db.txRun(null, ip, () -> {
            Map<String, Object> a = db.one("SELECT DEFAULT_YN FROM ADDRESS_BOOK WHERE ADDRESS_ID = ? AND MEMBER_ID = ? FOR UPDATE", addressId, memberId);
            if (a == null) throw new ShopException("없는 배송지예요");
            db.update("DELETE FROM ADDRESS_BOOK WHERE ADDRESS_ID = ? AND MEMBER_ID = ?", addressId, memberId);
            if ("Y".equals(a.get("DEFAULT_YN")))          // 기본 배송지를 지우면 가장 오래된 배송지를 기본으로
                db.update("UPDATE ADDRESS_BOOK SET DEFAULT_YN = 'Y' WHERE MEMBER_ID = ? ORDER BY ADDRESS_ID LIMIT 1", memberId);
        });
    }

    // ── 쿠폰·적립금 ─────────────────────────────────────

    public List<Map<String, Object>> coupons(long memberId) {
        return db.list("""
                SELECT c.COUPON_NAME, c.DISCOUNT_TYPE, c.DISCOUNT_VALUE, c.MIN_ORDER_AMOUNT, c.MAX_DISCOUNT_AMOUNT, c.TARGET_TYPE, c.STACKABLE_YN,
                       IFNULL(cat.CATEGORY_NAME, p.PRODUCT_NAME) TARGET, mc.HOLD_STATUS, mc.RESERVED_ORDER_NO,
                       DATE_FORMAT(mc.ISSUED_AT, '%Y-%m-%d') ISSUED, DATE_FORMAT(mc.EXPIRES_AT, '%Y-%m-%d') EXPIRES, DATE_FORMAT(mc.USED_AT, '%Y-%m-%d') USED,
                       GREATEST(0, DATEDIFF(mc.EXPIRES_AT, NOW())) DAYS_LEFT,
                       (SELECT d.ORDER_NO FROM ORDER_DETAIL d WHERE d.MEMBER_COUPON_ID = mc.MEMBER_COUPON_ID ORDER BY d.ORDER_NO DESC LIMIT 1) ITEM_ORDER,
                       (SELECT o.ORDER_NO FROM ORDERS o WHERE o.ORDER_COUPON_ID = mc.MEMBER_COUPON_ID ORDER BY o.ORDER_NO DESC LIMIT 1) ORDER_ORDER
                  FROM MEMBER_COUPON mc JOIN COUPON c ON c.COUPON_ID = mc.COUPON_ID
                  LEFT JOIN CATEGORY cat ON cat.CATEGORY_ID = c.TARGET_CATEGORY_ID LEFT JOIN PRODUCT p ON p.PRODUCT_ID = c.TARGET_PRODUCT_ID
                 WHERE mc.MEMBER_ID = ?
                 ORDER BY FIELD(mc.HOLD_STATUS, '사용가능', '예약중', '사용완료', '만료', '회수'), mc.EXPIRES_AT, mc.MEMBER_COUPON_ID""", memberId);
    }

    public List<Map<String, Object>> points(long memberId) {
        return db.list("""
                SELECT DATE_FORMAT(OCCURRED_AT, '%Y-%m-%d %H:%i') AT, POINT_TYPE, POINT_AMOUNT, BALANCE_AFTER, REASON, ORDER_NO,
                       DATE_FORMAT(EXPIRE_DATE, '%Y-%m-%d') EXPIRE, DATE_FORMAT(PAY_SCHEDULED_DATE, '%Y-%m-%d') SCHEDULED
                  FROM POINT_HISTORY WHERE MEMBER_ID = ? ORDER BY OCCURRED_AT DESC, POINT_HISTORY_ID DESC LIMIT 200""", memberId);
    }

    /** 30일 안에 소멸할 적립금 (적립·복원 중 아직 안 쓴 금액) */
    public long expiringSoon(long memberId) {
        return db.num("""
                SELECT IFNULL(SUM(h.POINT_AMOUNT - IFNULL((SELECT SUM(u.DEDUCT_AMOUNT) FROM POINT_USE_DETAIL u WHERE u.SOURCE_POINT_HISTORY_ID = h.POINT_HISTORY_ID), 0)), 0)
                  FROM POINT_HISTORY h
                 WHERE h.MEMBER_ID = ? AND h.POINT_TYPE IN ('적립', '복원') AND h.EXPIRE_DATE > NOW() AND h.EXPIRE_DATE <= NOW() + INTERVAL 30 DAY""", memberId);
    }

    // ── 검사 ─────────────────────────────────────

    public static void checkPassword(String pw, String pw2, String loginId) {
        if (pw == null || pw.length() < 8 || pw.length() > 64) throw new ShopException("비밀번호는 8~64자로 적어 주세요");
        int kinds = (pw.matches(".*[A-Za-z].*") ? 1 : 0) + (pw.matches(".*\\d.*") ? 1 : 0) + (pw.matches(".*[^A-Za-z0-9].*") ? 1 : 0);
        if (kinds < 2) throw new ShopException("비밀번호는 영문·숫자·특수문자 중 2가지 이상을 섞어 주세요");
        if (loginId != null && pw.toLowerCase().contains(loginId.toLowerCase())) throw new ShopException("비밀번호에 아이디를 넣을 수 없어요");
        if (pw.matches(".*(.)\\1\\1\\1.*")) throw new ShopException("같은 글자를 4번 넘게 잇달아 쓸 수 없어요");
        if (!pw.equals(pw2)) throw new ShopException("비밀번호 확인이 맞지 않아요");
    }

    static String phone(String p) {
        String s = need(p, "휴대전화를 적어 주세요").replaceAll("[\\s]", "");
        if (!PHONE.matcher(s).matches()) throw new ShopException("휴대전화는 010-1234-5678처럼 적어 주세요");
        String d = s.replace("-", "");
        return d.length() == 11 ? d.substring(0, 3) + "-" + d.substring(3, 7) + "-" + d.substring(7) : d.substring(0, 3) + "-" + d.substring(3, 6) + "-" + d.substring(6);
    }

    static String email(String e, boolean required) {
        if (e == null || e.isBlank()) {
            if (required) throw new ShopException("이메일을 적어 주세요");
            return null;
        }
        String s = e.trim();
        if (s.length() > 100 || !EMAIL.matcher(s).matches()) throw new ShopException("이메일 주소를 확인해 주세요");
        return s;
    }

    public static String need(String s, String msg) {
        if (s == null || s.isBlank()) throw new ShopException(msg);
        return s.trim();
    }
}

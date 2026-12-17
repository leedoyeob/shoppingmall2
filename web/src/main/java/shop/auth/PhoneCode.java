package shop.auth;

import java.io.Serializable;
import java.security.SecureRandom;
import java.time.LocalDateTime;
import java.util.Objects;
import java.util.UUID;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;

import jakarta.servlet.http.HttpSession;
import shop.ShopException;

/**
 * 휴대폰 인증번호 (관리자 화면 백엔드의 PhoneVerification과 같은 규칙: 6자리, 3분, 5번 틀리면 끝, 인증 뒤 30분 유효).
 * 상태는 세션에 목적마다 따로. 문자 업체가 없어서 서버 기록에 남기고, shop.phone-expose-code=true면 화면에도 보여 줌 (데모).
 */
@Component
public class PhoneCode {
    public static final String FIND_ID = "findId", RESET_PASSWORD = "resetPassword", GUEST_ORDER = "guestOrder", GUEST_LOOKUP = "guestLookup",
            DORMANT = "dormantRelease", SOCIAL_SIGNUP = "socialSignup";
    static final int CODE_MINUTES = 3, MAX_TRIES = 5, VERIFIED_MINUTES = 30;
    private static final Logger log = LoggerFactory.getLogger(PhoneCode.class);
    private static final SecureRandom RANDOM = new SecureRandom();
    private final boolean expose;

    public PhoneCode(@Value("${shop.phone-expose-code:false}") boolean expose) {
        this.expose = expose;
    }

    static final class State implements Serializable {
        String phone, code, ref, txId;
        LocalDateTime sentAt, expiresAt, verifiedAt;
        int tries;
    }

    /** 인증 한 번의 기록 (이력 표에 넣을 값). tries = 틀린 횟수 + 맞힌 1번 */
    public record Attempt(String phone, String ref, LocalDateTime sentAt, LocalDateTime expiresAt, int tries, LocalDateTime verifiedAt, String txId) {}

    private static String key(String purpose) {
        return "phoneCode:" + purpose;
    }

    /** 010-1234-5678 모양으로. 아니면 오류 */
    public static String normalize(String raw) {
        String d = raw == null ? "" : raw.replaceAll("[^0-9]", "");
        if (!d.matches("01[016789]\\d{7,8}")) throw new ShopException("휴대폰 번호를 확인해 주세요 (010-1234-5678)");
        int mid = d.length() == 11 ? 7 : 6;
        return d.substring(0, 3) + "-" + d.substring(3, mid) + "-" + d.substring(mid);
    }

    /** 보내기. 돌려주는 값 = 화면에 보여 줄 인증번호 (expose=false면 null). ref = 무엇을 위한 인증인지 (이름·아이디·주문번호) */
    public String send(HttpSession s, String purpose, String rawPhone, String ref) {
        State st = new State();
        st.phone = normalize(rawPhone);
        st.ref = ref;
        st.code = String.format("%06d", RANDOM.nextInt(1_000_000));
        st.sentAt = LocalDateTime.now();
        st.expiresAt = st.sentAt.plusMinutes(CODE_MINUTES);
        st.txId = "SMS-" + UUID.randomUUID();
        s.setAttribute(key(purpose), st);
        log.info("[문자] {} 인증번호 {} ({})", st.phone.replaceAll("\\d{4}$", "****"), expose ? st.code : "******", purpose);
        return expose ? st.code : null;
    }

    /** 맞으면 기록을 돌려줌. 틀리면 오류 (5번 틀리거나 3분 지나면 다시 받아야 함) */
    public Attempt verify(HttpSession s, String purpose, String rawPhone, String ref, String code) {
        String phone = normalize(rawPhone);
        State st = (State) s.getAttribute(key(purpose));
        if (st == null || !st.phone.equals(phone) || !Objects.equals(st.ref, ref)) throw new ShopException("인증번호를 먼저 받아 주세요");
        if (st.verifiedAt != null) return attempt(st);
        if (LocalDateTime.now().isAfter(st.expiresAt) || st.tries >= MAX_TRIES) throw new ShopException("인증번호가 만료됐어요. 다시 받아 주세요");
        st.tries++;
        if (!st.code.equals(code == null ? "" : code.trim())) {
            s.setAttribute(key(purpose), st);
            if (st.tries >= MAX_TRIES) throw new ShopException("인증번호를 " + MAX_TRIES + "번 틀렸어요. 다시 받아 주세요");
            throw new ShopException("인증번호가 맞지 않아요 (" + st.tries + "/" + MAX_TRIES + ")");
        }
        st.verifiedAt = LocalDateTime.now();
        st.code = null;
        s.setAttribute(key(purpose), st);
        return attempt(st);
    }

    /** 인증을 마친 지 30분 안이면 그 기록, 아니면 null */
    public Attempt verified(HttpSession s, String purpose, String rawPhone) {
        State st = (State) s.getAttribute(key(purpose));
        if (st == null || st.verifiedAt == null || LocalDateTime.now().isAfter(st.verifiedAt.plusMinutes(VERIFIED_MINUTES))) return null;
        if (rawPhone != null && !st.phone.equals(normalize(rawPhone))) return null;
        return attempt(st);
    }

    /** 보냈고 아직 인증 전이면 그 번호·ref (화면에서 "인증번호 넣기" 단계를 보여 주려고) */
    public Attempt pending(HttpSession s, String purpose) {
        State st = (State) s.getAttribute(key(purpose));
        return st == null ? null : attempt(st);
    }

    public void clear(HttpSession s, String purpose) {
        s.removeAttribute(key(purpose));
    }

    private static Attempt attempt(State st) {
        return new Attempt(st.phone, st.ref, st.sentAt, st.expiresAt, st.tries, st.verifiedAt, st.txId);
    }
}

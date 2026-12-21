package com.shop.auth;

import com.shop.common.AppException;
import com.shop.common.Phones;
import com.shop.config.ShopProperties;
import jakarta.servlet.http.HttpSession;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;

import java.io.Serializable;
import java.security.SecureRandom;
import java.time.Duration;
import java.time.LocalDateTime;
import java.util.ArrayDeque;
import java.util.UUID;
import java.util.concurrent.ConcurrentHashMap;

/**
 * 휴대폰 인증번호 (문자). 인증 상태는 서버 세션에 둠 — 목적마다 따로 (가입 / 비회원 주문 / 비회원 주문 조회).
 * 가입: 인증이력(AUTH_HISTORY)은 회원ID가 필수라서 가입 트랜잭션에서 회원과 같이 넣음.
 * 비회원 주문: 비회원휴대전화인증이력은 비회원ID가 필수라서 주문 트랜잭션에서 비회원과 같이 넣음 (주문하지 않으면 개인정보를 남기지 않음).
 * 비회원 주문 조회: 비회원이 이미 있으므로 성공·실패가 정해질 때 바로 넣음 (GuestOrderService).
 * 아이디 찾기 (ref = 이름) · 비밀번호 찾기 (ref = 아이디) · 휴대폰 바꾸기 (ref = 회원ID): AccountService·ProfileService.
 */
@Service
@RequiredArgsConstructor
public class PhoneVerification {

    public static final String SIGNUP = "signup";
    public static final String GUEST_ORDER = "guestOrder";
    public static final String GUEST_LOOKUP = "guestLookup";
    public static final String FIND_ID = "findId";
    public static final String RESET_PASSWORD = "resetPassword";
    public static final String CHANGE_PHONE = "changePhone";
    public static final String DORMANT_RELEASE = "dormantRelease";

    private static final SecureRandom RANDOM = new SecureRandom();

    private final SmsSender sms;
    private final ShopProperties props;
    /** 번호별 최근 1시간 보낸 시각 (서버 메모리. 서버가 여러 대가 되면 Redis 같은 공용 저장소로 옮김) */
    private final ConcurrentHashMap<String, ArrayDeque<LocalDateTime>> sent = new ConcurrentHashMap<>();

    /** 세션에 두는 상태 */
    static final class State implements Serializable {
        String phone;
        String code;
        LocalDateTime sentAt;
        LocalDateTime codeExpiresAt;
        int tries;
        LocalDateTime verifiedAt;   // 인증 성공한 때 (null이면 아직)
        String txId;                // 인증 한 번의 거래 번호 (문자 업체가 없어 앱이 만듦)
        String ref;                 // 무엇을 위한 인증인지 (주문 조회면 주문번호)
    }

    /** 인증 한 번의 기록 (이력 표에 넣을 값). tries = 틀린 횟수 + 맞힌 1번 */
    public record Attempt(String phone, String ref, LocalDateTime sentAt, LocalDateTime expiresAt, int tries,
                          LocalDateTime verifiedAt, String txId) {
    }

    private static String key(String purpose) {
        return SIGNUP.equals(purpose) ? "phoneVerification" : "phoneVerification:" + purpose;
    }

    /** 인증번호 보내기. 돌려주는 값은 개발용 (exposeCode=false면 null) */
    public String send(HttpSession session, String rawPhone) {
        return send(session, SIGNUP, rawPhone, null);
    }

    public String send(HttpSession session, String purpose, String rawPhone, String ref) {
        String phone = Phones.normalize(rawPhone);
        allowSend(phone, LocalDateTime.now());
        State s = new State();
        s.phone = phone;
        s.ref = ref;
        s.code = String.format("%06d", RANDOM.nextInt(1_000_000));
        s.sentAt = LocalDateTime.now();
        s.codeExpiresAt = s.sentAt.plusMinutes(props.phone().codeMinutes());
        s.txId = "SMS-" + UUID.randomUUID();
        session.setAttribute(key(purpose), s);
        sms.send(phone, "[SHOP] 인증번호 " + s.code + " (" + props.phone().codeMinutes() + "분 안에 입력)");
        return props.phone().exposeCode() ? s.code : null;
    }

    /**
     * 같은 번호로 너무 자주·많이 보내면 막음: 남의 번호로 문자 폭탄 · 문자 비용 ·
     * 새 번호를 받아 틀린 횟수를 계속 처음으로 돌리는 것(번호 맞히기)을 막음
     */
    void allowSend(String phone, LocalDateTime now) {
        ShopProperties.Phone p = props.phone();
        ArrayDeque<LocalDateTime> q = sent.computeIfAbsent(phone, k -> new ArrayDeque<>());
        synchronized (q) {
            while (!q.isEmpty() && q.peekFirst().isBefore(now.minusHours(1))) q.pollFirst();
            if (!q.isEmpty() && p.resendSeconds() > 0 && q.peekLast().isAfter(now.minusSeconds(p.resendSeconds()))) {
                long wait = Math.max(1, (Duration.between(now, q.peekLast().plusSeconds(p.resendSeconds())).toMillis() + 999) / 1000);   // 남은 초 (올림)
                throw new AppException(HttpStatus.TOO_MANY_REQUESTS, "PHONE_SEND_TOO_SOON", "인증번호는 " + wait + "초 뒤에 다시 받을 수 있습니다.");
            }
            if (p.maxPerHour() > 0 && q.size() >= p.maxPerHour())
                throw new AppException(HttpStatus.TOO_MANY_REQUESTS, "PHONE_SEND_LIMIT", "인증번호를 너무 많이 받았습니다. 1시간 뒤에 다시 시도해 주세요.");
            q.addLast(now);
        }
        // 오래된 번호 정리 (메모리가 끝없이 늘지 않게)
        if (sent.size() > 100_000) sent.values().removeIf(d -> { synchronized (d) { return d.isEmpty() || d.peekLast().isBefore(now.minusHours(1)); } });
    }

    public void verify(HttpSession session, String rawPhone, String code) {
        verify(session, SIGNUP, rawPhone, null, code);
    }

    /** 맞으면 성공 기록을 돌려줌. 만료·횟수 초과면 PHONE_CODE_EXPIRED (그 전에 failed()로 실패 기록을 꺼낼 수 있음) */
    public Attempt verify(HttpSession session, String purpose, String rawPhone, String ref, String code) {
        String phone = Phones.normalize(rawPhone);
        State s = (State) session.getAttribute(key(purpose));
        if (s == null || !s.phone.equals(phone) || !java.util.Objects.equals(s.ref, ref)) {
            throw new AppException(HttpStatus.BAD_REQUEST, "PHONE_NOT_SENT", "인증번호를 먼저 받아 주세요.");
        }
        if (s.verifiedAt != null) return attempt(s);
        if (LocalDateTime.now().isAfter(s.codeExpiresAt) || s.tries >= props.phone().maxTries()) {
            throw new AppException(HttpStatus.BAD_REQUEST, "PHONE_CODE_EXPIRED", "인증번호가 만료되었습니다. 다시 받아 주세요.");
        }
        if (!s.code.equals(code)) {
            s.tries++;
            session.setAttribute(key(purpose), s);
            if (s.tries >= props.phone().maxTries()) {
                throw new AppException(HttpStatus.BAD_REQUEST, "PHONE_CODE_EXPIRED",
                        "인증번호를 " + props.phone().maxTries() + "번 틀렸습니다. 다시 받아 주세요.");
            }
            throw new AppException(HttpStatus.BAD_REQUEST, "PHONE_CODE_WRONG", "인증번호가 맞지 않습니다.");
        }
        s.tries++;
        s.verifiedAt = LocalDateTime.now();
        s.code = null;
        session.setAttribute(key(purpose), s);
        return attempt(s);
    }

    /** 끝난 실패(만료·횟수 초과)를 꺼내고 세션에서 지움. 실패가 아니면 null */
    public Attempt takeFailed(HttpSession session, String purpose) {
        State s = (State) session.getAttribute(key(purpose));
        if (s == null || s.verifiedAt != null) return null;
        if (!LocalDateTime.now().isAfter(s.codeExpiresAt) && s.tries < props.phone().maxTries()) return null;
        session.removeAttribute(key(purpose));
        return attempt(s);
    }

    /** 가입할 때: 이 번호로 인증했는지 확인하고 인증한 때를 돌려줌 */
    public LocalDateTime requireVerified(HttpSession session, String phone) {
        return requireVerified(session, SIGNUP, phone).verifiedAt();
    }

    /** 인증을 마친 지 verifiedMinutes 안인지 확인하고 그 기록을 돌려줌 */
    public Attempt requireVerified(HttpSession session, String purpose, String phone) {
        State s = (State) session.getAttribute(key(purpose));
        if (s == null || s.verifiedAt == null || !s.phone.equals(phone)
                || LocalDateTime.now().isAfter(s.verifiedAt.plusMinutes(props.phone().verifiedMinutes()))) {
            throw new AppException(HttpStatus.BAD_REQUEST, "PHONE_NOT_VERIFIED", "휴대폰 인증을 해 주세요.");
        }
        return attempt(s);
    }

    public void clear(HttpSession session) {
        clear(session, SIGNUP);
    }

    public void clear(HttpSession session, String purpose) {
        session.removeAttribute(key(purpose));
    }

    private static Attempt attempt(State s) {
        return new Attempt(s.phone, s.ref, s.sentAt, s.codeExpiresAt, s.tries, s.verifiedAt, s.txId);
    }
}

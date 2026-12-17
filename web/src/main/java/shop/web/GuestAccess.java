package shop.web;

import java.io.Serializable;
import java.time.LocalDateTime;
import java.util.HashMap;
import java.util.Map;

import jakarta.servlet.http.HttpSession;

/**
 * 비회원 주문 조회 권한 (세션). 주문번호 + 주문할 때 인증한 휴대폰 인증에 성공하거나, 그 브라우저에서 방금 주문했으면
 * 그 주문 하나를 30분 동안 보고 처리할 수 있음 (관리자 화면 백엔드의 GuestAccess와 같은 규칙).
 */
final class GuestAccess {
    static final int MINUTES = 30;
    private static final String KEY = "guestOrders";

    private GuestAccess() {}

    record Grant(long guestId, LocalDateTime until) implements Serializable {}

    static void grant(HttpSession s, String orderNo, long guestId) {
        Map<String, Grant> m = grants(s);
        m.put(orderNo, new Grant(guestId, LocalDateTime.now().plusMinutes(MINUTES)));
        s.setAttribute(KEY, m);
    }

    /** 이 주문을 볼 수 있으면 비회원ID, 아니면 null (다시 인증) */
    static Long guestId(HttpSession s, String orderNo) {
        Grant g = grants(s).get(orderNo);
        return g == null || LocalDateTime.now().isAfter(g.until()) ? null : g.guestId();
    }

    static void end(HttpSession s) {
        s.removeAttribute(KEY);
    }

    @SuppressWarnings("unchecked")
    private static Map<String, Grant> grants(HttpSession s) {
        return s.getAttribute(KEY) instanceof Map<?, ?> m ? new HashMap<>((Map<String, Grant>) m) : new HashMap<>();
    }
}

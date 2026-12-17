package com.shop.order;

import com.shop.common.AppException;
import com.shop.config.ShopProperties;
import jakarta.servlet.http.HttpSession;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Component;

import java.io.Serializable;
import java.time.LocalDateTime;
import java.util.HashMap;
import java.util.Map;

/**
 * 비회원 주문 조회 권한 (서버 세션). 주문번호 + 등록 휴대폰 인증에 성공하면, 또는 그 브라우저에서 방금 주문했으면
 * 그 주문 하나를 shop.guest.access-minutes 동안 보고 처리할 수 있음. 브라우저마다 따로 (세션), 시간이 지나면 다시 인증.
 */
@Component
@RequiredArgsConstructor
public class GuestAccess {

    private static final String KEY = "guestOrders";

    private final ShopProperties props;

    record Grant(long guestId, LocalDateTime until) implements Serializable {
    }

    public void grant(HttpSession session, String orderNo, long guestId) {
        Map<String, Grant> m = grants(session);
        m.put(orderNo, new Grant(guestId, LocalDateTime.now().plusMinutes(props.guest().accessMinutes())));
        session.setAttribute(KEY, m);
    }

    /** 이 주문을 볼 수 있으면 그 비회원으로, 아니면 401 (다시 인증) */
    public Owner require(HttpSession session, String orderNo) {
        Grant g = grants(session).get(orderNo);
        if (g == null || LocalDateTime.now().isAfter(g.until())) {
            throw new AppException(HttpStatus.UNAUTHORIZED, "GUEST_AUTH_REQUIRED", "주문 조회 인증이 끝났습니다. 주문번호와 휴대폰 번호로 다시 조회해 주세요.");
        }
        return Owner.guest(g.guestId());
    }

    public void end(HttpSession session) {
        session.removeAttribute(KEY);
    }

    @SuppressWarnings("unchecked")
    private static Map<String, Grant> grants(HttpSession session) {
        Object o = session.getAttribute(KEY);
        return o instanceof Map<?, ?> m ? new HashMap<>((Map<String, Grant>) m) : new HashMap<>();
    }
}

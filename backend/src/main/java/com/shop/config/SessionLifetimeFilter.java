package com.shop.config;

import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import jakarta.servlet.http.HttpSession;
import java.io.IOException;
import java.time.Duration;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.core.Ordered;
import org.springframework.core.annotation.Order;
import org.springframework.stereotype.Component;
import org.springframework.web.filter.OncePerRequestFilter;

/**
 * 세션 최대 수명 (보안 기준서 3.3 절대 만료). 계속 쓰고 있어도 만든 지 정해진 시간이 지나면 세션을 끊음 → 다시 로그인.
 *  - 쉬는 시간 만료(유휴)는 server.servlet.session.timeout (application.yml, 30분)
 *  - 기준 시각: 로그인한 시각(markLogin). changeSessionId는 세션을 그대로 두고 번호만 바꾸므로 만든 시각은 로그인 전일 수 있음
 *    로그인 안 한 세션(비회원 주문 조회 등)은 만든 시각
 *  - 끊은 뒤 이 요청은 로그인 안 한 상태로 계속 → 회원·관리자 API면 401
 */
@Component
@Order(Ordered.HIGHEST_PRECEDENCE + 30)
public class SessionLifetimeFilter extends OncePerRequestFilter {

    private final long maxMillis;

    public SessionLifetimeFilter(@Value("${shop.session.max-lifetime:12h}") Duration maxLifetime) {
        this.maxMillis = maxLifetime.toMillis();
    }

    private static final String LOGIN_AT = "shop.loginAt";

    /** 로그인 성공 때 부름 (SessionLogin · AdminAuthController) */
    public static void markLogin(HttpSession s) {
        s.setAttribute(LOGIN_AT, System.currentTimeMillis());
    }

    private static long startOf(HttpSession s) {
        try {
            return s.getAttribute(LOGIN_AT) instanceof Long t ? t : s.getCreationTime();
        } catch (IllegalStateException e) {
            return Long.MAX_VALUE;   // 이미 끝난 세션: 건드리지 않음
        }
    }

    @Override
    protected void doFilterInternal(HttpServletRequest req, HttpServletResponse res, FilterChain chain) throws ServletException, IOException {
        HttpSession s = req.getSession(false);
        if (s != null && System.currentTimeMillis() - startOf(s) > maxMillis) {
            try {
                s.invalidate();
            } catch (IllegalStateException ignored) {
                // 이미 끝난 세션
            }
        }
        chain.doFilter(req, res);
    }
}

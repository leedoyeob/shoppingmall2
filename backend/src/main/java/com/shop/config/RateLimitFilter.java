package com.shop.config;

import com.shop.common.ApiError;
import com.shop.common.WindowCounter;
import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import java.io.IOException;
import java.time.Duration;
import java.util.List;
import java.util.function.Predicate;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.core.Ordered;
import org.springframework.core.annotation.Order;
import org.springframework.http.MediaType;
import org.springframework.stereotype.Component;
import org.springframework.web.filter.OncePerRequestFilter;
import tools.jackson.databind.ObjectMapper;

/**
 * API 요청 횟수 제한 (보안 기준서 5.5). 손님 IP별로 묶음마다 "구간 안 N번"을 넘으면 429.
 *  - IP는 request.getRemoteAddr(): demo 프로필은 Caddy 뒤라 server.forward-headers-strategy=native로 Caddy가 넘긴 진짜 IP만 씀
 *    (손님이 X-Forwarded-For를 직접 넣어도 Caddy가 덮어씀)
 *  - 계정별 제한은 따로: 비밀번호 N번 틀리면 잠금(LoginService·AdminAuthService), 문자 30초·1시간 5번(PhoneVerification)
 *  - 메모리에 셈 → 서버를 여러 대로 늘리면 Redis로 (docs/security.md)
 *  - shop.rate-limit.scale: 한도에 곱하는 값. 로컬은 API 시험이 한 IP에서 몰아서 부르므로 크게 (application-local.yml)
 */
@Component
@Order(Ordered.HIGHEST_PRECEDENCE + 20)
public class RateLimitFilter extends OncePerRequestFilter {

    private static final Logger log = LoggerFactory.getLogger(RateLimitFilter.class);

    /** 묶음: 이름 · 해당 요청인지 · 구간 안 한도 · 구간 */
    record Rule(String name, Predicate<HttpServletRequest> match, int limit, Duration window) {}

    static final List<Rule> RULES = List.of(
            new Rule("로그인", post("/api/auth/login", "/api/admin/auth/login", "/api/admin/auth/otp", "/api/admin/auth/recovery", "/api/auth/dormant/"), 20, Duration.ofMinutes(1)),
            new Rule("본인확인", post("/api/auth/phone/", "/api/account/", "/api/mypage/phone/send", "/api/guest/phone/", "/api/guest/lookup/"), 30, Duration.ofMinutes(1)),
            new Rule("가입", r -> "POST".equals(r.getMethod()) && ("/api/members".equals(r.getRequestURI()) || "/api/auth/social/signup".equals(r.getRequestURI())), 20, Duration.ofHours(1)),
            new Rule("주문", r -> "POST".equals(r.getMethod()) && isOrder(r.getRequestURI()), 30, Duration.ofMinutes(1)),
            new Rule("검색", r -> "GET".equals(r.getMethod()) && "/api/products".equals(r.getRequestURI()), 240, Duration.ofMinutes(1)),
            new Rule("쓰기", r -> !"GET".equals(r.getMethod()) && !"HEAD".equals(r.getMethod()) && !"OPTIONS".equals(r.getMethod())
                    && r.getRequestURI().startsWith("/api/") && !r.getRequestURI().equals("/api/pg/webhook"), 300, Duration.ofMinutes(1)));

    private final List<WindowCounter> counters = RULES.stream().map(r -> new WindowCounter(r.window())).toList();
    private final boolean enabled;
    private final int scale;
    private final ObjectMapper json;

    public RateLimitFilter(@Value("${shop.rate-limit.enabled:true}") boolean enabled,
                           @Value("${shop.rate-limit.scale:1}") int scale, ObjectMapper json) {
        this.enabled = enabled;
        this.scale = Math.max(1, scale);
        this.json = json;
    }

    @Override
    protected boolean shouldNotFilter(HttpServletRequest req) {
        return !enabled || !req.getRequestURI().startsWith("/api/");
    }

    @Override
    protected void doFilterInternal(HttpServletRequest req, HttpServletResponse res, FilterChain chain) throws ServletException, IOException {
        long now = System.currentTimeMillis();
        String ip = req.getRemoteAddr();
        for (int i = 0; i < RULES.size(); i++) {
            Rule rule = RULES.get(i);
            if (!rule.match().test(req)) continue;
            WindowCounter c = counters.get(i);
            String key = ip;
            if (c.hit(key, now) > rule.limit() * scale) {
                long wait = c.secondsLeft(key, now);
                log.warn("요청 제한: 묶음={} ip={} uri={}", rule.name(), ip, req.getRequestURI());   // 모니터링 (기준서 16.1 비정상 트래픽)
                res.setStatus(429);
                res.setHeader("Retry-After", Long.toString(wait));
                res.setContentType(MediaType.APPLICATION_JSON_VALUE);
                res.setCharacterEncoding("UTF-8");
                json.writeValue(res.getWriter(), new ApiError("TOO_MANY_REQUESTS", null, "요청이 너무 많습니다. " + wait + "초 뒤에 다시 시도해 주세요."));
                return;
            }
        }
        chain.doFilter(req, res);
    }

    private static Predicate<HttpServletRequest> post(String... prefixes) {
        return r -> {
            if (!"POST".equals(r.getMethod())) return false;
            String uri = r.getRequestURI();
            for (String p : prefixes) if (p.endsWith("/") ? uri.startsWith(p) : uri.equals(p)) return true;
            return false;
        };
    }

    /** 주문 만들기·결제: /api/orders · /api/guest/orders · …/pay */
    private static boolean isOrder(String uri) {
        return uri.equals("/api/orders") || uri.equals("/api/guest/orders")
                || ((uri.startsWith("/api/orders/") || uri.startsWith("/api/guest/orders/")) && uri.endsWith("/pay"));
    }
}

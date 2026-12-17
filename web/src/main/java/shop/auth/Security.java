package shop.auth;

import java.io.IOException;
import java.security.MessageDigest;
import java.security.SecureRandom;
import java.nio.charset.StandardCharsets;
import java.util.Base64;
import java.util.Map;
import java.util.Set;

import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.core.Ordered;
import org.springframework.boot.web.servlet.FilterRegistrationBean;
import org.springframework.web.filter.OncePerRequestFilter;
import org.springframework.web.servlet.support.RequestDataValueProcessor;

import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import jakarta.servlet.http.HttpSession;

/**
 * 웹 보안 한 곳에서:
 *   1) CSRF: 세션마다 토큰 하나. POST는 폼의 _csrf 또는 머리글 X-CSRF-TOKEN이 같아야 통과 (다른 사이트가 몰래 보낸 요청 막기)
 *      th:action 폼에는 Thymeleaf가 _csrf 숨은 칸을 자동으로 넣음 (RequestDataValueProcessor)
 *   2) 보안 머리글: 다른 사이트 iframe 금지, 파일 형식 추측 금지, 외부 스크립트 금지(CSP), 주소 유출 줄이기
 *   3) 로그인 뒤 돌아갈 주소(next)는 이 사이트 안 주소만
 */
@Configuration
public class Security {
    public static final String CSRF = "csrfToken", PARAM = "_csrf", HEADER = "X-CSRF-TOKEN";
    private static final SecureRandom RANDOM = new SecureRandom();
    private static final Set<String> SAFE = Set.of("GET", "HEAD", "OPTIONS", "TRACE");

    public static String token(HttpSession s) {
        String t = (String) s.getAttribute(CSRF);
        if (t == null) {
            byte[] b = new byte[32];
            RANDOM.nextBytes(b);
            t = Base64.getUrlEncoder().withoutPadding().encodeToString(b);
            s.setAttribute(CSRF, t);
        }
        return t;
    }

    /** 로그인하면 세션 번호를 새로 (세션 고정 공격 막기) + CSRF 토큰도 새로 */
    public static void renew(HttpServletRequest req) {
        req.getSession(true);
        req.changeSessionId();
        req.getSession().removeAttribute(CSRF);
    }

    /** 돌아갈 주소: '/'로 시작하는 이 사이트 주소만. '//x', '/\x', 제어문자, 'http:' 같은 건 첫 화면으로 */
    public static String safeNext(String next) {
        if (next == null || next.isEmpty() || next.length() > 300) return "/";
        if (!next.startsWith("/") || next.startsWith("//") || next.startsWith("/\\")) return "/";
        for (char c : next.toCharArray()) if (c < 0x20 || c == 0x7f || c == '\\') return "/";
        return next;
    }

    @Bean
    public FilterRegistrationBean<OncePerRequestFilter> securityFilter() {
        FilterRegistrationBean<OncePerRequestFilter> r = new FilterRegistrationBean<>(new OncePerRequestFilter() {
            @Override
            protected void doFilterInternal(HttpServletRequest req, HttpServletResponse res, FilterChain chain) throws ServletException, IOException {
                res.setHeader("X-Frame-Options", "DENY");
                res.setHeader("X-Content-Type-Options", "nosniff");
                res.setHeader("Referrer-Policy", "strict-origin-when-cross-origin");
                res.setHeader("Permissions-Policy", "camera=(), microphone=(), geolocation=()");
                res.setHeader("Content-Security-Policy", "default-src 'self'; img-src 'self' data:; style-src 'self' 'unsafe-inline' https://cdn.jsdelivr.net; "
                        + "font-src 'self' https://cdn.jsdelivr.net; script-src 'self' 'unsafe-inline'; form-action 'self'; frame-ancestors 'none'; base-uri 'self'");
                if (req.isSecure()) res.setHeader("Strict-Transport-Security", "max-age=31536000");
                if (!SAFE.contains(req.getMethod())) {
                    HttpSession s = req.getSession(false);
                    String sent = req.getHeader(HEADER);
                    if (sent == null) sent = req.getParameter(PARAM);
                    String want = s == null ? null : (String) s.getAttribute(CSRF);
                    if (want == null || sent == null || !MessageDigest.isEqual(want.getBytes(StandardCharsets.UTF_8), sent.getBytes(StandardCharsets.UTF_8))) {
                        res.sendError(403, "CSRF");
                        return;
                    }
                }
                chain.doFilter(req, res);
            }
        });
        r.setOrder(Ordered.HIGHEST_PRECEDENCE + 10);
        return r;
    }

    /** Thymeleaf th:action 폼에 _csrf 숨은 칸 넣기 (이름이 requestDataValueProcessor여야 Spring이 씀) */
    @Bean
    public RequestDataValueProcessor requestDataValueProcessor() {
        return new RequestDataValueProcessor() {
            @Override
            public String processAction(HttpServletRequest req, String action, String method) {
                req.setAttribute("shop.csrf.get", "get".equalsIgnoreCase(method));   // 검색 같은 GET 폼에는 토큰을 안 붙임 (주소에 남지 않게)
                return action;
            }
            @Override
            public String processFormFieldValue(HttpServletRequest req, String name, String value, String type) { return value; }
            @Override
            public Map<String, String> getExtraHiddenFields(HttpServletRequest req) {
                if (Boolean.TRUE.equals(req.getAttribute("shop.csrf.get"))) return Map.of();
                return Map.of(PARAM, token(req.getSession()));
            }
            @Override
            public String processUrl(HttpServletRequest req, String url) { return url; }
        };
    }
}

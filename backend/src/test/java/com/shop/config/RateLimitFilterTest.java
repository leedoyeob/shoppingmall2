package com.shop.config;

import com.shop.common.WindowCounter;
import org.junit.jupiter.api.Test;
import org.springframework.mock.web.MockFilterChain;
import org.springframework.mock.web.MockHttpServletRequest;
import org.springframework.mock.web.MockHttpServletResponse;
import tools.jackson.databind.json.JsonMapper;

import java.time.Duration;

import static org.assertj.core.api.Assertions.assertThat;

/** 요청 횟수 제한: 묶음별 한도 · IP별 따로 · 한도 넘으면 429 + Retry-After · 구간이 지나면 다시 */
class RateLimitFilterTest {

    private final RateLimitFilter filter = new RateLimitFilter(true, 1, JsonMapper.builder().build());

    private int status(String method, String uri, String ip) throws Exception {
        MockHttpServletRequest req = new MockHttpServletRequest(method, uri);
        req.setRemoteAddr(ip);
        MockHttpServletResponse res = new MockHttpServletResponse();
        filter.doFilter(req, res, new MockFilterChain());
        return res.getStatus();
    }

    @Test
    void loginLimitPerIp() throws Exception {
        for (int i = 0; i < 20; i++) assertThat(status("POST", "/api/auth/login", "10.0.0.1")).isEqualTo(200);
        MockHttpServletRequest req = new MockHttpServletRequest("POST", "/api/admin/auth/login");   // 관리자 로그인도 같은 묶음
        req.setRemoteAddr("10.0.0.1");
        MockHttpServletResponse res = new MockHttpServletResponse();
        filter.doFilter(req, res, new MockFilterChain());
        assertThat(res.getStatus()).isEqualTo(429);
        assertThat(res.getHeader("Retry-After")).isNotNull();
        assertThat(res.getContentAsString()).contains("TOO_MANY_REQUESTS");
        assertThat(status("POST", "/api/auth/login", "10.0.0.2")).isEqualTo(200);   // 다른 IP는 따로
    }

    @Test
    void groupsAreSeparate() throws Exception {
        for (int i = 0; i < 30; i++) assertThat(status("POST", "/api/guest/lookup/send", "10.0.0.3")).isEqualTo(200);
        assertThat(status("POST", "/api/account/password/send", "10.0.0.3")).isEqualTo(429);   // 본인확인 묶음 다 씀
        assertThat(status("GET", "/api/products", "10.0.0.3")).isEqualTo(200);               // 검색은 따로
        assertThat(status("GET", "/api/products/101", "10.0.0.3")).isEqualTo(200);           // 상품 하나 보기는 제한 없음
    }

    @Test
    void webhookAndNonApiSkipped() throws Exception {
        for (int i = 0; i < 400; i++) assertThat(status("POST", "/api/pg/webhook", "10.0.0.4")).isEqualTo(200);
        assertThat(status("GET", "/index.html", "10.0.0.4")).isEqualTo(200);
    }

    @Test
    void scaleRaisesLimit() throws Exception {
        RateLimitFilter local = new RateLimitFilter(true, 20, JsonMapper.builder().build());
        for (int i = 0; i < 400; i++) {
            MockHttpServletRequest req = new MockHttpServletRequest("POST", "/api/auth/login");
            req.setRemoteAddr("10.0.0.5");
            MockHttpServletResponse res = new MockHttpServletResponse();
            local.doFilter(req, res, new MockFilterChain());
            assertThat(res.getStatus()).isEqualTo(200);
        }
    }

    @Test
    void windowResets() {
        WindowCounter c = new WindowCounter(Duration.ofSeconds(60));
        assertThat(c.hit("k", 0)).isEqualTo(1);
        assertThat(c.hit("k", 59_000)).isEqualTo(2);
        assertThat(c.secondsLeft("k", 59_000)).isEqualTo(1);
        assertThat(c.peek("k", 60_000)).isZero();
        assertThat(c.hit("k", 60_000)).isEqualTo(1);
    }
}

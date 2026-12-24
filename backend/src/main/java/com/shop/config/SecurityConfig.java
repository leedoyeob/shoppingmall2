package com.shop.config;

import tools.jackson.databind.ObjectMapper;
import com.shop.common.ApiError;
import com.shop.auth.MemberSessionGuard;
import com.shop.member.MemberMapper;
import org.springframework.security.web.context.SecurityContextHolderFilter;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.http.HttpMethod;
import org.springframework.http.MediaType;
import org.springframework.security.config.annotation.web.builders.HttpSecurity;
import org.springframework.security.config.annotation.web.configurers.AbstractHttpConfigurer;
import org.springframework.security.crypto.bcrypt.BCryptPasswordEncoder;
import org.springframework.security.crypto.factory.PasswordEncoderFactories;
import org.springframework.security.crypto.password.DelegatingPasswordEncoder;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.security.web.SecurityFilterChain;
import org.springframework.security.web.context.HttpSessionSecurityContextRepository;
import org.springframework.security.web.context.SecurityContextRepository;

/**
 * 보안.
 *  - 로그인: 세션 쿠키(JSESSIONID, HttpOnly). /api/auth/login이 직접 확인하고 세션에 저장 (com.shop.auth.AuthController)
 *  - CSRF: 쿠키 XSRF-TOKEN → React가 X-XSRF-TOKEN 헤더로 돌려줌 (POST·PUT·DELETE 보호)
 *  - React는 Vite 프록시로 같은 주소에서 부르므로 CORS 없음
 *  - 로그인 안 한 요청이 회원 전용 API를 부르면 401 JSON
 */
@Configuration
public class SecurityConfig {

    @Bean
    SecurityFilterChain api(HttpSecurity http, SecurityContextRepository contextRepository, ObjectMapper json, MemberMapper members, com.shop.admin.AdminMapper admins) throws Exception {
        http
            .addFilterAfter(new MemberSessionGuard(members), SecurityContextHolderFilter.class)   // 비밀번호 바뀜·정지·탈퇴면 세션을 끊음
            .addFilterAfter(new com.shop.admin.AdminSessionGuard(admins, contextRepository), MemberSessionGuard.class)   // 관리자: 퇴사·잠금·비밀번호/인증 앱 초기화면 끊음, 권한은 바로 반영
            .csrf(c -> c.spa().csrfTokenRepository(csrfCookie()).ignoringRequestMatchers("/api/pg/webhook"))   // PG 알림: 서명으로 확인
            .securityContext(s -> s.securityContextRepository(contextRepository))
            .authorizeHttpRequests(a -> a
                .requestMatchers(HttpMethod.GET, "/api/health", "/api/demo", "/api/home", "/api/categories", "/api/shipping-policy", "/api/shipping-policy/**", "/api/grades", "/api/products", "/api/products/**", "/api/terms/**",
                                 "/api/members/login-id-available", "/api/auth/csrf", "/api/auth/session", "/api/auth/dormant", "/api/auth/social/**", "/api/orders/card-companies", "/api/orders/banks", "/api/files/**").permitAll()
                .requestMatchers(HttpMethod.POST, "/api/members", "/api/auth/login", "/api/auth/logout",
                                 "/api/auth/phone/send", "/api/auth/phone/verify", "/api/auth/dormant/**", "/api/auth/social/signup", "/api/account/**").permitAll()
                .requestMatchers("/api/cart", "/api/cart/**").permitAll()   // 비회원도 장바구니 (쿠키로 구분)
                .requestMatchers("/api/guest/**").permitAll()               // 비회원 주문·조회 (조회 권한은 GuestAccess가 세션으로 봄)
                .requestMatchers(HttpMethod.POST, "/api/pg/webhook").permitAll()
                .requestMatchers("/error").permitAll()
                .requestMatchers(HttpMethod.GET, "/api/admin/auth/session").permitAll()
                .requestMatchers(HttpMethod.POST, "/api/admin/auth/login", "/api/admin/auth/otp", "/api/admin/auth/passkey", "/api/admin/auth/passkey/options", "/api/admin/auth/recovery", "/api/admin/auth/password", "/api/admin/auth/logout").permitAll()
                .requestMatchers("/api/admin/**").hasRole("ADMIN")          // 메뉴별 조회·처리 권한은 LoginAdmin이 다시 봄
                .requestMatchers("/api/dev/**").permitAll()                // DevPgController: local 프로필에만 있음
                .anyRequest().hasRole("MEMBER"))
            .exceptionHandling(e -> e
                .authenticationEntryPoint((req, res, ex) -> {
                    res.setStatus(401);
                    res.setContentType(MediaType.APPLICATION_JSON_VALUE);
                    res.setCharacterEncoding("UTF-8");
                    json.writeValue(res.getWriter(), new ApiError("LOGIN_REQUIRED", null, "로그인해 주세요."));
                })
                .accessDeniedHandler((req, res, ex) -> {
                    if (!(ex instanceof org.springframework.security.web.csrf.CsrfException)) {
                        // 회원으로 관리자 화면을, 관리자로 회원 화면을 부름 → 그쪽으로 로그인하라고
                        res.setStatus(401);
                        res.setContentType(MediaType.APPLICATION_JSON_VALUE);
                        res.setCharacterEncoding("UTF-8");
                        json.writeValue(res.getWriter(), new ApiError("LOGIN_REQUIRED", null, req.getRequestURI().startsWith("/api/admin/")
                                ? "관리자로 로그인해 주세요." : "로그인해 주세요."));
                        return;
                    }
                    res.setStatus(403);
                    res.setContentType(MediaType.APPLICATION_JSON_VALUE);
                    res.setCharacterEncoding("UTF-8");
                    json.writeValue(res.getWriter(), new ApiError("FORBIDDEN", null, "화면을 새로 고친 뒤 다시 시도해 주세요."));
                }))
            .httpBasic(AbstractHttpConfigurer::disable)
            .formLogin(AbstractHttpConfigurer::disable)
            .logout(AbstractHttpConfigurer::disable);   // /api/auth/logout 컨트롤러가 처리
        return http.build();
    }

    @Bean
    SecurityContextRepository securityContextRepository() {
        return new HttpSessionSecurityContextRepository();
    }

    /** 비밀번호 해시: {bcrypt}… (나중에 방식을 바꿔도 예전 해시를 읽을 수 있게 접두어 방식).
     *  예전 데이터 호환: 예전 $2a$… 도 bcrypt로 읽음 */
    @Bean
    PasswordEncoder passwordEncoder() {
        var encoder = (DelegatingPasswordEncoder) PasswordEncoderFactories.createDelegatingPasswordEncoder();
        encoder.setDefaultPasswordEncoderForMatches(new BCryptPasswordEncoder());
        return encoder;
    }

    /**
     * CSRF 쿠키 (XSRF-TOKEN): 화면 JS가 읽어 헤더로 돌려보내야 해서 HttpOnly는 끔(spa 기본과 같음).
     * SameSite=Lax를 붙여 다른 사이트에서 보낸 요청에는 쿠키가 안 실리게 (ZAP 10054, 2026-12-22)
     */
    private static org.springframework.security.web.csrf.CookieCsrfTokenRepository csrfCookie() {
        var repo = org.springframework.security.web.csrf.CookieCsrfTokenRepository.withHttpOnlyFalse();
        repo.setCookieCustomizer(b -> b.sameSite("Lax"));
        return repo;
    }
}

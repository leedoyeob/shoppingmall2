package com.shop.admin;

import com.shop.common.AppException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import jakarta.servlet.http.HttpSession;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.stereotype.Component;
import org.springframework.web.method.HandlerMethod;
import org.springframework.web.servlet.HandlerInterceptor;
import org.springframework.web.servlet.config.annotation.InterceptorRegistry;
import org.springframework.web.servlet.config.annotation.WebMvcConfigurer;

import java.io.Serializable;
import java.time.Duration;
import java.time.Instant;

/**
 * @StepUp 이 붙은 관리자 API 앞에서 "최근에 6자리를 다시 넣었는지" 확인 (2026-12-22).
 * 다시 넣은 기록은 세션에 (관리자 아이디 + 시각). 다른 관리자로 바꿔 로그인하면 쓸 수 없음.
 * 넣는 곳: POST /api/admin/auth/step-up (AdminAuthController)
 */
@Component
public class StepUpGuard implements HandlerInterceptor, WebMvcConfigurer {

    static final String KEY = "ADMIN_STEP_UP";

    record Mark(String adminId, Instant at) implements Serializable {
    }

    private final Duration window;

    public StepUpGuard(@Value("${shop.admin.step-up-minutes:10}") long minutes) {
        this.window = Duration.ofMinutes(minutes);
    }

    @Override
    public void addInterceptors(InterceptorRegistry registry) {
        registry.addInterceptor(this).addPathPatterns("/api/admin/**");
    }

    @Override
    public boolean preHandle(HttpServletRequest req, HttpServletResponse res, Object handler) {
        if (!(handler instanceof HandlerMethod hm) || !hm.hasMethodAnnotation(StepUp.class)) return true;
        Authentication a = SecurityContextHolder.getContext().getAuthentication();
        if (a == null || !(a.getPrincipal() instanceof LoginAdmin me)) return true;   // 로그인 확인은 보안 설정이 함
        if (!fresh(req.getSession(false), me.adminId())) {
            throw new AppException(HttpStatus.FORBIDDEN, "STEP_UP_REQUIRED",
                    "돈이나 권한을 바꾸는 작업입니다. 인증 앱의 6자리 번호를 한 번 더 넣어 주세요 (" + window.toMinutes() + "분 동안 다시 묻지 않음).");
        }
        return true;
    }

    boolean fresh(HttpSession s, String adminId) {
        if (s == null) return false;
        return s.getAttribute(KEY) instanceof Mark m && m.adminId().equals(adminId) && m.at().plus(window).isAfter(Instant.now());
    }

    void mark(HttpSession s, String adminId) {
        s.setAttribute(KEY, new Mark(adminId, Instant.now()));
    }

    Instant until(HttpSession s, String adminId) {
        return s != null && s.getAttribute(KEY) instanceof Mark m && m.adminId().equals(adminId) ? m.at().plus(window) : null;
    }
}

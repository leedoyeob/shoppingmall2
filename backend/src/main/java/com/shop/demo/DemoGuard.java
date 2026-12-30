package com.shop.demo;

import com.shop.admin.LoginAdmin;
import com.shop.auth.LoginMember;
import com.shop.common.AppException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import lombok.RequiredArgsConstructor;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.context.annotation.Profile;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.stereotype.Component;
import org.springframework.web.servlet.HandlerInterceptor;
import org.springframework.web.servlet.config.annotation.InterceptorRegistry;
import org.springframework.web.servlet.config.annotation.WebMvcConfigurer;

import java.util.List;
import java.util.regex.Pattern;

/**
 * 공개 데모(demo 프로필)에서만: 여러 방문자가 같이 쓰는 데모 계정을 망가뜨리는 요청을 막음.
 * - 데모 고객으로 로그인: 비밀번호 바꾸기·휴대폰 바꾸기·탈퇴
 * - 관리자: 데모 관리자 계정 고치기(비밀번호·인증 앱 초기화·상태·권한), 데모 관리자 본인 비밀번호 바꾸기, 데모 고객 정지
 * 직접 가입한 계정·새로 만든 관리자는 그대로 다 됨. 데이터는 매일 초기화(deploy/reset.sh)
 */
@Component
@Profile("demo")
@RequiredArgsConstructor
public class DemoGuard implements HandlerInterceptor, WebMvcConfigurer {

    private static final String MESSAGE = "데모에서 같이 쓰는 계정이라 바꿀 수 없습니다. 직접 가입한 계정이나 새로 만든 관리자로 해 보세요.";
    private static final List<String> MEMBER_BLOCKED = List.of("PUT /api/mypage/password", "POST /api/mypage/phone", "POST /api/mypage/withdraw");
    private static final Pattern ADMIN_TARGET = Pattern.compile("^/api/admin/admins/([^/]+)(/.*)?$");
    private static final Pattern MEMBER_SUSPEND = Pattern.compile("^/api/admin/members/(\\d{1,18})/suspend$");

    private final JdbcTemplate jdbc;

    @Value("${shop.demo.member-login-id:}")
    private String memberLoginId;

    @Override
    public void addInterceptors(InterceptorRegistry registry) {
        registry.addInterceptor(this).addPathPatterns("/api/**");
    }

    @Override
    public boolean preHandle(HttpServletRequest req, HttpServletResponse res, Object handler) {
        if ("GET".equals(req.getMethod())) return true;
        String path = req.getRequestURI();
        Authentication a = SecurityContextHolder.getContext().getAuthentication();
        Object me = a == null ? null : a.getPrincipal();

        if (me instanceof LoginMember m && memberLoginId.equals(m.loginId()) && MEMBER_BLOCKED.contains(req.getMethod() + " " + path)) {
            throw blocked();
        }
        if (me instanceof LoginAdmin admin) {
            if ((path.equals("/api/admin/auth/my-password") || path.equals("/api/admin/auth/recovery-code") || path.startsWith("/api/admin/auth/passkeys")) && DemoAccounts.ADMINS.contains(admin.adminId())) throw blocked();
            var t = ADMIN_TARGET.matcher(path);
            if (t.matches() && DemoAccounts.ADMINS.contains(t.group(1))) throw blocked();
            var s = MEMBER_SUSPEND.matcher(path);
            if (s.matches() && isDemoMember(Long.parseLong(s.group(1)))) throw blocked();
        }
        return true;
    }

    private boolean isDemoMember(long memberId) {
        Integer n = jdbc.queryForObject("SELECT COUNT(*) FROM MEMBER WHERE MEMBER_ID = ? AND LOGIN_ID = ?", Integer.class, memberId, memberLoginId);
        return n != null && n > 0;
    }

    private static AppException blocked() {
        return new AppException(HttpStatus.FORBIDDEN, "DEMO_ACCOUNT", MESSAGE);
    }
}

package com.shop.admin;

import com.shop.common.SessionGuard;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.context.SecurityContext;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.security.web.context.SecurityContextRepository;

import java.util.Map;

/**
 * 관리자 세션이 아직 유효한지 요청마다 확인 (2026-12-17, 회원 MemberSessionGuard와 같은 방식).
 * 끊는 경우: 재직이 아님(퇴사·휴직·잠금) · 다른 곳에서 비밀번호나 인증 앱이 바뀜(초기화 포함) · 임시 비밀번호로 바뀜.
 * 권한이 바뀌었으면 세션의 권한을 새 값으로 바꿔 넣음 → 다시 로그인하지 않아도 바로 반영 (빼앗긴 권한도 바로).
 */
public class AdminSessionGuard extends SessionGuard<LoginAdmin> {

    private final AdminMapper admins;
    private final SecurityContextRepository contexts;

    public AdminSessionGuard(AdminMapper admins, SecurityContextRepository contexts) {
        super(LoginAdmin.class);
        this.admins = admins;
        this.contexts = contexts;
    }

    @Override
    protected boolean stillValid(LoginAdmin me, Authentication a, HttpServletRequest req, HttpServletResponse res) {
        AdminMapper.SessionState s = admins.sessionState(me.adminId());
        if (s == null || !"재직".equals(s.adminStatus()) || "Y".equals(s.passwordTempYn())
                || !LoginAdmin.stampOf(s.passwordHash(), s.otpEnabledAt()).equals(me.stamp())) return false;
        Map<String, String> menus = LoginAdmin.menusOf(s.menus());
        if (!menus.equals(me.menus())) {
            SecurityContext ctx = SecurityContextHolder.createEmptyContext();
            ctx.setAuthentication(UsernamePasswordAuthenticationToken.authenticated(me.withMenus(menus), null, a.getAuthorities()));
            SecurityContextHolder.setContext(ctx);
            contexts.saveContext(ctx, req, res);
        }
        return true;
    }
}

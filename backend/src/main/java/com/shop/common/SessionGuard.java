package com.shop.common;

import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import jakarta.servlet.http.HttpSession;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.web.filter.OncePerRequestFilter;

import java.io.IOException;

/**
 * 로그인한 세션이 아직 유효한지 요청마다 확인하는 필터의 공통 부분: 누구인지 꺼내고, 무효면 세션을 버리고 로그인 안 한 요청으로 계속.
 * 무엇이 무효인지(stillValid)만 회원·관리자가 따로 정함.
 * 빈으로 만들지 않음 (서블릿 필터로 한 번 더 등록되지 않게) → SecurityConfig가 직접 만듦.
 */
public abstract class SessionGuard<P> extends OncePerRequestFilter {

    private final Class<P> type;

    protected SessionGuard(Class<P> type) {
        this.type = type;
    }

    protected abstract boolean stillValid(P me, Authentication a, HttpServletRequest req, HttpServletResponse res);

    @Override
    protected final void doFilterInternal(HttpServletRequest req, HttpServletResponse res, FilterChain chain) throws ServletException, IOException {
        Authentication a = SecurityContextHolder.getContext().getAuthentication();
        if (a != null && type.isInstance(a.getPrincipal()) && !stillValid(type.cast(a.getPrincipal()), a, req, res)) {
            SecurityContextHolder.clearContext();
            HttpSession s = req.getSession(false);
            if (s != null) s.invalidate();
        }
        chain.doFilter(req, res);
    }
}

package com.shop.auth;

import com.shop.member.MemberMapper;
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
 * 회원 세션이 아직 유효한지 요청마다 확인 (2026-12-12).
 * 끊는 경우: 다른 곳에서 비밀번호를 바꿈(비밀번호바꾼일시가 로그인 때와 다름 — 비밀번호 찾기·바꾸기 모두) ·
 * 정지·휴면·탈퇴가 됨. 끊으면 세션을 버리고 로그인 안 한 요청으로 계속 → 회원 전용 API는 401.
 * 이 기기에서 바꾼 비밀번호는 컨트롤러가 세션의 stamp를 새 값으로 바꿔 둬서 끊기지 않음.
 * 빈으로 만들지 않음 (서블릿 필터로 한 번 더 등록되지 않게) → SecurityConfig가 직접 만듦.
 */
public class MemberSessionGuard extends OncePerRequestFilter {

    private final MemberMapper members;

    public MemberSessionGuard(MemberMapper members) {
        this.members = members;
    }

    @Override
    protected void doFilterInternal(HttpServletRequest req, HttpServletResponse res, FilterChain chain) throws ServletException, IOException {
        Authentication a = SecurityContextHolder.getContext().getAuthentication();
        if (a != null && a.getPrincipal() instanceof LoginMember m && !valid(m)) {
            SecurityContextHolder.clearContext();
            HttpSession s = req.getSession(false);
            if (s != null) s.invalidate();
        }
        chain.doFilter(req, res);
    }

    private boolean valid(LoginMember m) {
        MemberMapper.SessionState s = members.sessionState(m.memberId());
        return s != null && "정상".equals(s.memberStatus()) && LoginMember.stampOf(s.passwordChangedAt()).equals(m.stamp());
    }
}

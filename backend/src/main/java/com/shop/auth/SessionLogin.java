package com.shop.auth;

import com.shop.cart.CartOwnerResolver;
import com.shop.cart.CartService;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import lombok.RequiredArgsConstructor;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.core.authority.AuthorityUtils;
import org.springframework.security.core.context.SecurityContext;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.security.core.context.SecurityContextHolderStrategy;
import org.springframework.security.web.context.SecurityContextRepository;
import org.springframework.stereotype.Component;

/** 회원을 세션에 로그인시킴 (아이디 로그인 · 휴면 해제 뒤 · 소셜 로그인이 같이 씀) */
@Component
@RequiredArgsConstructor
public class SessionLogin {

    private final SecurityContextRepository contextRepository;
    private final CartService carts;
    private final CartOwnerResolver cartOwners;
    private final SecurityContextHolderStrategy holder = SecurityContextHolder.getContextHolderStrategy();

    /** 새 로그인: 세션 번호를 바꾸고(세션 고정 공격 막기) 회원을 넣고, 비회원 장바구니를 합침 */
    public void establish(LoginMember m, HttpServletRequest http, HttpServletResponse res) {
        http.getSession();
        http.changeSessionId();
        com.shop.config.SessionLifetimeFilter.markLogin(http.getSession());
        save(m, http, res);
        String guestKey = cartOwners.guestKey(http);
        if (guestKey != null) {
            carts.mergeGuest(guestKey, m.memberId());
            cartOwners.clearGuestKey(res);
        }
    }

    /** 이미 로그인한 세션의 회원 값만 바꿈 (이 기기에서 비밀번호를 바꿨을 때 새 stamp로) */
    public void save(LoginMember m, HttpServletRequest http, HttpServletResponse res) {
        SecurityContext ctx = holder.createEmptyContext();
        ctx.setAuthentication(UsernamePasswordAuthenticationToken.authenticated(m, null, AuthorityUtils.createAuthorityList("ROLE_MEMBER")));
        holder.setContext(ctx);
        contextRepository.saveContext(ctx, http, res);
    }
}

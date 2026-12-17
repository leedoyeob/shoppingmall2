package com.shop.cart;

import com.shop.auth.LoginMember;
import jakarta.servlet.http.Cookie;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import org.springframework.http.ResponseCookie;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.stereotype.Component;

import java.time.Duration;
import java.util.Arrays;
import java.util.UUID;

/**
 * 누가 장바구니 주인인지: 로그인했으면 회원, 아니면 비회원 쿠키(GUEST_CART, HttpOnly, 30일).
 * 비회원 쿠키는 처음 담을 때 만듦. 로그인하면 비회원 장바구니를 회원 것으로 합치고 쿠키를 지움.
 */
@Component
public class CartOwnerResolver {

    static final String COOKIE = "GUEST_CART";

    /** 지금 주인. 비회원인데 쿠키가 없으면 create=true일 때만 새로 만듦 (없으면 null) */
    public CartOwner resolve(HttpServletRequest req, HttpServletResponse res, boolean create) {
        Authentication a = SecurityContextHolder.getContext().getAuthentication();
        if (a != null && a.getPrincipal() instanceof LoginMember m) return CartOwner.member(m.memberId());
        String key = guestKey(req);
        if (key == null && create) {
            key = UUID.randomUUID().toString();
            res.addHeader("Set-Cookie", cookie(key, Duration.ofDays(30)).toString());
        }
        return key == null ? null : CartOwner.guest(key);
    }

    public String guestKey(HttpServletRequest req) {
        if (req.getCookies() == null) return null;
        return Arrays.stream(req.getCookies()).filter(c -> COOKIE.equals(c.getName())).map(Cookie::getValue)
                .filter(v -> v.matches("[0-9a-f-]{36}")).findFirst().orElse(null);
    }

    public void clearGuestKey(HttpServletResponse res) {
        res.addHeader("Set-Cookie", cookie("", Duration.ZERO).toString());
    }

    private static ResponseCookie cookie(String value, Duration maxAge) {
        return ResponseCookie.from(COOKIE, value).httpOnly(true).sameSite("Lax").path("/").maxAge(maxAge).build();
    }
}

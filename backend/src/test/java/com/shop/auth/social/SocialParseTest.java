package com.shop.auth.social;

import org.junit.jupiter.api.Test;

import java.util.Map;

import static org.junit.jupiter.api.Assertions.*;

class SocialParseTest {

    @Test
    void kakao() {
        var u = SocialClient.parse(SocialProvider.KAKAO, Map.of("id", 12345L,
                "kakao_account", Map.of("email", "a@b.c", "is_email_verified", true, "profile", Map.of("nickname", "카카오닉"))));
        assertEquals(new SocialUser("12345", "a@b.c", true, "카카오닉", null), u);
    }

    @Test
    void naverWithoutEmail() {
        var u = SocialClient.parse(SocialProvider.NAVER, Map.of("resultcode", "00", "response", Map.of("id", "nv-1", "nickname", "네이버닉", "age", "30-39")));
        assertEquals(new SocialUser("nv-1", null, null, "네이버닉", "30-39"), u);
    }

    @Test
    void google() {
        var u = SocialClient.parse(SocialProvider.GOOGLE, Map.of("sub", "g-9", "email", "g@x.com", "email_verified", "true", "name", "구글"));
        assertEquals(new SocialUser("g-9", "g@x.com", true, "구글", null), u);
    }

    @Test
    void redirectOnlyToOwnPaths() {
        assertEquals("/mypage/orders?x=1", SocialService.safePath("/mypage/orders?x=1"));
        assertEquals("/", SocialService.safePath("//evil.com"));
        assertEquals("/", SocialService.safePath("https://evil.com"));
        assertEquals("/", SocialService.safePath("/\\evil.com"));
        // 브라우저는 주소 속 탭·줄바꿈을 지우고 읽음: "/<탭>/evil.com" → "//evil.com" (2026-12-24 로그인 점검에서 찾음)
        assertEquals("/", SocialService.safePath("/\t/evil.com"));
        assertEquals("/", SocialService.safePath("/\n/evil.com"));
        assertEquals("/", SocialService.safePath("/\u0000/evil.com"));
        assertEquals("/", SocialService.safePath(null));
    }

    @Test
    void providerFromPath() {
        assertEquals(SocialProvider.KAKAO, SocialProvider.of("kakao").orElseThrow());
        assertTrue(SocialProvider.of("apple").isEmpty());
    }
}

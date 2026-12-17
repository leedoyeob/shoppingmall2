package com.shop.auth.social;

import java.util.Arrays;
import java.util.Optional;

/**
 * 소셜 로그인 업체. DB 값(SOCIAL_ACCOUNT.PROVIDER)은 이름 그대로, 가입경로·로그인방법은 한글.
 * 애플은 DB 칸은 있지만 아직 안 붙임 (client secret을 개인키로 서명한 JWT로 만들어야 하고, 이름을 첫 로그인 때만 줌)
 */
public enum SocialProvider {
    KAKAO("카카오", "https://kauth.kakao.com/oauth/authorize", "https://kauth.kakao.com/oauth/token", "https://kapi.kakao.com/v2/user/me", "account_email profile_nickname"),
    NAVER("네이버", "https://nid.naver.com/oauth2.0/authorize", "https://nid.naver.com/oauth2.0/token", "https://openapi.naver.com/v1/nid/me", null),
    GOOGLE("구글", "https://accounts.google.com/o/oauth2/v2/auth", "https://oauth2.googleapis.com/token", "https://openidconnect.googleapis.com/v1/userinfo", "openid email profile");

    public final String label;
    final String authorizeUrl;
    final String tokenUrl;
    final String userUrl;
    final String scope;

    SocialProvider(String label, String authorizeUrl, String tokenUrl, String userUrl, String scope) {
        this.label = label;
        this.authorizeUrl = authorizeUrl;
        this.tokenUrl = tokenUrl;
        this.userUrl = userUrl;
        this.scope = scope;
    }

    /** 주소의 kakao·naver·google */
    public static Optional<SocialProvider> of(String s) {
        return Arrays.stream(values()).filter(p -> p.name().equalsIgnoreCase(s)).findFirst();
    }
}

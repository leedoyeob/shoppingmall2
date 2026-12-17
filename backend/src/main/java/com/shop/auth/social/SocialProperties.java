package com.shop.auth.social;

import org.springframework.boot.context.properties.ConfigurationProperties;

import java.util.Map;

/**
 * 소셜 로그인 설정 (shop.social).
 * fake: 개발용 가짜 로그인 (업체에 가지 않고 바로 돌아옴, local 프로필만).
 * redirect-base: 업체에 알려 줄 돌아올 주소의 앞부분 (비우면 요청 주소). 업체 콘솔에 {redirect-base}/api/auth/social/{kakao|naver|google}/callback 등록.
 * clients: kakao·naver·google 각각 client-id·client-secret (비어 있으면 그 버튼을 숨김)
 */
@ConfigurationProperties(prefix = "shop.social")
public record SocialProperties(boolean fake, String redirectBase, Map<String, Client> clients) {

    public record Client(String clientId, String clientSecret) {
    }

    public SocialProperties {
        clients = clients == null ? Map.of() : clients;
    }

    Client client(SocialProvider p) {
        Client c = clients.get(p.name().toLowerCase());
        return c == null || c.clientId() == null || c.clientId().isBlank() ? null : c;
    }

    boolean enabled(SocialProvider p) {
        return fake || client(p) != null;
    }
}

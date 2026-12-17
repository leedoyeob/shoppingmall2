package com.shop.auth.social;

import com.shop.common.AppException;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.stereotype.Component;
import org.springframework.util.LinkedMultiValueMap;
import org.springframework.util.MultiValueMap;
import org.springframework.web.client.RestClient;
import org.springframework.web.client.RestClientException;
import org.springframework.web.util.UriComponentsBuilder;
import tools.jackson.databind.ObjectMapper;

import java.util.Map;

/**
 * 업체와 주고받기 (OAuth 2.0 authorization code). 가짜 모드면 업체에 가지 않음: 코드 "fake-아무글자" → 그 글자가 사용자 번호.
 */
@Component
@RequiredArgsConstructor
public class SocialClient {

    static final String FAKE_PREFIX = "fake-";

    private final SocialProperties props;
    private final ObjectMapper json;
    private final RestClient http = RestClient.create();

    /** 업체 로그인 화면 주소. 가짜면 바로 우리 callback으로 */
    String authorizeUrl(SocialProvider p, String state, String redirectUri, String fakeId) {
        if (props.fake()) {
            String id = fakeId == null || fakeId.isBlank() ? "user" : fakeId.replaceAll("[^A-Za-z0-9_-]", "");
            return UriComponentsBuilder.fromUriString(redirectUri).queryParam("code", FAKE_PREFIX + id).queryParam("state", state).build().encode().toUriString();
        }
        SocialProperties.Client c = require(p);
        UriComponentsBuilder b = UriComponentsBuilder.fromUriString(p.authorizeUrl)
                .queryParam("response_type", "code").queryParam("client_id", c.clientId())
                .queryParam("redirect_uri", redirectUri).queryParam("state", state);
        if (p.scope != null) b.queryParam("scope", p.scope);
        return b.build().encode().toUriString();
    }

    /** 코드 → 토큰 → 사용자 */
    SocialUser fetchUser(SocialProvider p, String code, String state, String redirectUri) {
        if (props.fake()) {
            if (!code.startsWith(FAKE_PREFIX)) throw failed();
            String id = code.substring(FAKE_PREFIX.length());
            return new SocialUser(id, id + "@example.com", true, "소셜" + id, p == SocialProvider.NAVER ? "20-29" : null);
        }
        SocialProperties.Client c = require(p);
        try {
            MultiValueMap<String, String> form = new LinkedMultiValueMap<>();
            form.add("grant_type", "authorization_code");
            form.add("client_id", c.clientId());
            if (c.clientSecret() != null) form.add("client_secret", c.clientSecret());
            form.add("redirect_uri", redirectUri);
            form.add("code", code);
            if (p == SocialProvider.NAVER) form.add("state", state);
            Map<?, ?> token = json.readValue(http.post().uri(p.tokenUrl).contentType(MediaType.APPLICATION_FORM_URLENCODED)
                    .body(form).retrieve().body(String.class), Map.class);
            Object access = token.get("access_token");
            if (access == null) throw failed();
            Map<?, ?> u = json.readValue(http.get().uri(p.userUrl).header("Authorization", "Bearer " + access)
                    .retrieve().body(String.class), Map.class);
            return parse(p, u);
        } catch (RestClientException e) {
            throw failed();
        }
    }

    /** 업체마다 다른 응답 모양 → SocialUser */
    static SocialUser parse(SocialProvider p, Map<?, ?> u) {
        return switch (p) {
            case KAKAO -> {
                Map<?, ?> acc = map(u.get("kakao_account"));
                Map<?, ?> prof = map(acc.get("profile"));
                yield new SocialUser(str(u.get("id")), str(acc.get("email")), bool(acc.get("is_email_verified")), str(prof.get("nickname")), null);
            }
            case NAVER -> {
                Map<?, ?> r = map(u.get("response"));
                yield new SocialUser(str(r.get("id")), str(r.get("email")), null, str(r.get("nickname")), str(r.get("age")));
            }
            case GOOGLE -> new SocialUser(str(u.get("sub")), str(u.get("email")), bool(u.get("email_verified")), str(u.get("name")), null);
        };
    }

    private static Map<?, ?> map(Object o) {
        return o instanceof Map<?, ?> m ? m : Map.of();
    }

    private static String str(Object o) {
        return o == null ? null : o.toString();
    }

    private static Boolean bool(Object o) {
        return o instanceof Boolean b ? b : o == null ? null : Boolean.valueOf(o.toString());
    }

    private SocialProperties.Client require(SocialProvider p) {
        SocialProperties.Client c = props.client(p);
        if (c == null) throw new AppException(HttpStatus.NOT_FOUND, "SOCIAL_OFF", p.label + " 로그인은 쓰지 않습니다.");
        return c;
    }

    static AppException failed() {
        return new AppException(HttpStatus.BAD_GATEWAY, "SOCIAL_FAILED", "소셜 로그인 확인에 실패했습니다. 다시 시도해 주세요.");
    }
}

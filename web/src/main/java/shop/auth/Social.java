package shop.auth;

import java.io.Serializable;
import java.util.Arrays;
import java.util.List;
import java.util.Map;
import java.util.Optional;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.core.env.Environment;
import org.springframework.http.MediaType;
import org.springframework.stereotype.Component;
import org.springframework.util.LinkedMultiValueMap;
import org.springframework.util.MultiValueMap;
import org.springframework.web.client.RestClient;
import org.springframework.web.client.RestClientException;
import org.springframework.web.util.UriComponentsBuilder;

import com.fasterxml.jackson.databind.ObjectMapper;

import shop.ShopException;

/**
 * 소셜 로그인 업체와 주고받기 (관리자 화면 백엔드 SocialClient와 같은 방식, OAuth 2.0 authorization code).
 * shop.social.fake=true면 업체에 가지 않음 (데모): 코드 "fake-아무글자" → 그 글자가 업체 사용자 번호.
 * 진짜로 쓰려면 shop.social.{kakao|naver|google}.client-id·client-secret을 넣고 업체 콘솔에 {redirect-base}/social/{kakao|naver|google}/callback 등록.
 */
@Component
public class Social {
    static final String FAKE_PREFIX = "fake-";

    public enum Provider {
        KAKAO("카카오", "https://kauth.kakao.com/oauth/authorize", "https://kauth.kakao.com/oauth/token", "https://kapi.kakao.com/v2/user/me", "account_email profile_nickname"),
        NAVER("네이버", "https://nid.naver.com/oauth2.0/authorize", "https://nid.naver.com/oauth2.0/token", "https://openapi.naver.com/v1/nid/me", null),
        GOOGLE("구글", "https://accounts.google.com/o/oauth2/v2/auth", "https://oauth2.googleapis.com/token", "https://openidconnect.googleapis.com/v1/userinfo", "openid email profile");

        public final String label;
        final String authorizeUrl, tokenUrl, userUrl, scope;

        Provider(String label, String authorizeUrl, String tokenUrl, String userUrl, String scope) {
            this.label = label;
            this.authorizeUrl = authorizeUrl;
            this.tokenUrl = tokenUrl;
            this.userUrl = userUrl;
            this.scope = scope;
        }

        public static Optional<Provider> of(String s) {
            return Arrays.stream(values()).filter(p -> p.name().equalsIgnoreCase(s)).findFirst();
        }

        public String path() {
            return name().toLowerCase();
        }
    }

    /** 업체가 알려 준 사용자 */
    public record User(String providerUserId, String email, Boolean emailVerified, String nickname, String naverAgeRange) implements Serializable {}

    private final boolean fake;
    private final String redirectBase;
    private final Environment env;
    private final ObjectMapper json = new ObjectMapper();
    private final RestClient http = RestClient.create();

    public Social(@Value("${shop.social.fake:false}") boolean fake, @Value("${shop.social.redirect-base:}") String redirectBase, Environment env) {
        this.fake = fake;
        this.redirectBase = redirectBase;
        this.env = env;
    }

    public boolean fake() {
        return fake;
    }

    private String[] client(Provider p) {
        String id = env.getProperty("shop.social." + p.path() + ".client-id", "");
        return id.isBlank() ? null : new String[]{id, env.getProperty("shop.social." + p.path() + ".client-secret", "")};
    }

    public List<Provider> enabled() {
        return Arrays.stream(Provider.values()).filter(p -> fake || client(p) != null).toList();
    }

    /** 업체에 알려 줄 돌아올 주소 */
    public String callbackUri(String requestBase, Provider p) {
        String base = redirectBase == null || redirectBase.isBlank() ? requestBase : redirectBase.replaceAll("/+$", "");
        return base + "/social/" + p.path() + "/callback";
    }

    /** 업체 로그인 화면 주소. 가짜면 바로 우리 callback으로 */
    public String authorizeUrl(Provider p, String state, String redirectUri, String fakeId) {
        if (fake) {
            String id = fakeId == null || fakeId.isBlank() ? "user" : fakeId.replaceAll("[^A-Za-z0-9_-]", "");
            if (id.isEmpty()) id = "user";
            return UriComponentsBuilder.fromUriString(redirectUri).queryParam("code", FAKE_PREFIX + id).queryParam("state", state).build().encode().toUriString();
        }
        String[] c = require(p);
        UriComponentsBuilder b = UriComponentsBuilder.fromUriString(p.authorizeUrl)
                .queryParam("response_type", "code").queryParam("client_id", c[0]).queryParam("redirect_uri", redirectUri).queryParam("state", state);
        if (p.scope != null) b.queryParam("scope", p.scope);
        return b.build().encode().toUriString();
    }

    /** 코드 → 토큰 → 사용자 */
    public User fetchUser(Provider p, String code, String state, String redirectUri) {
        if (fake) {
            if (code == null || !code.startsWith(FAKE_PREFIX)) throw failed();
            String id = code.substring(FAKE_PREFIX.length());
            return new User(id, id + "@example.com", true, "소셜" + id, p == Provider.NAVER ? "20-29" : null);
        }
        String[] c = require(p);
        try {
            MultiValueMap<String, String> form = new LinkedMultiValueMap<>();
            form.add("grant_type", "authorization_code");
            form.add("client_id", c[0]);
            if (!c[1].isBlank()) form.add("client_secret", c[1]);
            form.add("redirect_uri", redirectUri);
            form.add("code", code);
            if (p == Provider.NAVER) form.add("state", state);
            Map<?, ?> token = json.readValue(http.post().uri(p.tokenUrl).contentType(MediaType.APPLICATION_FORM_URLENCODED).body(form).retrieve().body(String.class), Map.class);
            Object access = token.get("access_token");
            if (access == null) throw failed();
            Map<?, ?> u = json.readValue(http.get().uri(p.userUrl).header("Authorization", "Bearer " + access).retrieve().body(String.class), Map.class);
            return parse(p, u);
        } catch (RestClientException | java.io.IOException e) {
            throw failed();
        }
    }

    static User parse(Provider p, Map<?, ?> u) {
        return switch (p) {
            case KAKAO -> {
                Map<?, ?> acc = map(u.get("kakao_account"));
                Map<?, ?> prof = map(acc.get("profile"));
                yield new User(str(u.get("id")), str(acc.get("email")), bool(acc.get("is_email_verified")), str(prof.get("nickname")), null);
            }
            case NAVER -> {
                Map<?, ?> r = map(u.get("response"));
                yield new User(str(r.get("id")), str(r.get("email")), null, str(r.get("nickname")), str(r.get("age")));
            }
            case GOOGLE -> new User(str(u.get("sub")), str(u.get("email")), bool(u.get("email_verified")), str(u.get("name")), null);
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

    private String[] require(Provider p) {
        String[] c = client(p);
        if (c == null) throw new ShopException(p.label + " 로그인은 쓰지 않아요");
        return c;
    }

    static ShopException failed() {
        return new ShopException("소셜 로그인 확인에 실패했어요. 다시 해 주세요");
    }
}

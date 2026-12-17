package com.shop.auth.social;

import com.shop.auth.LoginMember;
import com.shop.auth.SessionLogin;
import com.shop.common.AppException;
import com.shop.common.ClientInfo;
import com.shop.member.MemberMapper;
import com.shop.member.MemberProfile;
import com.shop.member.SocialSignupRequest;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import jakarta.validation.Valid;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.servlet.support.ServletUriComponentsBuilder;
import org.springframework.web.util.UriComponentsBuilder;

import java.io.IOException;
import java.util.Arrays;
import java.util.List;
import java.util.Map;

/**
 * 소셜 로그인 주소 (2026-12-12).
 * 시작 GET /api/auth/social/{kakao|naver|google}/start?from=/돌아갈경로 (연결은 mode=link, 로그인한 회원만)
 * → 업체 → GET .../callback → 화면으로 보냄: 로그인 = from, 처음 = /signup/social, 휴면 = /dormant, 실패 = /login?socialError=코드,
 *   연결 = /mypage/social?linked=업체 (실패 = ?error=코드)
 */
@Slf4j
@RestController
@RequiredArgsConstructor
public class SocialController {

    private final SocialService service;
    private final SocialClient client;
    private final SocialProperties props;
    private final SessionLogin sessionLogin;
    private final MemberMapper members;

    public record ProviderView(String code, String name) {
    }

    /** 쓸 수 있는 업체 (설정이 있는 것만, 가짜 모드면 모두) */
    @GetMapping("/api/auth/social/providers")
    public Map<String, Object> providers() {
        return Map.of("fake", props.fake(), "providers", enabled().stream().map(p -> new ProviderView(p.name(), p.label)).toList());
    }

    @GetMapping("/api/auth/social/{provider}/start")
    public void start(@PathVariable String provider, @RequestParam(defaultValue = "/") String from, @RequestParam(defaultValue = "login") String mode,
                      @RequestParam(required = false) String fakeId, @AuthenticationPrincipal LoginMember m,
                      HttpServletRequest http, HttpServletResponse res) throws IOException {
        SocialProvider p = provider(provider);
        boolean link = "link".equals(mode);
        if (link && m == null) {
            res.sendRedirect("/login");
            return;
        }
        String state = service.begin(http.getSession(), p, link, link ? m.memberId() : null, from);
        res.sendRedirect(client.authorizeUrl(p, state, callbackUri(http, p), fakeId));
    }

    @GetMapping("/api/auth/social/{provider}/callback")
    public void callback(@PathVariable String provider, @RequestParam(required = false) String code, @RequestParam(required = false) String state,
                         @RequestParam(required = false) String error, @AuthenticationPrincipal LoginMember m,
                         HttpServletRequest http, HttpServletResponse res) throws IOException {
        SocialProvider p = provider(provider);
        SocialService.State s;
        try {
            s = service.takeState(http.getSession(), p, state);
        } catch (AppException e) {
            res.sendRedirect(page("/login", "socialError", e.code()));
            return;
        }
        if (s.link()) {
            if (m == null || s.memberId() == null || m.memberId() != s.memberId()) {
                res.sendRedirect(page("/login", "socialError", "SOCIAL_STATE"));
                return;
            }
            try {
                if (error != null || code == null) throw new AppException(HttpStatus.BAD_REQUEST, "SOCIAL_CANCELED", "취소했습니다.");
                service.link(m.memberId(), p, client.fetchUser(p, code, state, callbackUri(http, p)));
                res.sendRedirect(page("/mypage/social", "linked", p.name()));
            } catch (AppException e) {
                res.sendRedirect(page("/mypage/social", "error", e.code()));
            }
            return;
        }
        try {
            if (error != null || code == null) throw new AppException(HttpStatus.BAD_REQUEST, "SOCIAL_CANCELED", "취소했습니다.");
            SocialUser u = client.fetchUser(p, code, state, callbackUri(http, p));
            SocialService.Outcome o = service.login(http.getSession(), p, u, s.from(), ClientInfo.ip(http), http.getHeader("User-Agent"));
            switch (o) {
                case SocialService.LoggedIn li -> {
                    sessionLogin.establish(li.member(), http, res);
                    res.sendRedirect(s.from());
                }
                case SocialService.Dormant d -> res.sendRedirect("/dormant");
                case SocialService.NeedSignup n -> res.sendRedirect("/signup/social");
            }
        } catch (AppException e) {
            log.info("소셜 로그인 실패 {} {}", p, e.code());
            res.sendRedirect(page("/login", "socialError", e.code()));
        }
    }

    /** 소셜 가입 화면: 업체가 알려 준 이메일·닉네임 (없으면 404 → 로그인 화면으로) */
    @GetMapping("/api/auth/social/pending")
    public ResponseEntity<SocialService.PendingView> pending(HttpServletRequest http) {
        SocialService.PendingView v = service.pendingView(http.getSession());
        return v == null ? ResponseEntity.notFound().build() : ResponseEntity.ok(v);
    }

    public record SignupResult(MemberProfile profile, String from) {
    }

    @PostMapping("/api/auth/social/signup")
    @ResponseStatus(HttpStatus.CREATED)
    public SignupResult signup(@Valid @RequestBody SocialSignupRequest req, HttpServletRequest http, HttpServletResponse res) {
        String from = service.pendingFrom(http.getSession());
        LoginMember m = service.signup(http.getSession(), req, ClientInfo.ip(http), http.getHeader("User-Agent"));
        sessionLogin.establish(m, http, res);
        return new SignupResult(members.findProfile(m.memberId()), from);
    }

    // ── 마이페이지: 연결 목록·해제 (연결은 start?mode=link)

    @GetMapping("/api/mypage/social")
    public SocialService.Links links(@AuthenticationPrincipal LoginMember m) {
        return service.links(m.memberId(), enabled().stream().map(Enum::name).toList());
    }

    @DeleteMapping("/api/mypage/social/{provider}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void unlink(@AuthenticationPrincipal LoginMember m, @PathVariable String provider) {
        service.unlink(m.memberId(), SocialProvider.of(provider)
                .orElseThrow(() -> new AppException(HttpStatus.NOT_FOUND, "SOCIAL_OFF", "없는 소셜 로그인입니다.")));
    }

    private List<SocialProvider> enabled() {
        return Arrays.stream(SocialProvider.values()).filter(props::enabled).toList();
    }

    private SocialProvider provider(String s) {
        return SocialProvider.of(s).filter(props::enabled)
                .orElseThrow(() -> new AppException(HttpStatus.NOT_FOUND, "SOCIAL_OFF", "쓰지 않는 소셜 로그인입니다."));
    }

    /** 업체에 알려 줄 돌아올 주소 (시작과 callback에서 같아야 함) */
    private String callbackUri(HttpServletRequest http, SocialProvider p) {
        String base = props.redirectBase() == null || props.redirectBase().isBlank()
                ? ServletUriComponentsBuilder.fromContextPath(http).build().toUriString() : props.redirectBase().replaceAll("/+$", "");
        return base + "/api/auth/social/" + p.name().toLowerCase() + "/callback";
    }

    private static String page(String path, String key, String value) {
        return UriComponentsBuilder.fromPath(path).queryParam(key, value).build().encode().toUriString();
    }
}

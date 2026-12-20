package com.shop.auth;

import com.shop.cart.CartOwnerResolver;
import com.shop.cart.CartService;
import com.shop.common.ApiError;
import com.shop.member.MemberMapper;
import com.shop.member.MemberProfile;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import jakarta.validation.Valid;
import jakarta.validation.constraints.NotBlank;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.core.authority.AuthorityUtils;
import org.springframework.security.core.context.SecurityContext;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.security.core.context.SecurityContextHolderStrategy;
import org.springframework.security.web.authentication.logout.SecurityContextLogoutHandler;
import org.springframework.security.web.context.SecurityContextRepository;
import org.springframework.security.web.csrf.CsrfToken;
import org.springframework.web.bind.annotation.*;

import java.util.HashMap;
import java.util.Map;

@RestController
@RequestMapping("/api/auth")
@RequiredArgsConstructor
public class AuthController {

    private final LoginService loginService;
    private final PhoneVerification phoneVerification;
    private final MemberMapper members;
    private final SessionLogin sessionLogin;
    private final DormantService dormantService;
    private final SecurityContextHolderStrategy holder = SecurityContextHolder.getContextHolderStrategy();

    public record LoginRequest(@NotBlank(message = "아이디를 입력해 주세요.") String loginId,
                               @NotBlank(message = "비밀번호를 입력해 주세요.") String password) {
    }

    public record PhoneSendRequest(@NotBlank(message = "휴대폰 번호를 입력해 주세요.") String phone) {
    }

    public record PhoneVerifyRequest(@NotBlank(message = "휴대폰 번호를 입력해 주세요.") String phone,
                                     @NotBlank(message = "인증번호를 입력해 주세요.") String code) {
    }

    /** 화면이 처음 뜰 때 부름: CSRF 쿠키(XSRF-TOKEN)를 만들어 둠 */
    @GetMapping("/csrf")
    public Map<String, String> csrf(CsrfToken token) {
        return Map.of("headerName", token.getHeaderName());
    }

    @PostMapping("/login")
    public ResponseEntity<?> login(@Valid @RequestBody LoginRequest req, HttpServletRequest http, HttpServletResponse res) {
        LoginService.Result r = loginService.login(req.loginId(), req.password(), http.getRemoteAddr(), http.getHeader("User-Agent"));
        if (r instanceof LoginService.Failure f) {
            return ResponseEntity.status(HttpStatus.UNAUTHORIZED).body(new ApiError(f.code(), null, f.message()));
        }
        if (r instanceof LoginService.Dormant d) {
            // 비밀번호까지 맞음 → 이 세션에서만 휴면 해제(휴대폰 본인 확인)를 할 수 있게 표시 (DormantService)
            DormantService.markPending(http.getSession(), d.memberId(), d.loginId());
            return ResponseEntity.status(HttpStatus.UNAUTHORIZED).body(new ApiError("MEMBER_DORMANT", null,
                    "오래 로그인하지 않아 휴면 계정이 되었습니다. 가입한 휴대폰으로 본인 확인을 하면 바로 다시 쓸 수 있습니다."));
        }
        LoginMember m = ((LoginService.Success) r).member();
        sessionLogin.establish(m, http, res);
        return ResponseEntity.ok(members.findProfile(m.memberId()));
    }

    // ── 휴면 해제 (로그인에서 MEMBER_DORMANT를 받은 세션만) ──

    @GetMapping("/dormant")
    public Map<String, Object> dormant(HttpServletRequest http) {
        String loginId = dormantService.pendingLoginId(http.getSession());
        Map<String, Object> body = new HashMap<>();
        body.put("pending", loginId != null);
        if (loginId != null) body.put("loginId", loginId);
        return body;
    }

    @PostMapping("/dormant/send")
    public Map<String, Object> sendDormantCode(@Valid @RequestBody PhoneSendRequest req, HttpServletRequest http) {
        String devCode = dormantService.send(http.getSession(), req.phone());
        Map<String, Object> body = new HashMap<>();
        body.put("sent", true);
        if (devCode != null) body.put("devCode", devCode);
        return body;
    }

    /** 풀리면 바로 로그인 */
    @PostMapping("/dormant/release")
    public MemberProfile releaseDormant(@Valid @RequestBody PhoneVerifyRequest req, HttpServletRequest http, HttpServletResponse res) {
        LoginMember m = dormantService.release(http.getSession(), req.phone(), req.code(), http.getRemoteAddr(), http.getHeader("User-Agent"));
        sessionLogin.establish(m, http, res);
        return members.findProfile(m.memberId());
    }

    @PostMapping("/logout")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void logout(HttpServletRequest http, HttpServletResponse res) {
        new SecurityContextLogoutHandler().logout(http, res, holder.getContext().getAuthentication());
    }

    /**
     * 화면이 처음 켤 때 로그인 상태만 확인 (손님이면 member: null, 200).
     * /me는 "로그인 필요" 약속(401)을 그대로 두고, 손님 방문마다 브라우저 콘솔에 401이 찍히지 않게 따로 둠
     */
    @GetMapping("/session")
    public Map<String, Object> session(@AuthenticationPrincipal LoginMember m) {
        Map<String, Object> body = new HashMap<>();
        body.put("member", m == null ? null : members.findProfile(m.memberId()));
        return body;
    }

    /** 지금 로그인한 회원 (없으면 401) */
    @GetMapping("/me")
    public MemberProfile me(@AuthenticationPrincipal LoginMember m) {
        return members.findProfile(m.memberId());
    }

    @PostMapping("/phone/send")
    public Map<String, Object> sendPhoneCode(@Valid @RequestBody PhoneSendRequest req, HttpServletRequest http) {
        String devCode = phoneVerification.send(http.getSession(), req.phone());
        Map<String, Object> body = new HashMap<>();
        body.put("sent", true);
        if (devCode != null) body.put("devCode", devCode);   // 개발 프로필에서만
        return body;
    }

    @PostMapping("/phone/verify")
    public Map<String, Boolean> verifyPhone(@Valid @RequestBody PhoneVerifyRequest req, HttpServletRequest http) {
        phoneVerification.verify(http.getSession(), req.phone(), req.code());
        return Map.of("verified", true);
    }
}

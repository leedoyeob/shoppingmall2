package com.shop.admin;

import com.shop.common.ApiError;
import com.shop.common.ClientInfo;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import jakarta.servlet.http.HttpSession;
import jakarta.validation.Valid;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;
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
import org.springframework.web.bind.annotation.*;

import java.util.List;
import java.util.Map;

/**
 * 관리자 로그인 (2026-12-17: 2차 인증). POST /login → {step} → POST /otp → (임시 비밀번호면 {step: PASSWORD} → POST /password) → 로그인한 관리자.
 * 같은 브라우저에서 회원으로 로그인해 있었다면 관리자 로그인으로 바뀜 (세션 하나에 로그인 하나).
 */
@RestController
@RequestMapping("/api/admin/auth")
@RequiredArgsConstructor
public class AdminAuthController {

    static final String PENDING = "ADMIN_LOGIN_PENDING";

    private final AdminAuthService auth;
    private final StepUpGuard stepUp;
    private final com.shop.admin.passkey.PasskeyService passkeys;
    private final AdminMapper admins;
    private final SecurityContextRepository contextRepository;
    private final SecurityContextHolderStrategy holder = SecurityContextHolder.getContextHolderStrategy();

    public record LoginRequest(@NotBlank(message = "아이디를 입력해 주세요.") String adminId,
                               @NotBlank(message = "비밀번호를 입력해 주세요.") String password) {
    }

    public record OtpRequest(@NotBlank(message = "인증 앱의 6자리 번호를 입력해 주세요.") String code) {
    }

    public record PasswordRequest(@NotBlank(message = "새 비밀번호를 입력해 주세요.") String password) {
    }

    public record ChangeRequest(@NotBlank(message = "지금 비밀번호를 입력해 주세요.") String current,
                                @NotBlank(message = "새 비밀번호를 입력해 주세요.") String password) {
    }

    @PostMapping("/login")
    public ResponseEntity<?> login(@Valid @RequestBody LoginRequest req, HttpServletRequest http, HttpServletResponse res) {
        HttpSession s = http.getSession();
        s.removeAttribute(PENDING);
        AdminAuthService.Pending[] out = new AdminAuthService.Pending[1];
        return reply(auth.login(req.adminId(), req.password(), ClientInfo.ip(http), out), out[0], http, res);
    }

    @PostMapping("/otp")
    public ResponseEntity<?> otp(@Valid @RequestBody OtpRequest req, HttpServletRequest http, HttpServletResponse res) {
        AdminAuthService.Pending[] out = new AdminAuthService.Pending[1];
        return reply(auth.verifyOtp(pending(http), req.code(), ClientInfo.ip(http), out), out[0], http, res);
    }

    /** credential: 브라우저 PublicKeyCredential.toJSON()을 글자로 */
    public record PasskeyRequest(@NotBlank(message = "패스키 응답이 없습니다.") @Size(max = 20000, message = "패스키 응답이 너무 깁니다.") String credential) {
    }

    /** 패스키 로그인 ①: 기기에 물어볼 문제 (비밀번호를 맞힌 세션에만) */
    @PostMapping("/passkey/options")
    public ResponseEntity<?> passkeyOptions(HttpServletRequest http) {
        Map<String, Object> o = auth.passkeyLoginOptions(pending(http), http.getSession());
        return o != null ? ResponseEntity.ok(o)
                : ResponseEntity.status(HttpStatus.UNAUTHORIZED).body(new ApiError("ADMIN_LOGIN_EXPIRED", null, "로그인을 처음부터 다시 해 주세요."));
    }

    /** 패스키 로그인 ②: 기기 서명 확인 → 로그인 */
    @PostMapping("/passkey")
    public ResponseEntity<?> passkey(@Valid @RequestBody PasskeyRequest req, HttpServletRequest http, HttpServletResponse res) {
        AdminAuthService.Pending[] out = new AdminAuthService.Pending[1];
        return reply(auth.verifyPasskey(pending(http), http.getSession(), req.credential(), ClientInfo.ip(http), out), out[0], http, res);
    }

    public record RecoveryRequest(@NotBlank(message = "복구 코드를 입력해 주세요.") @Size(max = 60, message = "복구 코드가 너무 깁니다.") String code) {
    }

    /** 인증 앱을 못 쓸 때: 6자리 대신 복구 코드 → 새 인증 앱 등록 단계로 */
    @PostMapping("/recovery")
    public ResponseEntity<?> recovery(@Valid @RequestBody RecoveryRequest req, HttpServletRequest http, HttpServletResponse res) {
        AdminAuthService.Pending[] out = new AdminAuthService.Pending[1];
        return reply(auth.useRecoveryCode(pending(http), req.code(), ClientInfo.ip(http), out), out[0], http, res);
    }

    /** 내 복구 코드를 만든 때 (없으면 null). 코드 자체는 다시 못 봄 */
    @GetMapping("/recovery-code")
    public Map<String, Object> recoveryCode(@AuthenticationPrincipal LoginAdmin a) {
        Map<String, Object> body = new java.util.HashMap<>();
        body.put("createdAt", admins.recoveryCodeAt(a.adminId()));
        return body;
    }

    @StepUp
    @PostMapping("/recovery-code")
    public Map<String, String> newRecoveryCode(@AuthenticationPrincipal LoginAdmin a, HttpServletRequest http) {
        return Map.of("code", auth.newRecoveryCode(a, ClientInfo.ip(http)));
    }

    /** 임시 비밀번호로 들어온 관리자가 새 비밀번호를 정함 (로그인 마지막 단계) */
    @PostMapping("/password")
    public ResponseEntity<?> password(@Valid @RequestBody PasswordRequest req, HttpServletRequest http, HttpServletResponse res) {
        return reply(auth.changeTempPassword(pending(http), req.password(), ClientInfo.ip(http)), null, http, res);
    }

    /** 로그인한 관리자가 자기 비밀번호를 바꿈 (다른 곳의 로그인은 끊김) */
    @PostMapping("/my-password")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void myPassword(@AuthenticationPrincipal LoginAdmin a, @Valid @RequestBody ChangeRequest req, HttpServletRequest http, HttpServletResponse res) {
        String stamp = auth.changeOwnPassword(a, req.current(), req.password(), ClientInfo.ip(http));
        signIn(new LoginAdmin(a.adminId(), a.adminName(), a.menus(), stamp), http, res, false);
    }

    @PostMapping("/logout")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void logout(@AuthenticationPrincipal LoginAdmin a, HttpServletRequest http, HttpServletResponse res) {
        if (a != null) auth.logout(a.adminId(), ClientInfo.ip(http));
        new SecurityContextLogoutHandler().logout(http, res, holder.getContext().getAuthentication());
    }

    /** 로그인 화면이 처음 물어보는 용도: 로그인 전이면 401 대신 {admin: null} (브라우저 콘솔에 빨간 줄이 안 남게) */
    @GetMapping("/session")
    public Map<String, Object> session(@AuthenticationPrincipal LoginAdmin a) {
        Map<String, Object> body = new java.util.HashMap<>();
        body.put("admin", a);
        return body;
    }

    @GetMapping("/me")
    public LoginAdmin me(@AuthenticationPrincipal LoginAdmin a) {
        return a;
    }

    // ── 위험 작업 전 다시 인증 (@StepUp, 2026-12-22)

    /** 지금 다시 인증된 상태인지 (until: 이때까지 안 물음, 없으면 null). 로컬 개발은 지금 6자리(devCode)도 */
    /** 내 낯선 곳 로그인 (최근 7일): 본인이 아니면 바로 비밀번호를 바꾸고 다른 관리자에게 인증 앱 초기화를 부탁하라고 화면 위에 안내 */
    @GetMapping("/new-place-logins")
    public List<AdminMapper.NewPlaceLogin> newPlaceLogins(@AuthenticationPrincipal LoginAdmin a) {
        return admins.newPlaceLogins(a.adminId(), 24 * 7);
    }

    @GetMapping("/step-up")
    public Map<String, Object> stepUpState(@AuthenticationPrincipal LoginAdmin a, HttpServletRequest http) {
        Map<String, Object> body = new java.util.HashMap<>();
        body.put("until", stepUp.until(http.getSession(false), a.adminId()));
        body.put("passkey", passkeys.has(a.adminId()));   // true면 6자리가 아니라 패스키로 다시 인증
        String dev = auth.devCodeFor(a.adminId());
        if (dev != null) body.put("devCode", dev);
        return body;
    }

    /** 인증 앱 6자리를 다시 넣음 → 세션에 표시. 틀리면 400 (로그인과 같은 실패 횟수, 다 틀리면 잠금 → 401) */
    @PostMapping("/step-up")
    public ResponseEntity<?> stepUpVerify(@AuthenticationPrincipal LoginAdmin a, @Valid @RequestBody OtpRequest req, HttpServletRequest http) {
        return stepUpReply(a, auth.stepUp(a, req.code(), ClientInfo.ip(http)), http);
    }

    @PostMapping("/step-up/passkey/options")
    public Map<String, Object> stepUpPasskeyOptions(@AuthenticationPrincipal LoginAdmin a, HttpServletRequest http) {
        return passkeys.requestOptions(http.getSession(), com.shop.admin.passkey.PasskeyService.Purpose.STEP_UP, a.adminId());
    }

    @PostMapping("/step-up/passkey")
    public ResponseEntity<?> stepUpPasskey(@AuthenticationPrincipal LoginAdmin a, @Valid @RequestBody PasskeyRequest req, HttpServletRequest http) {
        return stepUpReply(a, auth.stepUpPasskey(a, http.getSession(), req.credential(), ClientInfo.ip(http)), http);
    }

    private ResponseEntity<?> stepUpReply(LoginAdmin a, AdminAuthService.Failure f, HttpServletRequest http) {
        if (f != null) {
            HttpStatus st = f.code().equals("ADMIN_LOCKED") || f.code().equals("ADMIN_INACTIVE") ? HttpStatus.UNAUTHORIZED : HttpStatus.BAD_REQUEST;
            return ResponseEntity.status(st).body(new ApiError(f.code(), null, f.message()));
        }
        HttpSession s = http.getSession();
        stepUp.mark(s, a.adminId());
        return ResponseEntity.ok(Map.of("until", stepUp.until(s, a.adminId())));
    }

    private AdminAuthService.Pending pending(HttpServletRequest http) {
        HttpSession s = http.getSession(false);
        return s == null ? null : (AdminAuthService.Pending) s.getAttribute(PENDING);
    }

    private ResponseEntity<?> reply(AdminAuthService.Result r, AdminAuthService.Pending next, HttpServletRequest http, HttpServletResponse res) {
        HttpSession s = http.getSession();
        switch (r) {
            case AdminAuthService.Failure f -> {
                if (f.code().equals("ADMIN_LOCKED") || f.code().equals("ADMIN_INACTIVE") || f.code().equals("ADMIN_LOGIN_EXPIRED")) s.removeAttribute(PENDING);
                return ResponseEntity.status(HttpStatus.UNAUTHORIZED).body(new ApiError(f.code(), null, f.message()));
            }
            case AdminAuthService.Next n -> {
                s.setAttribute(PENDING, next);
                return ResponseEntity.ok(n);
            }
            case AdminAuthService.Success ok -> {
                s.removeAttribute(PENDING);
                signIn(ok.admin(), http, res, true);
                return ResponseEntity.ok(Map.of("step", "DONE", "admin", ok.admin()));
            }
        }
    }

    private void signIn(LoginAdmin a, HttpServletRequest http, HttpServletResponse res, boolean newSessionId) {
        if (newSessionId) {
            http.changeSessionId();
            com.shop.config.SessionLifetimeFilter.markLogin(http.getSession());
        }
        SecurityContext ctx = holder.createEmptyContext();
        ctx.setAuthentication(UsernamePasswordAuthenticationToken.authenticated(a, null, AuthorityUtils.createAuthorityList("ROLE_ADMIN")));
        holder.setContext(ctx);
        contextRepository.saveContext(ctx, http, res);
    }
}

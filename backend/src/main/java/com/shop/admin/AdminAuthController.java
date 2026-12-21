package com.shop.admin;

import com.shop.common.ApiError;
import com.shop.common.ClientInfo;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import jakarta.servlet.http.HttpSession;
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
import org.springframework.web.bind.annotation.*;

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

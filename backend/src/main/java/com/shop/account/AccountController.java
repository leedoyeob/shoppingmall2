package com.shop.account;

import com.shop.auth.LoginMember;
import com.shop.auth.SessionLogin;
import com.shop.common.ClientInfo;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import jakarta.validation.Valid;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.security.web.authentication.logout.SecurityContextLogoutHandler;
import org.springframework.web.bind.annotation.*;

import java.util.HashMap;
import java.util.List;
import java.util.Map;

/** 계정 찾기 (/api/account, 로그인 없이) · 내 정보·비밀번호·탈퇴 (/api/mypage, 로그인) */
@RestController
@RequiredArgsConstructor
public class AccountController {

    private final AccountService accountService;
    private final ProfileService profiles;
    private final SessionLogin sessionLogin;

    private static final String PW_SIZE = "비밀번호는 8~64자입니다.";
    private static final String PW_MIX = "비밀번호에 영문과 숫자를 모두 넣어 주세요.";

    public record FindIdSend(@NotBlank(message = "이름을 입력해 주세요.") String memberName,
                             @NotBlank(message = "휴대폰 번호를 입력해 주세요.") String phone) {
    }

    public record FindIdVerify(@NotBlank(message = "이름을 입력해 주세요.") String memberName,
                               @NotBlank(message = "휴대폰 번호를 입력해 주세요.") String phone,
                               @NotBlank(message = "인증번호를 입력해 주세요.") String code) {
    }

    public record ResetSend(@NotBlank(message = "아이디를 입력해 주세요.") String loginId,
                            @NotBlank(message = "휴대폰 번호를 입력해 주세요.") String phone) {
    }

    public record ResetVerify(@NotBlank(message = "아이디를 입력해 주세요.") String loginId,
                              @NotBlank(message = "휴대폰 번호를 입력해 주세요.") String phone,
                              @NotBlank(message = "인증번호를 입력해 주세요.") String code) {
    }

    public record ResetPassword(@NotBlank(message = "재설정 정보가 없습니다. 처음부터 다시 해 주세요.") String resetToken,
                                @NotBlank(message = "새 비밀번호를 입력해 주세요.") @Size(min = 8, max = 64, message = PW_SIZE)
                                @Pattern(regexp = "(?=.*[A-Za-z])(?=.*\\d).*", message = PW_MIX) String password) {
    }

    public record PhoneSend(@NotBlank(message = "휴대폰 번호를 입력해 주세요.") String phone) {
    }

    public record PhoneChange(@NotBlank(message = "휴대폰 번호를 입력해 주세요.") String phone,
                              @NotBlank(message = "인증번호를 입력해 주세요.") String code) {
    }

    public record PasswordChange(@NotBlank(message = "지금 비밀번호를 입력해 주세요.") String currentPassword,
                                 @NotBlank(message = "새 비밀번호를 입력해 주세요.") @Size(min = 8, max = 64, message = PW_SIZE)
                                 @Pattern(regexp = "(?=.*[A-Za-z])(?=.*\\d).*", message = PW_MIX) String newPassword) {
    }

    public record Withdraw(String password,   // 소셜 가입 회원은 비밀번호가 없음 (ProfileService.withdraw)
                           @Size(max = 200, message = "탈퇴 이유는 200자까지입니다.") String reason) {
    }

    private static Map<String, Object> sent(String devCode) {
        Map<String, Object> body = new HashMap<>();
        body.put("sent", true);
        if (devCode != null) body.put("devCode", devCode);   // 개발 프로필에서만
        return body;
    }

    // ── 로그인 전: 아이디·비밀번호 찾기 ──

    @PostMapping("/api/account/find-id/send")
    public Map<String, Object> sendFindId(@Valid @RequestBody FindIdSend req, HttpServletRequest http) {
        return sent(accountService.sendFindId(http.getSession(), req.memberName(), req.phone()));
    }

    @PostMapping("/api/account/find-id")
    public Map<String, List<AccountMapper.FoundId>> findId(@Valid @RequestBody FindIdVerify req, HttpServletRequest http) {
        return Map.of("accounts", accountService.findId(http.getSession(), req.memberName(), req.phone(), req.code()));
    }

    @PostMapping("/api/account/password/send")
    public Map<String, Object> sendReset(@Valid @RequestBody ResetSend req, HttpServletRequest http) {
        return sent(accountService.sendReset(http.getSession(), req.loginId(), req.phone()));
    }

    @PostMapping("/api/account/password/verify")
    public Map<String, Object> verifyReset(@Valid @RequestBody ResetVerify req, HttpServletRequest http) {
        String token = accountService.verifyReset(http.getSession(), req.loginId(), req.phone(), req.code());
        return Map.of("resetToken", token, "minutes", AccountService.RESET_MINUTES);
    }

    @PostMapping("/api/account/password/reset")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void reset(@Valid @RequestBody ResetPassword req, HttpServletRequest http) {
        accountService.resetPassword(req.resetToken(), req.password(), ClientInfo.ip(http));
    }

    // ── 마이페이지: 내 정보 ──

    @GetMapping("/api/mypage/profile")
    public AccountMapper.Profile profile(@AuthenticationPrincipal LoginMember m) {
        return profiles.profile(m.memberId());
    }

    @PutMapping("/api/mypage/profile")
    public AccountMapper.Profile update(@AuthenticationPrincipal LoginMember m, @Valid @RequestBody ProfileForm req, HttpServletRequest http) {
        return profiles.update(m.memberId(), req, ClientInfo.ip(http));
    }

    @PostMapping("/api/mypage/phone/send")
    public Map<String, Object> sendPhone(@AuthenticationPrincipal LoginMember m, @Valid @RequestBody PhoneSend req, HttpServletRequest http) {
        return sent(profiles.sendPhone(http.getSession(), m.memberId(), req.phone()));
    }

    @PostMapping("/api/mypage/phone")
    public AccountMapper.Profile changePhone(@AuthenticationPrincipal LoginMember m, @Valid @RequestBody PhoneChange req, HttpServletRequest http) {
        return profiles.changePhone(http.getSession(), m.memberId(), req.phone(), req.code(), ClientInfo.ip(http));
    }

    @PutMapping("/api/mypage/password")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void changePassword(@AuthenticationPrincipal LoginMember m, @Valid @RequestBody PasswordChange req,
                               HttpServletRequest http, HttpServletResponse res) {
        profiles.changePassword(m.memberId(), req.currentPassword(), req.newPassword(), ClientInfo.ip(http));
        // 다른 기기의 로그인은 끊기고(MemberSessionGuard) 이 기기는 새 stamp로 계속
        String stamp = LoginMember.stampOf(profiles.profile(m.memberId()).passwordChangedAt());
        sessionLogin.save(new LoginMember(m.memberId(), m.loginId(), m.memberName(), stamp), http, res);
    }

    // ── 마이페이지: 탈퇴 ──

    @GetMapping("/api/mypage/withdraw")
    public ProfileService.WithdrawInfo withdrawInfo(@AuthenticationPrincipal LoginMember m) {
        return profiles.withdrawInfo(m.memberId());
    }

    /** 탈퇴하면 바로 로그아웃 */
    @PostMapping("/api/mypage/withdraw")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void withdraw(@AuthenticationPrincipal LoginMember m, @Valid @RequestBody Withdraw req,
                         HttpServletRequest http, HttpServletResponse res) {
        profiles.withdraw(m.memberId(), req.password(), req.reason(), com.shop.auth.social.SocialService.recentlyAuthenticated(http.getSession(false)));
        new SecurityContextLogoutHandler().logout(http, res, SecurityContextHolder.getContext().getAuthentication());
    }
}

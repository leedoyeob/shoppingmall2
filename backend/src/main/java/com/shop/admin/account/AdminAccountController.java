package com.shop.admin.account;

import com.shop.admin.StepUp;
import com.shop.admin.LoginAdmin;
import com.shop.common.ClientInfo;
import jakarta.servlet.http.HttpServletRequest;
import lombok.RequiredArgsConstructor;
import org.springframework.format.annotation.DateTimeFormat;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

import java.time.LocalDate;
import java.util.Map;

/** 관리자 '관리자' 메뉴: 계정 목록·만들기·고치기 · 권한 · 상태 · 비밀번호·인증 앱 초기화 · 작업 기록 */
@RestController
@RequestMapping("/api/admin")
@RequiredArgsConstructor
public class AdminAccountController {

    private final AdminAccountService service;
    private final com.shop.admin.audit.AuditSealer sealer;

    @GetMapping("/admins")
    public AdminAccountService.ListView list(@AuthenticationPrincipal LoginAdmin a) {
        return service.list(a);
    }

    @StepUp
    @PostMapping("/admins")
    @ResponseStatus(HttpStatus.CREATED)
    public Map<String, String> create(@AuthenticationPrincipal LoginAdmin a, @RequestBody AdminAccountService.NewAccount b, HttpServletRequest http) {
        return Map.of("adminId", service.create(a, b, ClientInfo.ip(http)));
    }

    @PutMapping("/admins/{id}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void profile(@AuthenticationPrincipal LoginAdmin a, @PathVariable String id, @RequestBody AdminAccountService.Profile b, HttpServletRequest http) {
        service.updateProfile(a, id, b, ClientInfo.ip(http));
    }

    public record MenusBody(Map<String, String> menus, String reason) {
    }

    @StepUp
    @PutMapping("/admins/{id}/menus")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void menus(@AuthenticationPrincipal LoginAdmin a, @PathVariable String id, @RequestBody MenusBody b, HttpServletRequest http) {
        service.setMenus(a, id, b.menus(), b.reason(), ClientInfo.ip(http));
    }

    public record StatusBody(String status, String reason) {
    }

    @StepUp
    @PostMapping("/admins/{id}/status")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void status(@AuthenticationPrincipal LoginAdmin a, @PathVariable String id, @RequestBody StatusBody b, HttpServletRequest http) {
        service.setStatus(a, id, b.status(), b.reason(), ClientInfo.ip(http));
    }

    public record ResetPasswordBody(String password, String reason) {
    }

    @StepUp
    @PostMapping("/admins/{id}/reset-password")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void resetPassword(@AuthenticationPrincipal LoginAdmin a, @PathVariable String id, @RequestBody ResetPasswordBody b, HttpServletRequest http) {
        service.resetPassword(a, id, b.password(), b.reason(), ClientInfo.ip(http));
    }

    public record ReasonBody(String reason) {
    }

    @StepUp
    @PostMapping("/admins/{id}/reset-otp")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void resetOtp(@AuthenticationPrincipal LoginAdmin a, @PathVariable String id, @RequestBody ReasonBody b, HttpServletRequest http) {
        service.resetOtp(a, id, b.reason(), ClientInfo.ip(http));
    }

    /** 작업 기록이 고쳐지거나 지워지지 않았는지: 마지막 확인 결과 (서버를 막 켰으면 null) */
    @GetMapping("/logs/integrity")
    public Map<String, Object> integrity(@AuthenticationPrincipal LoginAdmin a) {
        a.requireView("관리자");
        Map<String, Object> body = new java.util.HashMap<>();
        body.put("report", sealer.last());
        return body;
    }

    /** 지금 처음부터 끝까지 다시 확인 */
    @PostMapping("/logs/integrity")
    public Map<String, Object> checkIntegrity(@AuthenticationPrincipal LoginAdmin a) {
        a.requireView("관리자");
        return Map.of("report", sealer.verify());
    }

    @GetMapping("/logs")
    public AdminAccountService.LogPage logs(@AuthenticationPrincipal LoginAdmin a,
                                            @RequestParam(required = false) String adminId, @RequestParam(required = false) String targetAdminId,
                                            @RequestParam(required = false) String type, @RequestParam(required = false) String menu,
                                            @RequestParam(required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate from,
                                            @RequestParam(required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate to,
                                            @RequestParam(required = false) String q, @RequestParam(defaultValue = "1") int page,
                                            HttpServletRequest http) {
        return service.logs(a, new AdminAccountMapper.LogFilter(adminId, targetAdminId, type, menu, from, to, q), page, ClientInfo.ip(http));
    }
}

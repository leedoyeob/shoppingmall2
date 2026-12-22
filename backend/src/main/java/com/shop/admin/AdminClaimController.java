package com.shop.admin;

import com.shop.common.ClientInfo;
import jakarta.servlet.http.HttpServletRequest;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

import java.util.Map;

/** 관리자 반품·교환 처리 (AdminReturnService). 회수·재발송 상자의 운송장·보냄·도착은 /api/admin/boxes/{id}/... (출고 상자와 같음) */
@RestController
@RequestMapping("/api/admin/claims")
@RequiredArgsConstructor
public class AdminClaimController {

    private final AdminReturnService service;

    @PostMapping("/{id}/approve")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void approve(@AuthenticationPrincipal LoginAdmin a, @PathVariable long id, HttpServletRequest http) {
        service.approve(a, id, ClientInfo.ip(http));
    }

    public record RejectBody(String reason) {
    }

    @PostMapping("/{id}/reject")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void reject(@AuthenticationPrincipal LoginAdmin a, @PathVariable long id, @RequestBody RejectBody body, HttpServletRequest http) {
        service.reject(a, id, body.reason(), ClientInfo.ip(http));
    }

    @PostMapping("/{id}/pickup")
    @ResponseStatus(HttpStatus.CREATED)
    public Map<String, Long> pickup(@AuthenticationPrincipal LoginAdmin a, @PathVariable long id, HttpServletRequest http) {
        return Map.of("dispatchId", service.createPickup(a, id, ClientInfo.ip(http)));
    }

    @PostMapping("/{id}/inspect")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void inspect(@AuthenticationPrincipal LoginAdmin a, @PathVariable long id, @RequestBody AdminReturnService.Inspect body,
                        HttpServletRequest http) {
        service.inspect(a, id, body, ClientInfo.ip(http));
    }

    @PostMapping("/{id}/resend")
    @ResponseStatus(HttpStatus.CREATED)
    public Map<String, Long> resend(@AuthenticationPrincipal LoginAdmin a, @PathVariable long id, HttpServletRequest http) {
        return Map.of("dispatchId", service.createResend(a, id, ClientInfo.ip(http)));
    }

    @StepUp
    @PostMapping("/{id}/complete")
    public AdminReturnService.CompleteResult complete(@AuthenticationPrincipal LoginAdmin a, @PathVariable long id, HttpServletRequest http) {
        return service.complete(a, id, ClientInfo.ip(http));
    }
}

package com.shop.admin.delivery;

import com.shop.admin.LoginAdmin;
import com.shop.common.ClientInfo;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.validation.Valid;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

import java.time.LocalDateTime;
import java.util.Map;

/** 관리자 '배송' 메뉴 → 배송 문제 (분실·파손·수취인 부재 등 접수 → 처리 기록 → 해결/취소) */
@RestController
@RequestMapping("/api/admin/delivery-problems")
@RequiredArgsConstructor
public class AdminDeliveryProblemController {

    private final DeliveryProblemService service;

    @GetMapping("/types")
    public DeliveryProblemService.Types types(@AuthenticationPrincipal LoginAdmin a) {
        return service.types(a);
    }

    /** status: open(기본, 접수·처리중·보류) · 빈 값(전체) · 접수 · 처리중 · 보류 · 해결 · 취소. q: 주문번호나 운송장번호 */
    @GetMapping
    public DeliveryProblemService.ListView list(@AuthenticationPrincipal LoginAdmin a, @RequestParam(required = false) String status,
                                                @RequestParam(required = false) String q, HttpServletRequest http) {
        return service.list(a, status, q, ClientInfo.ip(http));
    }

    @GetMapping("/{id}")
    public DeliveryProblemService.Detail detail(@AuthenticationPrincipal LoginAdmin a, @PathVariable long id) {
        return service.detail(a, id);
    }

    public record CreateBody(long dispatchId, Long dispatchItemId, @NotBlank(message = "문제 종류를 골라 주세요.") String typeCode,
                             @Size(max = 500, message = "문제 내용은 500자까지 적을 수 있어요.") String detail, LocalDateTime occurredAt) {
    }

    @PostMapping
    @ResponseStatus(HttpStatus.CREATED)
    public Map<String, Long> create(@AuthenticationPrincipal LoginAdmin a, @Valid @RequestBody CreateBody b, HttpServletRequest http) {
        return Map.of("problemId", service.create(a, b.dispatchId(), b.dispatchItemId(), b.typeCode(), b.detail(), b.occurredAt(), ClientInfo.ip(http)));
    }

    public record ActBody(String actionType, String content, LocalDateTime nextActionAt) {
    }

    @PostMapping("/{id}/actions")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void act(@AuthenticationPrincipal LoginAdmin a, @PathVariable long id, @RequestBody ActBody b, HttpServletRequest http) {
        service.act(a, id, b.actionType(), b.content(), b.nextActionAt(), ClientInfo.ip(http));
    }

    public record ResolveBody(String resolutionType, String responsible, String note) {
    }

    @PostMapping("/{id}/resolve")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void resolve(@AuthenticationPrincipal LoginAdmin a, @PathVariable long id, @RequestBody ResolveBody b, HttpServletRequest http) {
        service.resolve(a, id, b.resolutionType(), b.responsible(), b.note(), ClientInfo.ip(http));
    }

    public record CancelBody(String reason) {
    }

    @PostMapping("/{id}/cancel")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void cancel(@AuthenticationPrincipal LoginAdmin a, @PathVariable long id, @RequestBody CancelBody b, HttpServletRequest http) {
        service.cancel(a, id, b.reason(), ClientInfo.ip(http));
    }
}

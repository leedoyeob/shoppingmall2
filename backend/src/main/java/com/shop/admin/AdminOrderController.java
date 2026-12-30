package com.shop.admin;

import com.shop.common.ClientInfo;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.validation.Valid;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotEmpty;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

import java.util.List;
import java.util.Map;

@RestController
@RequestMapping("/api/admin")
@RequiredArgsConstructor
public class AdminOrderController {

    private final AdminOrderService service;

    @GetMapping("/orders")
    public AdminOrderService.Page list(@AuthenticationPrincipal LoginAdmin a, @RequestParam(defaultValue = "전체") String view,
                                       @RequestParam(required = false) String q, @RequestParam(defaultValue = "1") int page,
                                       @RequestParam(required = false) java.time.LocalDate from,
                                       @RequestParam(required = false) java.time.LocalDate to,
                                       @RequestParam(required = false) String by, HttpServletRequest http) {
        return service.list(a, view, q, from, to, by, page, ClientInfo.ip(http));
    }

    @GetMapping("/orders/{orderNo}")
    public AdminOrderService.Detail detail(@AuthenticationPrincipal LoginAdmin a, @PathVariable String orderNo, HttpServletRequest http) {
        return service.detail(a, orderNo, ClientInfo.ip(http));
    }

    public record PickBody(@Min(1) int orderCode, @Min(1) int qty) {
    }

    public record BoxBody(@NotEmpty(message = "상자에 담을 상품을 골라 주세요.") List<@NotNull(message = "빈 항목이 있습니다.") @Valid PickBody> lines) {
    }

    @PostMapping("/orders/{orderNo}/boxes")
    @ResponseStatus(HttpStatus.CREATED)
    public Map<String, Long> createBox(@AuthenticationPrincipal LoginAdmin a, @PathVariable String orderNo, @Valid @RequestBody BoxBody body,
                                       HttpServletRequest http) {
        long id = service.createBox(a, orderNo,
                body.lines().stream().map(l -> new AdminOrderService.Pick(l.orderCode(), l.qty())).toList(), ClientInfo.ip(http));
        return Map.of("dispatchId", id);
    }

    public record TrackingBody(String carrierCode, String trackingNo) {
    }

    @PutMapping("/boxes/{id}/tracking")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void tracking(@AuthenticationPrincipal LoginAdmin a, @PathVariable long id, @RequestBody TrackingBody body, HttpServletRequest http) {
        service.setTracking(a, id, body.carrierCode(), body.trackingNo(), ClientInfo.ip(http));
    }

    @PostMapping("/boxes/{id}/ship")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void ship(@AuthenticationPrincipal LoginAdmin a, @PathVariable long id, HttpServletRequest http) {
        service.ship(a, id, ClientInfo.ip(http));
    }

    @PostMapping("/boxes/{id}/deliver")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void deliver(@AuthenticationPrincipal LoginAdmin a, @PathVariable long id, HttpServletRequest http) {
        service.deliver(a, id, ClientInfo.ip(http));
    }

    @PostMapping("/boxes/{id}/cancel")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void cancelBox(@AuthenticationPrincipal LoginAdmin a, @PathVariable long id, HttpServletRequest http) {
        service.cancelBox(a, id, ClientInfo.ip(http));
    }

    @StepUp
    @PostMapping("/refunds/{id}/retry")
    public AdminOrderService.RetryResult retry(@AuthenticationPrincipal LoginAdmin a, @PathVariable long id, HttpServletRequest http) {
        return service.retryRefund(a, id, ClientInfo.ip(http));
    }

    public record MemoBody(@Size(max = 1000, message = "메모는 1000자까지입니다.") String memo) {
    }

    @PutMapping("/orders/{orderNo}/memo")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void memo(@AuthenticationPrincipal LoginAdmin a, @PathVariable String orderNo, @Valid @RequestBody MemoBody body, HttpServletRequest http) {
        service.updateMemo(a, orderNo, body.memo(), ClientInfo.ip(http));
    }
}

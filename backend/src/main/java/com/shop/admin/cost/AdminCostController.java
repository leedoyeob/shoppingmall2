package com.shop.admin.cost;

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

/** 관리자 '비용관리': 기타비용 목록·합계 · 넣기 · 고치기 · 취소 (지우기 없음) */
@RestController
@RequestMapping("/api/admin/costs")
@RequiredArgsConstructor
public class AdminCostController {

    private final CostService service;

    @GetMapping
    public CostService.ListView list(@AuthenticationPrincipal LoginAdmin a,
                                     @RequestParam(required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate from,
                                     @RequestParam(required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate to,
                                     @RequestParam(required = false) String type, @RequestParam(required = false) String status,
                                     HttpServletRequest http) {
        return service.list(a, from, to, type, status, ClientInfo.ip(http));
    }

    @GetMapping("/{id}")
    public CostService.Detail detail(@AuthenticationPrincipal LoginAdmin a, @PathVariable long id) {
        return service.detail(a, id);
    }

    public record CostBody(LocalDate costDate, String costType, long amount, String memo, String reason) {
    }

    @PostMapping
    @ResponseStatus(HttpStatus.CREATED)
    public Map<String, Long> add(@AuthenticationPrincipal LoginAdmin a, @RequestBody CostBody b, HttpServletRequest http) {
        return Map.of("costId", service.add(a, b.costDate(), b.costType(), b.amount(), b.memo(), ClientInfo.ip(http)));
    }

    @PutMapping("/{id}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void update(@AuthenticationPrincipal LoginAdmin a, @PathVariable long id, @RequestBody CostBody b, HttpServletRequest http) {
        service.update(a, id, b.costDate(), b.costType(), b.amount(), b.memo(), b.reason(), ClientInfo.ip(http));
    }

    public record CancelBody(String reason) {
    }

    @PostMapping("/{id}/cancel")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void cancel(@AuthenticationPrincipal LoginAdmin a, @PathVariable long id, @RequestBody CancelBody b, HttpServletRequest http) {
        service.cancel(a, id, b.reason(), ClientInfo.ip(http));
    }
}

package com.shop.admin.promo;

import com.shop.admin.LoginAdmin;
import com.shop.common.ClientInfo;
import jakarta.servlet.http.HttpServletRequest;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

import java.util.Map;

/** 관리자 '상품' → 프로모션 (특가 · 1+1 · 사은품): 목록 · 만들기 · 고치기(이름·기간·특가·기준·멈춤) */
@RestController
@RequestMapping("/api/admin/promotions")
@RequiredArgsConstructor
public class AdminPromoController {

    private final PromoService service;

    @GetMapping
    public PromoService.ListView list(@AuthenticationPrincipal LoginAdmin a, @RequestParam(required = false) String state) {
        return service.list(a, state);
    }

    @PostMapping
    @ResponseStatus(HttpStatus.CREATED)
    public Map<String, Long> create(@AuthenticationPrincipal LoginAdmin a, @RequestBody PromoService.Input b, HttpServletRequest http) {
        return Map.of("promotionId", service.create(a, b, ClientInfo.ip(http)));
    }

    @PutMapping("/{id}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void update(@AuthenticationPrincipal LoginAdmin a, @PathVariable long id, @RequestBody PromoService.Input b, HttpServletRequest http) {
        service.update(a, id, b, ClientInfo.ip(http));
    }
}

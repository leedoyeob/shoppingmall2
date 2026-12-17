package com.shop.order;

import lombok.RequiredArgsConstructor;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;

import java.util.Map;

/**
 * 결제대행사(PG) 알림 받는 곳 (로그인·CSRF 없이 — 서명으로 진짜인지 봄, SecurityConfig).
 * 본문 그대로 서명을 확인해야 해서 문자열로 받음. 서명이 틀리면 401 (PG웹훅 표에는 '무시'로 남음).
 * 처리에 실패해도 200: 같은 알림을 다시 받아도 결과가 같고, 실패 건은 관리자 화면에서 봄.
 */
@RestController
@RequestMapping("/api/pg")
@RequiredArgsConstructor
public class PgWebhookController {

    private final DepositPayService depositPay;

    @PostMapping(value = "/webhook", consumes = "application/json")
    public ResponseEntity<Map<String, String>> webhook(@RequestBody String body,
                                                       @RequestHeader(value = "X-PG-Signature", required = false) String signature) {
        DepositPayService.Handled h = depositPay.handleWebhook(body, signature);
        int status = h.result() == DepositPayService.WebhookResult.BAD_SIGNATURE ? 401 : 200;
        return ResponseEntity.status(status).body(Map.of("result", h.result().name(), "message", h.message()));
    }
}

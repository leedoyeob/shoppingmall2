package com.shop.demo;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;

import java.util.List;
import java.util.Map;

/**
 * 공개 데모 안내 (demo 프로필에서만 켜짐: shop.demo.enabled=true).
 * 화면이 맨 위 안내 띠와 로그인 화면의 "데모 계정으로 로그인" 버튼을 그릴 때 씀. 꺼져 있으면 {enabled:false}만.
 */
@RestController
public class DemoController {

    @Value("${shop.demo.enabled:false}")
    private boolean enabled;

    @Value("${shop.demo.reset-note:}")
    private String resetNote;

    @Value("${shop.demo.member-login-id:}")
    private String memberLoginId;

    @Value("${shop.demo.member-password:}")
    private String memberPassword;

    @Value("${shop.admin.dev-password:}")
    private String adminPassword;

    @GetMapping("/api/demo")
    public Map<String, Object> demo() {
        if (!enabled) return Map.of("enabled", false);
        return Map.of(
                "enabled", true,
                "resetNote", resetNote,
                "member", Map.of("loginId", memberLoginId, "password", memberPassword),
                "admins", List.of(
                        Map.of("adminId", "admin02", "role", "모든 메뉴"),
                        Map.of("adminId", "admin01", "role", "주문 조회·배송 처리·통계 조회")),
                "adminPassword", adminPassword);
    }
}

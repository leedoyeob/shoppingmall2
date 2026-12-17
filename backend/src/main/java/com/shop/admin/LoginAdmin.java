package com.shop.admin;

import com.fasterxml.jackson.annotation.JsonIgnore;
import com.shop.common.AppException;
import org.springframework.http.HttpStatus;

import java.io.Serializable;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.time.LocalDateTime;
import java.util.HexFormat;
import java.util.LinkedHashMap;
import java.util.Map;

/**
 * 로그인한 관리자 (세션에 저장). menus = 메뉴 → 권한수준 (조회 / 처리).
 * 권한은 요청마다 AdminSessionGuard가 DB에서 다시 읽어 바꿔 넣음 (2026-12-17 전에는 다시 로그인해야 반영됐음).
 * stamp = 비밀번호·인증 앱 등록 상태의 지문: 다른 곳에서 비밀번호나 인증 앱을 초기화하면 달라져 세션이 끊김. 응답 JSON에는 안 나감.
 */
public record LoginAdmin(String adminId, String adminName, Map<String, String> menus, @JsonIgnore String stamp) implements Serializable {

    public static String stampOf(String passwordHash, LocalDateTime otpEnabledAt) {
        try {
            byte[] d = MessageDigest.getInstance("SHA-256").digest((passwordHash + "|" + otpEnabledAt).getBytes(StandardCharsets.UTF_8));
            return HexFormat.of().formatHex(d, 0, 12);
        } catch (NoSuchAlgorithmException e) {
            throw new IllegalStateException(e);
        }
    }

    /** "주문=처리,통계=조회" → 메뉴 → 권한수준 */
    public static Map<String, String> menusOf(String joined) {
        Map<String, String> m = new LinkedHashMap<>();
        if (joined != null && !joined.isBlank()) {
            for (String kv : joined.split(",")) {
                int i = kv.indexOf('=');
                if (i > 0) m.put(kv.substring(0, i), kv.substring(i + 1));
            }
        }
        return Map.copyOf(m);
    }

    public LoginAdmin withMenus(Map<String, String> next) {
        return new LoginAdmin(adminId, adminName, next, stamp);
    }

    /** 이 메뉴를 볼 수 있는지 (처리 권한이 있으면 조회도 됨) */
    public boolean canView(String menu) {
        return menus.containsKey(menu);
    }

    public boolean canDo(String menu) {
        return "처리".equals(menus.get(menu));
    }

    public void requireView(String menu) {
        if (!canView(menu)) throw new AppException(HttpStatus.FORBIDDEN, "ADMIN_MENU", "'" + menu + "' 메뉴를 볼 권한이 없습니다.");
    }

    public void requireDo(String menu) {
        if (!canDo(menu)) throw new AppException(HttpStatus.FORBIDDEN, "ADMIN_MENU", "'" + menu + "' 메뉴에서 처리할 권한이 없습니다 (조회만 가능).");
    }
}

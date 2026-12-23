package com.shop.common;

/** 기록에 남길 때 가리기 (회원이력의 바뀌기 전·후 값) */
public final class Masks {

    private Masks() {
    }

    /** 홍길동 → 홍*동, 홍길 → 홍* */
    public static String name(String s) {
        if (s == null || s.isEmpty()) return s;
        if (s.length() <= 2) return s.charAt(0) + "*";
        return s.charAt(0) + "*".repeat(s.length() - 2) + s.charAt(s.length() - 1);
    }

    /** 010-1234-5678 → 010-****-5678 */
    public static String phone(String s) {
        if (s == null) return null;
        String[] p = s.split("-");
        return p.length == 3 ? p[0] + "-" + "*".repeat(p[1].length()) + "-" + p[2] : "***";
    }

    /** 서울 강남구 테헤란로 1 101호 → 서울 강남구 *** (어느 지역인지까지만) */
    public static String address(String s) {
        if (s == null || s.isBlank()) return s;
        String[] p = s.trim().split("\\s+");
        return p.length < 3 ? p[0] + " ***" : p[0] + " " + p[1] + " ***";
    }

    /** abcdef@shop.com → ab****@shop.com */
    public static String email(String s) {
        if (s == null) return null;
        int at = s.indexOf('@');
        if (at <= 0) return "***";
        String local = s.substring(0, at);
        int keep = Math.min(2, local.length());
        return local.substring(0, keep) + "*".repeat(Math.max(1, local.length() - keep)) + s.substring(at);
    }
}

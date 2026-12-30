package com.shop.common;

import java.util.Arrays;

/** 입력 글자 다루기 */
public final class Texts {
    private Texts() {
    }

    /** 앞뒤 빈칸을 떼고, 비었으면 null */
    public static String trimToNull(String s) {
        return s == null || s.isBlank() ? null : s.trim();
    }

    /** 허락한 값 중 하나인지. null이면 false (List.of(..).contains(null)은 NullPointerException이라 쓰지 않음) */
    public static boolean oneOf(String v, String... allowed) {
        return v != null && Arrays.asList(allowed).contains(v);
    }
}

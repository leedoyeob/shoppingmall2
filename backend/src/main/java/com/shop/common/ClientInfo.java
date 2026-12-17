package com.shop.common;

import jakarta.servlet.http.HttpServletRequest;

/** 요청을 보낸 곳 (주문채널·IP). 프록시 뒤에 두면 server.forward-headers-strategy로 실제 IP를 받게 설정 */
public final class ClientInfo {

    private ClientInfo() {
    }

    /** PC웹 / 모바일웹 (앱은 아직 없음) — 주문.주문채널·장바구니담기기록.담은채널 값 */
    public static String channel(HttpServletRequest req) {
        String ua = req.getHeader("User-Agent");
        return ua != null && ua.contains("Mobi") ? "모바일웹" : "PC웹";
    }

    public static String ip(HttpServletRequest req) {
        return req.getRemoteAddr();
    }
}

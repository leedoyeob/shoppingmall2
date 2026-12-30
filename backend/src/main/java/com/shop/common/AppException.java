package com.shop.common;

import org.springframework.http.HttpStatus;

/** 앱이 판단해서 막는 경우 (DB 규칙이 아닌 것: 로그인 실패, 휴대폰 인증 안 함 등) */
public class AppException extends RuntimeException {
    private final HttpStatus status;
    private final String code;

    public AppException(HttpStatus status, String code, String message) {
        super(message);
        this.status = status;
        this.code = code;
    }

    /** 입력이 잘못됨 → 400 */
    public static AppException bad(String code, String message) {
        return new AppException(HttpStatus.BAD_REQUEST, code, message);
    }

    /** 입력이 잘못됨 → 400, 코드는 VALIDATION */
    public static AppException bad(String message) {
        return bad("VALIDATION", message);
    }

    /** 지금 상태에서는 할 수 없음 → 409 */
    public static AppException conflict(String code, String message) {
        return new AppException(HttpStatus.CONFLICT, code, message);
    }

    public HttpStatus status() { return status; }
    public String code() { return code; }
}

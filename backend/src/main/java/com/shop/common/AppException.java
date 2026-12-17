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

    public HttpStatus status() { return status; }
    public String code() { return code; }
}

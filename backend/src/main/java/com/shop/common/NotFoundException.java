package com.shop.common;

import org.springframework.http.HttpStatus;

/** 찾는 것이 없음 → 404 */
public class NotFoundException extends AppException {
    public NotFoundException(String message) {
        super(HttpStatus.NOT_FOUND, "NOT_FOUND", message);
    }
}

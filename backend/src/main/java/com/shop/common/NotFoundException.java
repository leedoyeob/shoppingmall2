package com.shop.common;

/** 찾는 것이 없음 → 404 */
public class NotFoundException extends RuntimeException {
    public NotFoundException(String message) {
        super(message);
    }
}

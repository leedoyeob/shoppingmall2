package com.shop.auth;

/** 문자 보내기. 업체가 정해지면 구현을 바꿈 (지금은 LoggingSmsSender) */
public interface SmsSender {
    void send(String phone, String text);
}

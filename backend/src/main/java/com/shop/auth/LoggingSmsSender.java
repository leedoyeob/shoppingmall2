package com.shop.auth;

import lombok.extern.slf4j.Slf4j;
import org.springframework.stereotype.Component;

/** 문자 업체가 없어서 로그에만 남김 (번호 가운데는 가림) */
@Slf4j
@Component
public class LoggingSmsSender implements SmsSender {
    @Override
    public void send(String phone, String text) {
        log.info("[문자 대신 로그] {} ← {}", phone.replaceAll("-\\d{3,4}-", "-****-"), text);
    }
}

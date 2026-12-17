package com.shop.notify;

import lombok.extern.slf4j.Slf4j;
import org.springframework.stereotype.Component;

import java.util.UUID;

/**
 * 업체가 없어서 로그에만 남기는 가짜 업체 (번호 가운데는 가림). 시험용 번호 규칙:
 * 끝이 -0000 = 없는 번호(영구 실패), 끝이 -9999 = 업체 응답 시간 초과(일시 실패). 나머지는 접수 → 다음 차례에 성공.
 */
@Slf4j
@Component
public class FakeNotifyClient implements NotifyClient {

    @Override
    public SendResult send(String channel, String phone, String email, String title, String body) {
        if (phone != null && phone.endsWith("-0000")) return SendResult.fail("영구", "없는 번호 (가짜 업체)");
        if (phone != null && phone.endsWith("-9999")) return SendResult.fail("일시", "발송 업체 응답 시간 초과 (가짜 업체)");
        log.info("[알림 대신 로그] {} {} ← {}", channel, phone == null ? email : phone.replaceAll("-\\d{3,4}-", "-****-"), body);
        return SendResult.ok("FAKE-" + UUID.randomUUID());
    }

    @Override
    public SendResult result(String externalId) {
        return SendResult.ok(externalId);
    }
}

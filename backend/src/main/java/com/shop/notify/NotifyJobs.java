package com.shop.notify;

import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;

/** 10초마다 알림 한 차례 (만들기·재시도·보내기·결과). 여러 서버여도 키·SKIP LOCKED로 한 번만 */
@Slf4j
@Component
@RequiredArgsConstructor
public class NotifyJobs {

    private final NotifyService service;

    @Scheduled(fixedDelayString = "${shop.notify.delay-ms:10000}", initialDelayString = "${shop.notify.initial-ms:20000}")
    public void run() {
        try {
            var r = service.runOnce(false);
            if (r.created() + r.accepted() + r.failed() + r.retried() > 0) {
                log.info("알림: 만듦 {} · 접수 {} · 실패 {} · 성공 {} · 재시도 {}", r.created(), r.accepted(), r.failed(), r.succeeded(), r.retried());
            }
        } catch (RuntimeException e) {
            log.error("알림 처리 실패", e);
        }
    }
}

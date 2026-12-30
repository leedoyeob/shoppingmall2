package com.shop.notify;

import com.shop.common.ScheduledJob;
import lombok.RequiredArgsConstructor;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;

/** 10초마다 알림 한 차례 (만들기·재시도·보내기·결과). 여러 서버여도 키·SKIP LOCKED로 한 번만 */
@Component
@RequiredArgsConstructor
public class NotifyJobs extends ScheduledJob {

    private final NotifyService service;

    @Scheduled(fixedDelayString = "${shop.notify.delay-ms:10000}", initialDelayString = "${shop.notify.initial-ms:20000}")
    public void run() {
        step("알림", () -> {
            var r = service.runOnce(false);
            if (r.created() + r.accepted() + r.failed() + r.retried() > 0) {
                log.info("알림: 만듦 {} · 접수 {} · 실패 {} · 성공 {} · 재시도 {}", r.created(), r.accepted(), r.failed(), r.succeeded(), r.retried());
            }
        });
    }
}

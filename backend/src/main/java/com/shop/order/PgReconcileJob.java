package com.shop.order;

import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;

/** 30분마다 PG 대사 (PgReconcileService). 관리자 '결제 > PG 대사'에서 바로 돌릴 수도 있음 */
@Slf4j
@Component
@RequiredArgsConstructor
public class PgReconcileJob {

    private final PgReconcileService service;

    @Scheduled(fixedDelayString = "${shop.pg.reconcile-delay-ms:1800000}", initialDelayString = "${shop.pg.reconcile-initial-ms:300000}")
    public void run() {
        try {
            service.run("SYSTEM");
        } catch (RuntimeException e) {
            log.error("PG 대사 실패", e);
        }
    }
}

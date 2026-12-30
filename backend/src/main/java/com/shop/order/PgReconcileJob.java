package com.shop.order;

import com.shop.common.ScheduledJob;
import lombok.RequiredArgsConstructor;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;

/** 30분마다 PG 대사 (PgReconcileService). 관리자 '결제 > PG 대사'에서 바로 돌릴 수도 있음 */
@Component
@RequiredArgsConstructor
public class PgReconcileJob extends ScheduledJob {

    private final PgReconcileService service;

    @Scheduled(fixedDelayString = "${shop.pg.reconcile-delay-ms:1800000}", initialDelayString = "${shop.pg.reconcile-initial-ms:300000}")
    public void run() {
        step("PG 대사", () -> {
            service.run("SYSTEM");
        });
    }
}

package com.shop.admin.setting;

import com.shop.admin.stats.StatsMapper;
import com.shop.order.DepositMapper;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;
import org.springframework.transaction.support.TransactionTemplate;

/**
 * 자동 작업 (2026-12-17)
 * - 1분마다: 시행일이 된 약관을 시행 (앞 버전은 종료)
 * - 10분마다: 확인 시간이 지난 환불 계좌 1원 인증을 만료로 닫음 (고객이 중간에 그만둔 것, 점검 A2)
 * - 10분마다: 통계가 늦었으면(2시간 넘게 새로 고침 안 됨) 바로 새로 고침 (2026-12-22, 점검 I3).
 *   DB EVENT(EV_REFRESH_STATS, 1시간마다)는 DB가 꺼져 있던 동안 놓친 회차를 다시 돌리지 않음 → 켜고 첫 정각까지 옛 통계가 보이던 것
 * 회원 등급 갱신은 매일 밤 회원 작업(MemberJobs)에서.
 */
@Slf4j
@Component
@RequiredArgsConstructor
public class SettingJobs {

    private final TermsService terms;
    private final DepositMapper deposits;
    private final TransactionTemplate tx;
    private final StatsMapper stats;

    @Scheduled(fixedDelayString = "${shop.setting.stats-delay-ms:600000}", initialDelayString = "${shop.setting.stats-initial-ms:20000}")
    public void refreshStatsIfLate() {
        try {
            StatsMapper.RefreshStatus r = stats.refreshStatus();
            if (r != null && ("Y".equals(r.delayedYn()) || "Y".equals(r.showingOldYn()))) {
                stats.refresh("시스템 늦음 보충");
                log.info("통계가 늦어 새로 고침 (마지막 성공 {})", r.lastSuccessAt());
            }
        } catch (RuntimeException e) {
            log.error("통계 늦음 보충 실패", e);
        }
    }

    @Scheduled(fixedDelayString = "${shop.setting.terms-delay-ms:60000}", initialDelayString = "${shop.setting.terms-initial-ms:30000}")
    public void activateTerms() {
        try {
            int n = terms.activateDue();
            if (n > 0) log.info("약관 시행 {}건", n);
        } catch (RuntimeException e) {
            log.error("약관 시행 실패", e);
        }
    }

    @Scheduled(fixedDelayString = "${shop.order.job-delay-ms:600000}", initialDelayString = "${shop.order.job-initial-ms:60000}")
    public void expireVerifies() {
        try {
            int n = expireVerifiesNow();
            if (n > 0) log.info("계좌 인증 만료 {}건", n);
        } catch (RuntimeException e) {
            log.error("계좌 인증 만료 처리 실패", e);
        }
    }

    public int expireVerifiesNow() {
        int n = 0;
        for (DepositMapper.ExpiredVerify v : deposits.expiredOpenVerifies(500)) {
            Integer done = tx.execute(s -> {
                if (deposits.cancelVerify(v.accountVerifyId(), "만료") != 1) return 0;
                deposits.insertVerifyHistory(v.accountVerifyId(), "만료", v.verifyStatus(), "만료", null, "실패", "EXPIRED", "시스템", null, null);
                return 1;
            });
            n += done == null ? 0 : done;
        }
        return n;
    }
}

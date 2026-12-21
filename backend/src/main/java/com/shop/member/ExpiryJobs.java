package com.shop.member;

import com.shop.admin.AdminMapper;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;
import org.springframework.transaction.support.TransactionTemplate;

/**
 * 기한이 지난 것 정리 (2026-12-21, 10분마다):
 * 1) 회원 쿠폰 만료 — 사용가능인데 만료일시가 지남 → 만료 (쿠폰이력 '만료', 누가 = 시스템)
 * 2) 쿠폰 발급 종료 — 발급중인데 발급끝일시가 지남 → 종료
 * 3) 정지 해제 — 정지 끝일시가 지남 → 정상 (회원기록 '상태변경', 이유 '정지 기간 끝')
 * 조회 화면은 원래도 날짜로 거르지만, 상태 칸과 이력이 실제와 맞도록 바꿔 둠. 한 단계가 실패해도 다음 단계는 함.
 */
@Slf4j
@Component
@RequiredArgsConstructor
public class ExpiryJobs {

    private final ExpiryJobMapper mapper;
    private final AdminMapper admins;
    private final TransactionTemplate tx;

    public record Run(int coupons, int couponIssues, int suspensions) {
    }

    @Scheduled(fixedDelayString = "${shop.order.job-delay-ms:600000}", initialDelayString = "${shop.expiry.job-initial-ms:45000}")
    public void scheduled() {
        Run r = runOnce();
        if (r.coupons() + r.couponIssues() + r.suspensions() > 0) {
            log.info("기한 정리: 쿠폰 만료 {}장, 쿠폰 발급 종료 {}개, 정지 해제 {}명", r.coupons(), r.couponIssues(), r.suspensions());
        }
    }

    public Run runOnce() {
        int coupons = step("쿠폰 만료", mapper::expireMemberCoupons);
        int issues = step("쿠폰 발급 종료", mapper::endCouponIssue);
        int suspensions = step("정지 해제", mapper::releaseSuspensions);
        return new Run(coupons, issues, suspensions);
    }

    /** 한 트랜잭션: 처리자 칸(@admin_id)을 비워 이력의 '누가'가 시스템이 되게 */
    private int step(String name, java.util.function.IntSupplier work) {
        try {
            Integer n = tx.execute(s -> {
                admins.clearActor();
                return work.getAsInt();
            });
            return n == null ? 0 : n;
        } catch (RuntimeException e) {
            log.error("기한 정리 실패: {}", name, e);
            return 0;
        }
    }
}

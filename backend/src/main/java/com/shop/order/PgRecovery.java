package com.shop.order;

import com.shop.common.AppException;
import com.shop.common.ScheduledJob;
import lombok.RequiredArgsConstructor;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;
import org.springframework.transaction.support.TransactionTemplate;

import java.util.Optional;

/**
 * 결과를 모르는 채 멈춘 결제·환불을 결제사에 물어 정리 (1분마다, shop.pg.recover-after-seconds 지난 것만).
 * 생기는 때: 결제사 응답이 끊김, 결제사가 승인한 뒤 우리 서버가 꺼짐, 돌려준 뒤 DB 기록이 안 됨.
 *  - 승인요청: 승인돼 있으면 결제완료까지 마저 처리 / 없으면 실패(다시 결제할 수 있게 풀림)
 *  - 환불 요청: 취소돼 있으면 완료로 기록 / 없으면 같은 번호로 다시 요청 (결제사가 같은 번호는 한 번만 처리)
 * 결제사에 물어볼 수 없으면 그대로 두고 다음 차례에. 10분 넘게 남으면 관리자 경보 '결제승인응답없음'
 */
@Component
@RequiredArgsConstructor
public class PgRecovery extends ScheduledJob {

    private final PgRecoveryMapper mapper;
    private final PgClient pg;
    private final PgApprovals approvals;
    private final PaymentService payments;
    private final ClaimFeeService fees;
    private final RefundRunner refunds;
    private final CancelService cancels;
    private final TransactionTemplate tx;

    /** 결제사 응답 제한 시간(1분 이하로)보다 길어야 함: 아직 처리 중인 요청을 건드리지 않게 */
    @Value("${shop.pg.recover-after-seconds:180}")
    private int afterSeconds;

    public record Run(int approved, int failed, int refunded, int waiting) {
    }

    @Scheduled(fixedDelayString = "${shop.pg.recover-delay-ms:60000}", initialDelayString = "${shop.pg.recover-initial-ms:30000}")
    public void scheduled() {
        step("결제 결과 확인", () -> runOnce(afterSeconds));
    }

    public synchronized Run runOnce(int olderThanSeconds) {
        int approved = 0, failed = 0, refunded = 0, waiting = 0;
        for (PgRecoveryMapper.StuckApproval d : mapper.stuckApprovals(pg.provider(), olderThanSeconds)) {
            Boolean r = one("결제 결과 확인 " + d.paymentDetailId(), () -> settle(d));
            if (r == null) waiting++;
            else if (r) approved++;
            else failed++;
        }
        for (PgRecoveryMapper.StuckRefund c : mapper.stuckRefunds(pg.provider(), olderThanSeconds)) {
            Boolean r = one("환불 결과 확인 " + c.paymentCancelId(), () -> settle(c));
            if (Boolean.TRUE.equals(r)) refunded++;
            else waiting++;
        }
        Run run = new Run(approved, failed, refunded, waiting);
        if (approved + failed + refunded + waiting > 0) log.warn("결제 결과 확인: {}", run);
        return run;
    }

    /** true 승인으로 마침 · false 결제 안 됨 (실패로) */
    private Boolean settle(PgRecoveryMapper.StuckApproval d) {
        Optional<PgClient.Approval> found = pg.findApproval(d.requestKey());
        if (found.isEmpty()) {
            approvals.fail(d.paymentDetailId(), "시간초과", "결제사에 승인된 거래가 없음 (응답 없음 뒤 조회)", null, null);
            return false;
        }
        PgClient.Approval ok = found.get();
        if (!approvals.sameAmount(d.paymentDetailId(), d.requestKey(), d.payAmount(), ok)) return false;
        try {
            if (d.claimId() == null) payments.finish(d.orderNo(), d.paymentDetailId(), d.requestKey(), ok);
            else fees.finish(d.orderNo(), d.claimId(), d.paymentDetailId(), ok, "SYSTEM");
            return true;
        } catch (AppException e) {   // 그새 품절 등 → finish가 돈을 돌려주고 실패로 적음
            log.warn("늦게 확인한 승인을 돌려줌 order={} {}", d.orderNo(), e.getMessage());
            return false;
        }
    }

    private Boolean settle(PgRecoveryMapper.StuckRefund c) {
        Optional<String> done = pg.findCancel(c.requestKey(), c.pgTid());
        boolean ok;
        if (done.isPresent()) {
            ok = refunds.recordDone(c.paymentCancelId(), done.get());
        } else if (DepositPayService.METHODS.contains(c.payMethod())) {
            return null;   // 환불 계좌를 기다리는 중일 수 있음
        } else {
            ok = refunds.pgCancel(c.paymentCancelId(), c.pgTid(), c.amount(), "환불 다시 확인") == RefundRunner.Outcome.DONE;
        }
        tx.executeWithoutResult(st -> cancels.syncPayStatus(c.orderNo()));
        return ok;
    }

    /** 한 건이 안 돼도 다음 건은 계속. 결제사에 못 물어봤으면 null */
    private Boolean one(String name, java.util.function.Supplier<Boolean> work) {
        try {
            return work.get();
        } catch (RuntimeException e) {
            log.error("{} 못 함 → 다음 차례에", name, e);
            return null;
        }
    }
}

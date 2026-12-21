package com.shop.order;

import com.shop.common.DbRuleError;
import com.shop.common.AppException;
import com.shop.common.NotFoundException;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.support.TransactionSynchronization;
import org.springframework.transaction.support.TransactionSynchronizationManager;
import org.springframework.transaction.support.TransactionTemplate;

import java.util.ArrayList;
import java.util.List;
import java.util.UUID;

/**
 * 반품·교환 배송비 따로 결제 (신청 때 내는 방법 '별도결제'). 신청 줄마다 (배송비가 줄마다 붙음 — ReturnCalc).
 * 결제: 주문 결제와 같은 순서 — ① 결제상세 승인요청 커밋 → ② PG 승인(트랜잭션 밖) → ③ 승인/실패 기록.
 * 돌려줌: 신청이 철회·거절되거나 검수로 판매자 잘못이 되면 낸 배송비를 카드 승인취소 (refund → 커밋 뒤 PG).
 * 관리자는 낸 뒤에만 승인할 수 있음 (AdminReturnService.approve).
 */
@Slf4j
@Service
@RequiredArgsConstructor
public class ClaimFeeService {

    private final ClaimFeeMapper fees;
    private final ClaimMapper claims;
    private final OrderMapper orders;
    private final PgClient pg;
    private final TransactionTemplate tx;

    public record FeeResult(long claimId, long fee, long paid, String message) {
    }

    public FeeResult pay(Owner owner, String orderNo, long claimId, PaymentService.PayRequest req, String ip) {
        if (req.easy() && !PaymentService.EASY_PAYS.contains(req.easyPayProvider())) {
            throw new AppException(HttpStatus.BAD_REQUEST, "VALIDATION", "쓸 수 없는 간편결제입니다.");
        }
        if (!req.easy() && (req.cardCompanyCode() == null || req.cardCompanyCode().isBlank())) {
            throw new AppException(HttpStatus.BAD_REQUEST, "VALIDATION", "카드사를 골라 주세요.");
        }
        long[] amount = new long[1];
        // ①
        Long detailId = tx.execute(st -> {
            ClaimFeeMapper.FeeClaim c = mine(owner, orderNo, fees.lockFeeClaim(claimId));
            Long same = fees.findFeeDetailByKey(claimId, req.idempotencyKey());
            if (same != null) return -same;   // 이미 처리한 요청
            if (!"별도결제".equals(c.feeMethod())) throw conflict("FEE_METHOD", "배송비를 따로 결제하는 신청이 아닙니다.");
            if (!List.of("접수", "승인", "회수중").contains(c.claimStatus())) throw conflict("FEE_STATE", "끝난 신청입니다.");
            if (c.pending() > 0) throw conflict("PAY_PENDING", "결제를 확인하고 있습니다. 잠시 뒤 다시 확인해 주세요.");
            if (c.paid() >= c.fee()) return 0L;
            amount[0] = c.fee() - c.paid();
            ClaimFeeMapper.NewFeeDetail d = ClaimFeeMapper.NewFeeDetail.builder().paymentId(c.paymentId()).claimId(claimId)
                    .purpose("교환".equals(c.claimType()) ? "교환배송비" : "반품배송비").idempotencyKey(req.idempotencyKey())
                    .amount(amount[0]).ip(ip).pgProvider(pg.provider()).payMethod(req.easy() ? "간편결제" : "카드")
                    .easyPayProvider(req.easy() ? req.easyPayProvider() : null)
                    .cardCompanyCode(req.easy() ? null : req.cardCompanyCode()).installmentMonths(req.easy() ? 0 : req.installmentMonths()).build();
            fees.insertFeeDetail(d);
            claims.insertHistory(orderNo, c.orderCode(), claimId, "배송비결제", null, "승인요청", "배송비 " + amount[0] + "원 결제 요청", ip);
            return d.getPaymentDetailId();
        });
        if (detailId == null || detailId <= 0) return state(owner, orderNo, claimId, "이미 결제했습니다.");

        // ②
        PgClient.Approval ok;
        try {
            ok = pg.approve(orderNo + "-C" + claimId, amount[0], req.easy() ? null : req.cardCompanyCode(), req.installmentMonths(), req.simulateDecline());
        } catch (PgClient.Declined e) {
            tx.executeWithoutResult(st -> orders.failDetail(detailId, e.failType(), e.getMessage(), e.pgTid(), e.resultCode()));
            throw new AppException(HttpStatus.CONFLICT, "PAY_DECLINED", e.getMessage());
        } catch (RuntimeException e) {
            log.error("배송비 PG 승인 오류 claim={}", claimId, e);
            tx.executeWithoutResult(st -> orders.failDetail(detailId, "PG오류", "결제대행사 응답 오류", null, null));
            throw new AppException(HttpStatus.BAD_GATEWAY, "PAY_PG_ERROR", "결제대행사와 연결하지 못했습니다. 잠시 뒤 다시 시도해 주세요.");
        }
        // ③ 그 사이 신청이 철회·거절됐으면 바로 돌려줌
        boolean back = Boolean.TRUE.equals(tx.execute(st -> {
            ClaimFeeMapper.FeeClaim c = fees.lockFeeClaim(claimId);
            orders.approveDetail(detailId, ok.approvalNo(), ok.pgTid(), ok.maskedCardNo(), ok.cardType(), ok.receiptUrl(), ok.resultCode());
            claims.insertHistory(orderNo, c.orderCode(), claimId, "배송비결제", "승인요청", "승인", "배송비 " + amount[0] + "원 결제", null);
            if (!List.of("접수", "승인", "회수중").contains(c.claimStatus())) {
                refund(claimId, "고객", owner.by(), "신청이 끝나 배송비 결제를 돌려줌");
                return true;
            }
            return false;
        }));
        return state(owner, orderNo, claimId, back ? "신청이 이미 끝나 결제를 바로 취소했습니다." : "배송비를 결제했습니다.");
    }

    private FeeResult state(Owner owner, String orderNo, long claimId, String message) {
        ClaimFeeMapper.FeeClaim c = tx.execute(st -> mine(owner, orderNo, fees.lockFeeClaim(claimId)));
        return new FeeResult(claimId, c.fee(), c.paid(), message);
    }

    /**
     * 낸 배송비를 모두 돌려줌. 부르는 쪽 트랜잭션 안에서: 환불 행(요청)을 넣고, 커밋 뒤 PG 승인취소 → 완료/실패 기록.
     * 낸 것이 없으면 아무것도 안 함. 실패하면 환불 행이 '실패'로 남아 관리자 환불 다시(환불지연)에서 보임
     */
    public long refund(long claimId, String requestedBy, String by, String reason) {
        List<long[]> todo = new ArrayList<>();
        List<String> tids = new ArrayList<>();
        long total = 0;
        for (ClaimFeeMapper.PaidFee p : fees.findPaidFees(claimId)) {
            ClaimFeeMapper.NewFeeRefund r = ClaimFeeMapper.NewFeeRefund.builder().paymentDetailId(p.paymentDetailId())
                    .requestKey("fee-" + UUID.randomUUID()).requestedBy(requestedBy).amount(p.left()).reason(reason).createdBy(by).build();
            fees.insertFeeRefund(r);
            todo.add(new long[]{r.getPaymentCancelId(), p.left()});
            tids.add(p.pgTid());
            total += p.left();
        }
        if (todo.isEmpty()) return 0;
        Runnable run = () -> {
            for (int i = 0; i < todo.size(); i++) {
                long[] t = todo.get(i);
                String tid = tids.get(i);
                try {
                    String cancelTid = pg.cancel(tid, t[1], reason);
                    tx.executeWithoutResult(st -> claims.refundDone(t[0], cancelTid));
                } catch (RuntimeException e) {
                    log.error("배송비 승인취소 실패 claim={} cancelId={}", claimId, t[0], e);
                    tx.executeWithoutResult(st -> claims.refundFailed(t[0], "PG 승인취소 실패: " + DbRuleError.reason(e)));
                }
            }
        };
        if (TransactionSynchronizationManager.isSynchronizationActive()) {
            TransactionSynchronizationManager.registerSynchronization(new TransactionSynchronization() {
                @Override
                public void afterCommit() {
                    run.run();
                }
            });
        } else {
            run.run();
        }
        return total;
    }

    /** 승인 전 확인: 따로 결제하기로 한 배송비를 다 냈는지 */
    public boolean unpaid(long claimId) {
        ClaimFeeMapper.FeeClaim c = fees.lockFeeClaim(claimId);
        return c != null && "별도결제".equals(c.feeMethod()) && c.paid() < c.fee();
    }

    private static ClaimFeeMapper.FeeClaim mine(Owner owner, String orderNo, ClaimFeeMapper.FeeClaim c) {
        if (c == null || !c.orderNo().equals(orderNo) || !owner.owns(c.memberId(), c.guestId())) {
            throw new NotFoundException("신청을 찾을 수 없습니다.");
        }
        return c;
    }

    private static AppException conflict(String code, String msg) {
        return new AppException(HttpStatus.CONFLICT, code, msg);
    }
}

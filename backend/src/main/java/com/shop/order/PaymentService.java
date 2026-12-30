package com.shop.order;

import com.shop.common.StockNotice;
import com.shop.common.AppException;
import com.shop.common.NotFoundException;
import com.shop.config.ShopProperties;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.transaction.support.TransactionTemplate;

import java.util.List;

/**
 * 카드 결제 (가짜 PG)와 결제완료 처리.
 *
 * 순서 (트랜잭션 셋, PG 호출은 트랜잭션 밖):
 *   ① 결제 잠금 → 상태 확인 → 재고·적립금 미리 확인 → 결제상세 '승인요청' 1행 (커밋: PG 응답 전 자동취소·고객취소를 막음)
 *   ② PG 승인
 *   ③ 결제 잠금 → 결제상세 '승인' → 결제완료 처리 complete() (커밋)
 *   ③이 실패하면 ④ 결제상세 '실패'(시스템오류) + PG 승인취소, 재고 부족이면 주문취소(품절취소)
 * complete()는 docs/결제완료_배송생성_트랜잭션.md 1절 그대로: 결제완료 → 재고 차감 → 적립금 사용 → 상품준비중 → 배송 1건.
 */
@Slf4j
@Service
@RequiredArgsConstructor
public class PaymentService {

    private final OrderMapper orders;
    private final PgClient pg;
    private final PgApprovals approvals;
    private final TransactionTemplate tx;
    private final ShopProperties props;
    private final DepositMapper deposits;

    public record PayRequest(String cardCompanyCode, int installmentMonths, String idempotencyKey, boolean simulateDecline,
                             String easyPayProvider, String windowToken) {
        boolean easy() {
            return easyPayProvider != null && !easyPayProvider.isBlank();
        }
    }

    /** 받는 간편결제 (시험 결제: 가짜 PG가 승인) */
    public static final java.util.Set<String> EASY_PAYS = java.util.Set.of("네이버페이", "카카오페이", "토스페이");

    /** checking: 결제사 결과를 확인하는 중 (새로 결제하지 말고 기다림) */
    public record PayResult(String orderNo, boolean paid, boolean checking, String message) {
    }

    /** 결제완료 처리 중 재고·적립금이 모자람 (전체 롤백 대상) */
    public static class Shortage extends RuntimeException {
        final boolean stock;

        Shortage(boolean stock, String message) {
            super(message);
            this.stock = stock;
        }
    }

    public PayResult payByCard(Owner owner, String orderNo, PayRequest req, String ip) {
        if (req.easy() && !EASY_PAYS.contains(req.easyPayProvider())) {
            throw new AppException(HttpStatus.BAD_REQUEST, "VALIDATION", "쓸 수 없는 간편결제입니다.");
        }
        if (!req.easy() && (req.cardCompanyCode() == null || req.cardCompanyCode().isBlank())) {
            throw new AppException(HttpStatus.BAD_REQUEST, "VALIDATION", "카드사를 골라 주세요.");
        }
        if (req.installmentMonths() < 0 || req.installmentMonths() > 12) {
            throw new AppException(HttpStatus.BAD_REQUEST, "VALIDATION", "할부는 0~12개월입니다.");
        }
        // ①
        Long detailId = tx.execute(st -> {
            OrderMapper.PayState s = ownedLocked(owner, orderNo);
            OrderMapper.PayDetail same = orders.findDetailByKey(req.idempotencyKey());
            if (same != null) {
                if (same.paymentId() != s.paymentId()) throw new AppException(HttpStatus.CONFLICT, "PAY_KEY", "결제 요청 번호가 겹칩니다. 다시 시도해 주세요.");
                return -same.paymentDetailId();   // 이미 처리한 요청 (음수 = 다시 하지 않음)
            }
            if ("결제완료".equals(s.payStatus())) return 0L;
            if ("주문취소".equals(s.orderStatus())) throw new AppException(HttpStatus.CONFLICT, "ORDER_CANCELED", "취소된 주문입니다.");
            if (s.expired()) throw new AppException(HttpStatus.CONFLICT, "PAY_EXPIRED", "결제기한이 지났습니다. 다시 주문해 주세요.");
            if (s.pendingCount() > 0) throw new AppException(HttpStatus.CONFLICT, PgApprovals.CHECKING, PgApprovals.CHECKING_MESSAGE);
            if (deposits.countWaiting(s.paymentId()) > 0) {
                throw new AppException(HttpStatus.CONFLICT, "PAY_WAITING", "입금을 기다리는 결제(가상계좌·무통장)가 있습니다. 카드로 내려면 먼저 '결제수단 바꾸기'를 눌러 주세요.");
            }
            if (s.finalAmount() <= 0) throw new AppException(HttpStatus.CONFLICT, "PAY_ZERO", "결제할 금액이 없습니다.");
            precheck(s);
            NewPayDetail d = NewPayDetail.builder().paymentId(s.paymentId()).idempotencyKey(req.idempotencyKey())
                    .amount(s.finalAmount()).ip(ip).pgProvider(pg.provider())
                    .payMethod(req.easy() ? "간편결제" : "카드").easyPayProvider(req.easy() ? req.easyPayProvider() : null)
                    .cardCompanyCode(req.easy() ? null : req.cardCompanyCode()).installmentMonths(req.easy() ? 0 : req.installmentMonths()).build();
            orders.insertPayDetail(d);   // 실패 5번이면 DB가 막음 (-20017)
            return d.getPaymentDetailId();
        });
        if (detailId == null || detailId <= 0) {
            return result(owner, orderNo, req.idempotencyKey());
        }

        // ②
        long amount = tx.execute(st -> orders.lockPayment(orderNo).finalAmount());
        PgClient.Approval ok = approvals.approve(detailId, new PgClient.ApproveRequest(req.idempotencyKey(), orderNo, amount,
                req.easy() ? null : req.cardCompanyCode(), req.installmentMonths(), req.simulateDecline(), req.windowToken()));
        finish(orderNo, detailId, req.idempotencyKey(), ok);
        return result(owner, orderNo, req.idempotencyKey());
    }

    /**
     * ③ 승인된 결제를 기록하고 결제완료까지. 안 되면 ④ 돌려주고 AppException. PgRecovery(늦게 확인한 승인)도 부름.
     * 둘이 겹쳐도 한 번만: 이미 승인으로 적혔으면 그대로 둠, 이미 실패로 적혔으면 돌려줌
     */
    void finish(String orderNo, long detailId, String key, PgClient.Approval ok) {
        try {
            tx.executeWithoutResult(st -> {
                OrderMapper.PayState s = orders.lockPayment(orderNo);
                if (orders.approveDetail(detailId, ok.approvalNo(), ok.pgTid(), ok.maskedCardNo(), ok.cardType(), ok.receiptUrl(), ok.resultCode()) == 0) {
                    if ("승인".equals(orders.findDetailByKey(key).approvalStatus())) return;   // 다른 쪽이 먼저 마침
                    throw new IllegalStateException("이미 실패로 끝난 결제 " + detailId);
                }
                complete(s);
            });
        } catch (RuntimeException e) {
            // ④ 우리 쪽 처리 실패 → 돈을 돌려줌
            boolean stock = e instanceof Shortage sh && sh.stock;
            String reason = e instanceof Shortage ? e.getMessage() : "결제완료 처리 오류";
            log.warn("결제완료 처리 실패 → 승인취소 order={} reason={}", orderNo, reason, e instanceof Shortage ? null : e);
            boolean paid = Boolean.TRUE.equals(tx.execute(st -> {
                orders.lockPayment(orderNo);
                // 저장은 됐는데 저장 응답만 끊긴 경우: 이미 결제완료이므로 돌려주면 안 됨
                if ("승인".equals(orders.findDetailByKey(key).approvalStatus())) return true;
                orders.failDetail(detailId, "시스템오류", "승인 후 처리 실패로 승인취소: " + reason, ok.pgTid(), ok.resultCode());
                if (stock) {
                    orders.cancelOrder(orderNo, "품절취소");
                    orders.insertOrderHistory(orderNo, "주문접수", "주문취소", "시스템", "결제 중 품절 (" + reason + ")", null);
                }
                return false;
            }));
            if (paid) return;
            approvals.undo(key, ok, reason);
            throw new AppException(HttpStatus.CONFLICT, stock ? "PAY_SOLD_OUT" : "PAY_FAILED",
                    stock ? reason + " 결제를 취소했고 주문도 취소되었습니다." : "결제를 마치지 못해 승인을 취소했습니다. 다시 시도해 주세요.");
        }
    }

    /**
     * 결제완료 처리. 부르는 쪽 트랜잭션 안에서, 결제 행을 잠근 상태로 (lockPayment 결과를 넘김).
     * 이미 결제완료면 아무것도 하지 않음 (재시도·중복 알림에도 한 번만).
     */
    @Transactional(propagation = Propagation.MANDATORY)
    public void complete(OrderMapper.PayState s) {
        // (2)
        if (orders.markPaid(s.orderNo()) == 0) return;
        // 쿠폰: 잡아 둔 쿠폰을 사용완료로 (결제완료 뒤여야 DB가 허락). 그새 풀린 쿠폰이 있으면 전체 롤백
        int coupons = orders.countOrderCoupons(s.orderNo());
        if (coupons > 0 && orders.useReservedCoupons(s.orderNo()) != coupons) {
            throw new Shortage(false, "쿠폰 사용 기한이 지나 이 주문을 결제할 수 없습니다.");
        }
        // (2-1) 재고: 상품·옵션 순서로 잠그고 뺌
        List<OrderMapper.StockLine> lines = orders.findStockLines(s.orderNo());
        for (OrderMapper.StockLine l : lines) {
            Integer stock = orders.lockStock(l.productId(), l.optionSeq());
            if (stock == null || stock < l.quantity()) {
                throw new Shortage(true, l.productName() + " (" + l.optionName() + ") 재고가 부족합니다.");
            }
            orders.insertStockOut(l, stock - l.quantity(), s.orderNo());
        }
        // 적립금: 이번에 쓰고, 먼저 끝나는 적립 건부터 뺌
        if (s.usedPoint() > 0) {
            long balance = orders.lockPointBalance(s.memberId());
            if (balance < s.usedPoint()) {
                throw new Shortage(false, "적립금이 부족합니다 (남은 적립금 " + String.format("%,d", balance) + "원).");
            }
            NewPointUse use = NewPointUse.builder().memberId(s.memberId()).orderNo(s.orderNo())
                    .amount(s.usedPoint()).balanceAfter(balance - s.usedPoint()).build();
            orders.insertPointUse(use);
            long left = s.usedPoint();
            for (OrderMapper.PointSource src : orders.findPointSources(s.memberId())) {
                if (left == 0) break;
                long take = Math.min(left, src.remain());
                orders.insertPointUseDetail(use.getPointHistoryId(), src.pointHistoryId(), take);
                left -= take;
            }
        }
        // 적립예정 (구매확정하면 줄 적립금 안내 행. 지급예정일 = 발송 약속 + 배송 2일 + 반품 기간, 실제 적립은 구매확정 때)
        if (s.memberId() != null) {
            long balance = orders.lockPointBalance(s.memberId());
            orders.insertPointPending(s.orderNo(), balance, props.order().shipWithinDays() + 2 + props.claim().returnDays());
        }
        // (3) 주문이력은 DB가 넣음
        orders.markPreparing(s.orderNo());
        // (4) 배송 1건 (이미 있으면 0행)
        orders.insertShipment(s.orderNo(), props.order().shipWithinDays());
        orders.deleteOrderedCartLines(s.orderNo());
    }

    private OrderMapper.PayState ownedLocked(Owner owner, String orderNo) {
        OrderMapper.PayState s = orders.lockPayment(orderNo);
        if (s == null || !owner.owns(s.memberId(), s.guestId())) throw new NotFoundException("주문을 찾을 수 없습니다.");
        return s;
    }

    /** PG에 가기 전에 재고·적립금 확인 (모자라면 승인 자체를 하지 않음. 최종 확인은 complete()에서 잠그고 다시) */
    void precheck(OrderMapper.PayState s) {
        java.util.Map<String, Integer> need = new java.util.HashMap<>();   // 같은 옵션 줄(1+1 원래 줄 + 증정 줄)은 합쳐서
        for (OrderMapper.StockLine l : orders.findStockLines(s.orderNo())) {
            OrderMapper.OptionRow o = orders.findOption(l.productId(), l.optionSeq());
            boolean ok = o != null && (l.bonus() ? o.giftable() : o.buyable());   // 증정 줄은 비매품(사은품)도 됨
            int total = need.merge(l.productId() + "-" + l.optionSeq(), l.quantity(), Integer::sum);
            if (!ok || o.stockQty() < total) {
                throw new AppException(HttpStatus.CONFLICT, "PAY_STOCK",
                        l.productName() + " (" + l.optionName() + ") " + (l.bonus() ? "(증정) " : "") + (ok ? StockNotice.shortMessage(o.stockQty()) : "품절되었습니다.")
                                + " 이 주문은 결제할 수 없어요. 주문을 취소하고 다시 주문해 주세요.");
            }
        }
        if (s.usedPoint() > 0) {
            OrderMapper.Buyer b = orders.findBuyer(s.memberId());
            if (b.totalPoint() < s.usedPoint()) {
                throw new AppException(HttpStatus.CONFLICT, "PAY_POINT", "적립금이 부족합니다. 주문을 취소하고 다시 주문해 주세요.");
            }
        }
    }

    private PayResult result(Owner owner, String orderNo, String key) {
        OrderMapper.OrderHead h = orders.findOrderHead(orderNo, owner.memberId(), owner.guestId());
        if (h != null && "결제완료".equals(h.payStatus())) return new PayResult(orderNo, true, false, "결제가 완료되었습니다.");
        OrderMapper.PayDetail d = orders.findDetailByKey(key);
        boolean checking = d != null && "승인요청".equals(d.approvalStatus());
        return new PayResult(orderNo, false, checking, checking ? PgApprovals.CHECKING_MESSAGE : "결제되지 않았습니다. 다시 결제해 주세요.");
    }
}

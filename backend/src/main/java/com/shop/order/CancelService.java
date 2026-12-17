package com.shop.order;

import com.shop.common.AppException;
import com.shop.common.NotFoundException;
import com.shop.product.ProductDetail;
import com.shop.product.ProductMapper;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.support.TransactionTemplate;

import java.util.ArrayList;
import java.util.Comparator;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;

/**
 * 결제 뒤 발송 전 취소 (고객). 화면설계 '취소·교환·반품 신청' 10번: 발송 전 취소는 승인 없이 바로 완료.
 *
 * ① 한 트랜잭션: 결제·주문 줄 잠금 → 취소 가능 수량 다시 계산 → 취소 신청(접수 → 완료) → 줄 취소수량·상태
 *    → 재고 주문취소복원 → 적립금 복원 → (줄 전체 취소면 상품쿠폰, 주문 전체 취소면 주문쿠폰) 되돌림 → 주문취소
 *    → 결제취소 '요청' 행 → 주문이력. 배송 행은 남김 (한 번 결제된 주문은 배송 1건, 점검 C20)
 * ② 트랜잭션 밖에서 PG 승인취소 (신청 건마다)
 * ③ 결제취소 완료(또는 실패) + 결제상태 (부분취소 / 결제취소)
 * PG 취소가 실패하면 결제취소는 '실패'로 남고 (관리자가 새 행으로 다시), 고객에게는 환불이 늦어진다고 안내.
 */
@Slf4j
@Service
@RequiredArgsConstructor
public class CancelService {

    private final OrderMapper orders;
    private final ClaimMapper claims;
    private final ProductMapper products;
    private final RefundRunner refunds;
    private final TransactionTemplate tx;

    public record Pick(int orderCode, int qty) {
    }

    public record QuoteLine(int orderCode, String productName, String optionName, int qty, long refund, long point, boolean lineDone) {
    }

    /** 미리보기·결과 공통. couponBack = 되돌려 줄 쿠폰 수, couponExpired = 기간이 지나 못 돌려주는 쿠폰 수 */
    public record Quote(List<QuoteLine> lines, boolean fullCancel, long shippingRefund, long shippingDeduction,
                        long refundAmount, long restoredPoint, int couponBack, int couponExpired, boolean refundToCard) {
    }

    public record Result(Quote quote, boolean refunded, String message) {
    }

    // ── 미리보기 (잠그지 않음)

    public Quote preview(Owner owner, String orderNo, List<Pick> picks) {
        CancelPlan p = plan(owner, orderNo, picks, false);
        return p.quote();
    }

    // ── 취소

    public Result cancel(Owner owner, String orderNo, List<Pick> picks, String reasonDetail, String ip) {
        String by = owner.by();
        // ①
        Done done = tx.execute(st -> {
            orders.lockPayment(orderNo);
            CancelPlan p = plan(owner, orderNo, picks, true);
            ClaimMapper.Approved approved = claims.findApproved(orderNo);
            List<long[]> refunds = new ArrayList<>();   // {결제취소ID, 금액}
            boolean anyCoupon = false;
            Map<Integer, ClaimMapper.CancelLine> byCode = new LinkedHashMap<>();
            p.lines().forEach(l -> byCode.put(l.orderCode(), l));

            List<long[]> claimIds = new ArrayList<>();   // {줄번호, 신청ID}
            for (CancelCalc.LineResult r : p.calc().lines()) {
                ClaimMapper.NewClaim c = ClaimMapper.NewClaim.builder().orderNo(orderNo).orderCode(r.orderCode()).qty(r.qty())
                        .reasonDetail(reasonDetail == null || reasonDetail.isBlank() ? null : reasonDetail.trim())
                        .shippingRefund(r.shippingRefund()).shippingDeduction(r.shippingDeduction())
                        .refundAmount(r.refundAmount()).restoredPoint(r.point()).createdBy(by).build();
                claims.insertClaim(c);   // 신청수량 초과는 DB가 막음 (-20039)
                claimIds.add(new long[]{r.orderCode(), c.getClaimId()});
                claims.insertHistory(orderNo, r.orderCode(), c.getClaimId(), "취소교환반품상태", null, "접수", "고객 취소 신청 (발송 전)", ip);
            }
            // 줄 취소수량·상태 (쿠폰을 바꾸기 전에: 줄·주문 상태가 바뀌면 DB가 쿠폰 사용을 다시 확인)
            for (CancelCalc.LineResult r : p.calc().lines()) {
                ClaimMapper.CancelLine l = byCode.get(r.orderCode());
                claims.cancelLine(orderNo, r.orderCode(), r.qty(), by);
                String before = l.itemStatus() == null ? "정상" : l.itemStatus();
                String after = r.lineDone() ? "취소" : "부분취소";
                if (!before.equals(after)) {
                    claims.insertHistory(orderNo, r.orderCode(), claimId(claimIds, r.orderCode()), "주문상세상태", before, after, "고객 취소", ip);
                }
            }
            if (p.calc().fullCancel()) {
                if (claims.cancelPaidOrder(orderNo, by) != 1) {
                    throw new AppException(HttpStatus.CONFLICT, "CANCEL_STATE", "주문 상태가 바뀌었습니다. 새로고침해 주세요.");
                }
                claims.insertHistory(orderNo, null, null, "주문상태", "상품준비중", "주문취소", "고객 취소 (발송 전 전체)", ip);
            }
            // 재고: 상품·옵션 순서로 잠그고 되돌림
            List<CancelCalc.LineResult> byStock = new ArrayList<>(p.calc().lines());
            byStock.sort(Comparator.comparing((CancelCalc.LineResult r) -> byCode.get(r.orderCode()).productId())
                    .thenComparing(r -> byCode.get(r.orderCode()).optionSeq()));
            for (CancelCalc.LineResult r : byStock) {
                ClaimMapper.CancelLine l = byCode.get(r.orderCode());
                Integer stock = orders.lockStock(l.productId(), l.optionSeq());
                claims.insertStockBack(l.productId(), l.optionSeq(), r.qty(), (stock == null ? 0 : stock) + r.qty(), orderNo, r.orderCode(),
                        claimId(claimIds, r.orderCode()));
            }
            // 적립금 복원 (한 번에)
            long point = p.calc().restoredPoint();
            if (point > 0 && owner.memberId() != null) {
                long balance = orders.lockPointBalance(owner.memberId());
                claims.insertPointBack(owner.memberId(), orderNo, point, "주문 취소 복원", balance + point, claims.findPointBackExpiry(orderNo));
            }
            // 쿠폰: 줄 전체 취소면 그 줄 상품쿠폰, 주문 전체 취소면 주문쿠폰
            int back = 0, expired = 0;
            for (CancelCalc.LineResult r : p.calc().lines()) {
                Long cid = byCode.get(r.orderCode()).memberCouponId();
                if (r.lineDone() && cid != null) {
                    boolean ok = couponBack(cid, by);
                    if (ok) back++; else expired++;
                    claims.completeClaim(claimId(claimIds, r.orderCode()), ok, by);
                } else {
                    claims.completeClaim(claimId(claimIds, r.orderCode()), false, by);
                }
                claims.insertHistory(orderNo, r.orderCode(), claimId(claimIds, r.orderCode()), "취소교환반품상태", "접수", "완료", "발송 전 취소는 바로 완료", ip);
            }
            if (p.calc().fullCancel() && p.head().orderCouponId() != null) {
                if (couponBack(p.head().orderCouponId(), by)) back++; else expired++;
            }
            // 결제취소 '요청' (신청 건마다, 돌려줄 돈이 있을 때만)
            for (CancelCalc.LineResult r : p.calc().lines()) {
                if (r.refundAmount() <= 0) continue;
                if (approved == null) throw new IllegalStateException("환불할 카드 승인이 없음 order=" + orderNo);
                ClaimMapper.NewRefund nr = ClaimMapper.NewRefund.builder().paymentDetailId(approved.paymentDetailId())
                        .claimId(claimId(claimIds, r.orderCode())).requestKey("cancel-" + UUID.randomUUID())
                        .amount(r.refundAmount()).createdBy(by).build();
                claims.insertRefund(nr);   // 과취소는 DB가 막음 (-20002)
                refunds.add(new long[]{nr.getPaymentCancelId(), r.refundAmount()});
            }
            Quote q = p.quote();
            return new Done(new Quote(q.lines(), q.fullCancel(), q.shippingRefund(), q.shippingDeduction(), q.refundAmount(),
                    q.restoredPoint(), back, expired, q.refundToCard()), refunds, approved == null ? null : approved.pgTid());
        });

        // ② PG 승인취소 (입금 결제는 환불 계좌를 받은 뒤) → ③ 결과 기록
        boolean allOk = true, needAccount = false;
        for (long[] rf : done.refunds()) {
            RefundRunner.Outcome out = refunds.run(rf[0], done.pgTid(), rf[1], "고객 취소 (발송 전)");
            if (out == RefundRunner.Outcome.WAITING_ACCOUNT) needAccount = true;
            else if (out == RefundRunner.Outcome.FAILED) allOk = false;
        }
        tx.executeWithoutResult(st -> syncPayStatus(orderNo));
        String msg = done.refunds().isEmpty() ? "취소되었습니다."
                : needAccount ? "취소되었습니다. 입금하신 돈을 돌려받을 계좌를 주문 상세에서 등록해 주세요 (1원 인증)."
                : allOk ? "취소되었습니다. 카드 승인이 취소되었고, 카드사에 따라 3~7영업일 안에 결제 취소가 반영됩니다."
                : "취소는 되었지만 카드 승인취소가 지연되고 있습니다. 3영업일 안에 처리해 드립니다.";
        return new Result(done.quote(), allOk && !needAccount, msg);
    }

    private record Done(Quote quote, List<long[]> refunds, String pgTid) {
    }

    /** 결제상태: 승인이 모두 취소되면 결제취소 (발송 전 전체 취소, 또는 받은 뒤 전부 반품), 일부면 부분취소 */
    public void syncPayStatus(String orderNo) {
        ClaimMapper.PayMoney m = claims.findPayMoney(orderNo);
        if (m == null) return;
        if (m.approved() > 0 && m.approved() == m.canceled()) {
            claims.setPayStatus(orderNo, "결제취소");
        } else if (m.canceled() > 0 && "결제완료".equals(m.payStatus())) {
            claims.setPayStatus(orderNo, "부분취소");
        }
    }

    private boolean couponBack(long memberCouponId, String by) {
        if (claims.restoreCoupon(memberCouponId, by) == 1) return true;
        claims.expireCoupon(memberCouponId, by);
        return false;
    }

    private static long claimId(List<long[]> ids, int orderCode) {
        return ids.stream().filter(a -> a[0] == orderCode).findFirst().orElseThrow()[1];
    }

    // ── 계산 (미리보기·취소 공통)

    private record CancelPlan(ClaimMapper.CancelHead head, List<ClaimMapper.CancelLine> lines, CancelCalc.Result calc, Quote quote) {
    }

    private CancelPlan plan(Owner owner, String orderNo, List<Pick> picks, boolean lock) {
        ClaimMapper.CancelHead h = claims.findCancelHead(orderNo);
        if (h == null || !owner.owns(h.memberId(), h.guestId())) throw new NotFoundException("주문을 찾을 수 없습니다.");
        if (!"상품준비중".equals(h.orderStatus()) || !List.of("결제완료", "부분취소").contains(h.payStatus())) {
            String why = switch (h.orderStatus()) {
                case "주문접수" -> "결제 전 주문은 '주문 취소' 버튼으로 취소해 주세요.";
                case "주문취소" -> "이미 취소된 주문입니다.";
                case "배송중", "배송완료", "구매확정" -> "이미 발송된 주문은 취소할 수 없습니다. 받으신 뒤 반품을 신청해 주세요.";
                default -> "지금은 취소할 수 없는 주문입니다.";
            };
            throw new AppException(HttpStatus.CONFLICT, "CANCEL_STATE", why);
        }
        List<ClaimMapper.CancelLine> lines = claims.findCancelLines(orderNo, lock);
        Map<Integer, Integer> map = new LinkedHashMap<>();
        if (picks == null || picks.isEmpty()) throw new AppException(HttpStatus.BAD_REQUEST, "CANCEL_PICK", "취소할 상품을 골라 주세요.");
        for (Pick pk : picks) {
            if (map.put(pk.orderCode(), pk.qty()) != null) throw new AppException(HttpStatus.BAD_REQUEST, "CANCEL_PICK", "같은 상품을 두 번 골랐습니다.");
            if (lines.stream().anyMatch(l -> l.orderCode() == pk.orderCode() && l.bonus())) {
                throw new AppException(HttpStatus.BAD_REQUEST, "CANCEL_BONUS", "증정 상품은 따로 취소할 수 없습니다. 원래 상품을 취소하면 같이 취소됩니다.");
            }
        }
        for (ClaimMapper.CancelLine l : lines) {
            if (map.containsKey(l.orderCode()) && l.dispatchedQty() > 0 && l.cancelable() < map.get(l.orderCode())) {
                throw new AppException(HttpStatus.CONFLICT, "CANCEL_SHIPPED",
                        l.productName() + "은 발송 준비가 시작되어 바로 취소할 수 없습니다. 고객센터로 문의해 주세요.");
            }
        }
        followBonus(lines, map);
        ProductDetail.Shipping policy = products.findShipping();
        CancelCalc.Result calc;
        try {
            calc = CancelCalc.of(lines.stream().map(ClaimMapper.CancelLine::state).toList(), map,
                    new CancelCalc.OrderState(h.deliveryFee(), h.remoteAreaFee(), h.freeShippingReason(), h.priorShippingRefund(),
                            h.priorShippingDeduction(), policy.baseFee(), policy.freeThreshold()));
        } catch (CancelCalc.Invalid e) {
            throw new AppException(HttpStatus.CONFLICT, "CANCEL_QTY", e.getMessage());
        }
        Map<Integer, ClaimMapper.CancelLine> byCode = new LinkedHashMap<>();
        lines.forEach(l -> byCode.put(l.orderCode(), l));
        int back = 0;
        for (CancelCalc.LineResult r : calc.lines()) {
            if (r.lineDone() && byCode.get(r.orderCode()).memberCouponId() != null) back++;
        }
        if (calc.fullCancel() && h.orderCouponId() != null) back++;
        List<QuoteLine> ql = calc.lines().stream().map(r -> {
            ClaimMapper.CancelLine l = byCode.get(r.orderCode());
            return new QuoteLine(r.orderCode(), l.productName(), l.optionName(), r.qty(), r.refund(), r.point(), r.lineDone());
        }).toList();
        Quote q = new Quote(ql, calc.fullCancel(), calc.shippingRefund(), calc.shippingDeduction(), calc.refundAmount(),
                calc.restoredPoint(), back, 0, calc.refundAmount() > 0);
        return new CancelPlan(h, lines, calc, q);
    }

    /** 주문 상세 화면: 줄마다 지금 취소할 수 있는 수량 (상품준비중이고 결제된 주문만, 아니면 0) */
    public Map<Integer, Integer> cancelable(String orderNo, String orderStatus, String payStatus) {
        Map<Integer, Integer> m = new LinkedHashMap<>();
        if (!"상품준비중".equals(orderStatus) || !List.of("결제완료", "부분취소").contains(payStatus)) return m;
        for (ClaimMapper.CancelLine l : claims.findCancelLines(orderNo, false)) if (!l.bonus()) m.put(l.orderCode(), l.cancelable());   // 증정 줄은 따로 못 고름
        return m;
    }

    /**
     * 증정 줄은 원래 상품을 따라감: 1+1 증정은 원래 줄을 취소한 수량만큼 같이 (못 취소하는 만큼은 남김),
     * 사은품은 증정 아닌 상품이 이번에 모두 취소·반품되면 같이 취소 (일부 취소로 기준 금액 아래가 돼도 사은품은 그대로).
     */
    static void followBonus(List<ClaimMapper.CancelLine> lines, Map<Integer, Integer> picks) {
        for (ClaimMapper.CancelLine l : lines) {
            if (!l.bonus() || l.parentOrderCode() == null || !picks.containsKey(l.parentOrderCode())) continue;
            int q = Math.min(picks.get(l.parentOrderCode()), l.cancelable());
            if (q > 0) picks.put(l.orderCode(), q);
        }
        boolean allGone = lines.stream().filter(l -> !l.bonus())
                .allMatch(l -> l.quantity() - l.canceledQty() - l.returnedQty() - picks.getOrDefault(l.orderCode(), 0) <= 0);
        if (!allGone) return;
        for (ClaimMapper.CancelLine l : lines) {
            if (l.bonus() && l.parentOrderCode() == null && l.cancelable() > 0) picks.put(l.orderCode(), l.cancelable());
        }
    }
}

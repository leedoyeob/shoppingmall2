package com.shop.order;

import java.util.ArrayList;
import java.util.List;
import java.util.Map;

/**
 * 결제 뒤 발송 전 취소의 환불 계산 (한 곳). 미리보기와 실제 취소가 같은 계산을 씀.
 *
 * 줄 환불 = 그 줄 결제금액 중 이번 취소 수량 몫. 누적 비율로 계산해 (앞서 취소한 수량까지 합친 몫 − 앞서 돌려준 몫)
 *   한 줄을 여러 번 나눠 취소해도 다 취소하면 줄 결제금액과 정확히 같아짐. 적립금도 같은 방식.
 * 배송비:
 *   - 주문 전체가 취소되면 낸 배송비 + 도서산간비를 돌려주고, 앞서 부분 취소 때 뺀 배송비도 돌려줌
 *   - 일부만 취소해 '기준금액충족' 무료배송이 남은 상품 금액(할인 전)으로 기준 아래가 되면 기본 배송비를 한 번 뺌
 *     (뺄 금액은 이번 환불금을 넘지 않음)
 */
public final class CancelCalc {

    private CancelCalc() {
    }

    /** 주문 줄의 지금 값. cancelable = 지금 취소할 수 있는 수량 (진행 중 신청·발송 수량 뺀 값) */
    public record LineState(int orderCode, int quantity, int canceledQty, int cancelable, long salePrice,
                            long itemPayAmount, long itemUsedPoint) {
    }

    public record OrderState(long deliveryFee, long remoteAreaFee, String freeShippingReason,
                             long priorShippingRefund, long priorShippingDeduction, long baseFee, long freeThreshold) {
    }

    public record LineResult(int orderCode, int qty, long refund, long point, int canceledAfter, boolean lineDone,
                             long shippingRefund, long shippingDeduction) {
        /** 이 신청 건으로 돌려줄 돈 (줄 몫 + 배송비 − 배송비 차감) */
        public long refundAmount() {
            return refund + shippingRefund - shippingDeduction;
        }
    }

    public record Result(List<LineResult> lines, boolean fullCancel, long shippingRefund, long shippingDeduction,
                         long refundAmount, long restoredPoint) {
    }

    /** 고객이 고른 수량이 맞지 않음 */
    public static class Invalid extends RuntimeException {
        Invalid(String message) {
            super(message);
        }
    }

    /** @param picks 줄번호 → 취소할 수량 */
    public static Result of(List<LineState> lines, Map<Integer, Integer> picks, OrderState o) {
        if (picks.isEmpty()) throw new Invalid("취소할 상품을 골라 주세요.");
        List<LineResult> out = new ArrayList<>();
        boolean full = true;
        long remainingAmount = 0;
        for (LineState l : lines) {
            Integer q = picks.get(l.orderCode());
            int qty = q == null ? 0 : q;
            if (q != null && (qty < 1 || qty > l.cancelable())) {
                throw new Invalid(l.cancelable() == 0 ? "취소할 수 없는 상품이 있습니다 (" + l.orderCode() + "번 줄)."
                        : l.orderCode() + "번 줄은 " + l.cancelable() + "개까지 취소할 수 있습니다.");
            }
            int after = l.canceledQty() + qty;
            if (after < l.quantity()) full = false;
            remainingAmount += l.salePrice() * (l.quantity() - after);
            if (qty == 0) continue;
            long refund = share(l.itemPayAmount(), after, l.quantity()) - share(l.itemPayAmount(), l.canceledQty(), l.quantity());
            long point = share(l.itemUsedPoint(), after, l.quantity()) - share(l.itemUsedPoint(), l.canceledQty(), l.quantity());
            out.add(new LineResult(l.orderCode(), qty, refund, point, after, after == l.quantity(), 0, 0));
        }
        for (Integer code : picks.keySet()) {
            if (lines.stream().noneMatch(l -> l.orderCode() == code)) throw new Invalid("주문에 없는 상품입니다 (" + code + "번 줄).");
        }
        long lineRefund = out.stream().mapToLong(LineResult::refund).sum();
        long shipRefund = 0, deduction = 0;
        if (full) {
            shipRefund = o.deliveryFee() + o.remoteAreaFee() + o.priorShippingDeduction() - o.priorShippingRefund();
        } else if ("기준금액충족".equals(o.freeShippingReason()) && o.priorShippingDeduction() == 0 && remainingAmount < o.freeThreshold()) {
            deduction = Math.min(o.baseFee(), lineRefund);
        }
        // 배송비 환불은 첫 건에, 차감은 앞 건부터 그 건 환불금 안에서
        long leftDeduction = deduction;
        for (int i = 0; i < out.size(); i++) {
            LineResult r = out.get(i);
            long sr = i == 0 ? shipRefund : 0;
            long d = Math.min(leftDeduction, r.refund() + sr);
            leftDeduction -= d;
            out.set(i, new LineResult(r.orderCode(), r.qty(), r.refund(), r.point(), r.canceledAfter(), r.lineDone(), sr, d));
        }
        long point = out.stream().mapToLong(LineResult::point).sum();
        return new Result(out, full, shipRefund, deduction, lineRefund + shipRefund - deduction, point);
    }

    /** total을 quantity개로 나눴을 때 n개 몫 (버림) */
    static long share(long total, int n, int quantity) {
        return quantity == 0 ? 0 : Math.floorDiv(total * n, quantity);
    }
}

package com.shop.order;

import static com.shop.common.Texts.oneOf;

/**
 * 반품·교환 한 건(상품 줄 하나)의 돈 계산 (한 곳). 신청 때 예상값을 저장하고, 관리자가 완료할 때 (검수로 귀책이 바뀔 수 있어) 다시 계산.
 *
 * 반품 환불 = 그 줄 결제금액 중 이번 수량 몫 (누적 비율: 앞서 취소·반품한 수량까지 합친 몫 − 앞서 돌려준 몫, CancelCalc와 같은 방식)
 * 고객 사정(단순변심):
 *   - 반품 배송비(편도) + 제주·도서산간 회수 추가비를 받음. 교환은 왕복 배송비
 *   - 일부 반품으로 '기준금액충족' 무료배송이 기준 아래가 되면 기본 배송비를 한 번 뺌 (처음 받은 무료 혜택을 돌려받음)
 * 판매자 잘못(상품불량·오배송): 반품·교환 배송비 없음. 반품이면 처음 낸 배송비도 돌려줌 (아직 안 돌려줬으면)
 * 주문 전체가 취소·반품되면 처음 낸 배송비 + 앞서 뺀 배송비를 돌려줌
 * 반품 배송비를 '환불금차감'으로 내면 환불금에서 뺌 (환불금보다 크면 고를 수 없음 → 동봉·별도결제). 교환은 환불이 없어 '동봉'·'별도결제'(카드로 따로, ClaimFeeService)
 */
public final class ReturnCalc {

    private ReturnCalc() {
    }

    /** 신청한 줄. refundedQty = 앞서 취소·반품으로 돈을 돌려준 수량 */
    public record Line(int quantity, int refundedQty, long itemPayAmount, long itemUsedPoint) {
    }

    /**
     * @param remainingAfter 이번 반품까지 끝났을 때 아직 취소·반품되지 않은 상품 금액 합 (할인 전 판매가 × 남은 수량)
     * @param wholeOrderBack 이번 반품으로 주문 전체가 취소·반품되는지
     */
    public record Order(long deliveryFee, long remoteAreaFee, String freeShippingReason, long priorShippingRefund,
                        long priorShippingDeduction, long baseFee, long freeThreshold, long returnFee, long exchangeFee,
                        long extraReturnFee, long remainingAfter, boolean wholeOrderBack) {
    }

    public record Result(long refund, long point, long returnFee, long remoteReturnFee, long shippingRefund, long shippingDeduction,
                         long refundAmount, String feeMethod) {
        /** 0원 증정 줄 (1+1·사은품): 돌려줄 돈·배송비 없음 */
        public static final Result NONE = new Result(0, 0, 0, 0, 0, 0, 0, null);
    }

    /** 고른 값이 맞지 않음 (환불금보다 큰 배송비를 환불금에서 빼려는 경우 등) */
    public static class Invalid extends RuntimeException {
        Invalid(String message) {
            super(message);
        }
    }

    public static boolean sellerFault(String reasonType) {
        return "상품불량".equals(reasonType) || "오배송".equals(reasonType);
    }

    public static String faultParty(String reasonType) {
        return sellerFault(reasonType) ? "판매자" : "고객(단순변심)";
    }

    /**
     * @param type     반품 / 교환
     * @param seller   판매자 잘못인지 (신청 때는 사유로, 완료 때는 검수 뒤 귀책으로)
     * @param feeMethod 환불금차감 / 동봉 / 별도결제 (배송비가 없으면 무시하고 null)
     */
    public static Result of(String type, Line l, int qty, boolean seller, String feeMethod, Order o) {
        if (qty < 1) throw new Invalid("수량을 골라 주세요.");
        boolean exchange = "교환".equals(type);
        long refund = 0, point = 0;
        if (!exchange) {
            refund = CancelCalc.share(l.itemPayAmount(), l.refundedQty() + qty, l.quantity()) - CancelCalc.share(l.itemPayAmount(), l.refundedQty(), l.quantity());
            point = CancelCalc.share(l.itemUsedPoint(), l.refundedQty() + qty, l.quantity()) - CancelCalc.share(l.itemUsedPoint(), l.refundedQty(), l.quantity());
        }
        long fee = seller ? 0 : (exchange ? o.exchangeFee() : o.returnFee());
        long remote = seller ? 0 : (exchange ? o.extraReturnFee() * 2 : o.extraReturnFee());
        long shipRefund = 0, deduction = 0;
        if (!exchange) {
            if (o.wholeOrderBack()) {
                shipRefund = o.deliveryFee() + o.remoteAreaFee() + o.priorShippingDeduction() - o.priorShippingRefund();
            } else if (seller) {
                shipRefund = Math.max(0, o.deliveryFee() + o.remoteAreaFee() - o.priorShippingRefund());
            } else if ("기준금액충족".equals(o.freeShippingReason()) && o.priorShippingDeduction() == 0 && o.remainingAfter() < o.freeThreshold()) {
                deduction = Math.min(o.baseFee(), refund);
            }
        }
        long fees = fee + remote;
        String method = fees == 0 ? null
                : exchange ? ("별도결제".equals(feeMethod) ? "별도결제" : "동봉")
                : (feeMethod == null ? "환불금차감" : feeMethod);
        if (fees > 0 && !oneOf(method, "환불금차감", "동봉", "별도결제")) throw new Invalid("반품 배송비 내는 방법을 골라 주세요.");
        long amount = refund + shipRefund - deduction - ("환불금차감".equals(method) ? fees : 0);
        if (amount < 0) throw new Invalid("반품 배송비가 환불 금액보다 커서 환불금에서 뺄 수 없습니다. 상자에 동봉하거나 따로 결제해 주세요.");
        return new Result(refund, point, fee, remote, shipRefund, deduction, amount, method);
    }
}

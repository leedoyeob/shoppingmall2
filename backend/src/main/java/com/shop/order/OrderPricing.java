package com.shop.order;

import java.math.BigDecimal;
import java.math.RoundingMode;
import java.util.ArrayList;
import java.util.List;

/**
 * 주문 금액 계산 (한 곳). 주문서 미리보기와 주문 저장이 같은 계산을 씀.
 * DB가 확인하는 식과 맞춤:
 *   줄결제금액 = 줄금액 − 상품쿠폰 − 나눈쿠폰 − 나눈등급할인 − 나눈적립금 (CK_ODETAIL_PAY)
 *   결제금액 = 상품금액 − 쿠폰 − 등급할인 − 적립금 + 배송비 + 도서산간 (CK_ORDERS_FINAL)
 *   주문 합계 = 상품 줄 합계, 쿠폰 = 상품쿠폰 + 나눈쿠폰 (TRG_PAY_ORDER_SUMS)
 * 깎는 순서: 상품쿠폰(그 줄) → 주문쿠폰(줄 비율로 나눔) → 등급할인(남은 금액의 %) → 적립금(줄 비율로 나눔).
 * 앞에서 깎은 뒤 남은 금액에 다음 할인을 적용하므로 줄 금액이 0 밑으로 가지 않음.
 * %는 원 단위 버림, 나눌 때 남는 원은 앞 줄부터. 무료배송 기준은 할인 전 상품금액.
 */
public final class OrderPricing {

    private OrderPricing() {
    }

    /** productCoupon: 이 줄에 쓴 상품쿠폰 할인액 (couponDiscount로 미리 계산) */
    public record Line(long itemAmount, boolean freeShippingProduct, long productCoupon) {
        public Line(long itemAmount, boolean freeShippingProduct) {
            this(itemAmount, freeShippingProduct, 0);
        }
    }

    public record LineResult(long productCouponDiscount, long itemCouponDiscount, long gradeDiscount, long usedPoint,
                             long payAmount, long point) {
    }

    public record Result(long productAmount, long couponDiscount, long gradeDiscount, long usedPoint,
                         long deliveryFee, String freeShippingReason, long remoteAreaFee, long finalAmount,
                         long expectedPoint, long maxUsablePoint, List<LineResult> lines) {
    }

    /** 쿠폰 한 장이 base 금액에서 깎는 돈. 정률은 버림 후 최대할인금액까지, 정액은 base를 넘지 않게 */
    public static long couponDiscount(long base, String discountType, long value, Long maxDiscount) {
        if (base <= 0) return 0;
        long d = "정률".equals(discountType) ? percent(base, BigDecimal.valueOf(value)) : value;
        if (maxDiscount != null) d = Math.min(d, maxDiscount);
        return Math.min(d, base);
    }

    public static Result of(List<Line> lines, BigDecimal gradeRate, BigDecimal pointRate, boolean gradeFree,
                            long usePoint, long pointBalance, long remoteFee, long baseFee, long freeThreshold) {
        return of(lines, null, gradeRate, pointRate, gradeFree, usePoint, pointBalance, remoteFee, baseFee, freeThreshold);
    }

    /**
     * @param orderCoupon 주문쿠폰 (없으면 null): 줄마다 (줄금액 − 상품쿠폰)을 합한 금액에 적용
     * @param usePoint    쓰려는 적립금 (부르는 쪽이 0 ≤ usePoint ≤ maxUsablePoint 확인)
     */
    public static Result of(List<Line> lines, CouponRule orderCoupon, BigDecimal gradeRate, BigDecimal pointRate,
                            boolean gradeFree, long usePoint, long pointBalance, long remoteFee, long baseFee, long freeThreshold) {
        return of(lines, orderCoupon, gradeRate, pointRate, gradeFree, usePoint, pointBalance, remoteFee, baseFee, freeThreshold, false);
    }

    /** @param pickup 방문수령 (배송비 0·이유 방문수령, 도서산간 없음은 부르는 쪽이 remoteFee 0으로) */
    public static Result of(List<Line> lines, CouponRule orderCoupon, BigDecimal gradeRate, BigDecimal pointRate,
                            boolean gradeFree, long usePoint, long pointBalance, long remoteFee, long baseFee, long freeThreshold,
                            boolean pickup) {
        int n = lines.size();
        long product = 0;
        long[] pc = new long[n], room = new long[n];
        for (int i = 0; i < n; i++) {
            Line l = lines.get(i);
            product += l.itemAmount();
            pc[i] = Math.min(l.productCoupon(), l.itemAmount());
            room[i] = l.itemAmount() - pc[i];
        }
        long orderCouponTotal = orderCoupon == null ? 0
                : couponDiscount(sum(room), orderCoupon.discountType(), orderCoupon.value(), orderCoupon.maxDiscount());
        long[] ic = split(room, orderCouponTotal);

        long[] g = new long[n], left = new long[n];
        long grade = 0, coupon = 0;
        for (int i = 0; i < n; i++) {
            g[i] = percent(room[i] - ic[i], gradeRate);
            left[i] = room[i] - ic[i] - g[i];
            grade += g[i];
            coupon += pc[i] + ic[i];
        }
        long maxUsable = Math.max(0, Math.min(pointBalance, product - coupon - grade));
        long[] p = split(left, Math.min(usePoint, sum(left)));

        List<LineResult> out = new ArrayList<>();
        long expected = 0;
        for (int i = 0; i < n; i++) {
            long pay = left[i] - p[i];
            long pt = percent(pay, pointRate);
            expected += pt;
            out.add(new LineResult(pc[i], ic[i], g[i], p[i], pay, pt));
        }
        boolean anyFree = lines.stream().anyMatch(Line::freeShippingProduct);
        ShippingFee.Result fee = ShippingFee.of(gradeFree, anyFree, product, pickup, baseFee, freeThreshold);
        long finalAmount = product - coupon - grade - usePoint + fee.fee() + remoteFee;
        return new Result(product, coupon, grade, usePoint, fee.fee(), fee.freeReason(), remoteFee, finalAmount, expected, maxUsable, out);
    }

    /** 쿠폰 계산에 필요한 값 */
    public record CouponRule(String discountType, long value, Long maxDiscount) {
    }

    /** total을 줄마다 room 비율로 나눔 (버림). 남는 원은 앞 줄부터 1원씩, 줄 몫(room)을 넘지 않게 */
    private static long[] split(long[] room, long total) {
        long[] p = new long[room.length];
        long base = sum(room);
        if (total <= 0 || base <= 0) return p;
        long given = 0;
        for (int i = 0; i < room.length; i++) {
            p[i] = BigDecimal.valueOf(total).multiply(BigDecimal.valueOf(room[i]))
                    .divide(BigDecimal.valueOf(base), 0, RoundingMode.DOWN).longValueExact();
            given += p[i];
        }
        for (int i = 0; given < total && i < room.length; i++) {
            long add = Math.min(room[i] - p[i], total - given);
            p[i] += add;
            given += add;
        }
        return p;
    }

    private static long sum(long[] a) {
        long s = 0;
        for (long x : a) s += x;
        return s;
    }

    static long percent(long amount, BigDecimal rate) {
        if (rate == null || amount <= 0) return 0;
        return BigDecimal.valueOf(amount).multiply(rate).divide(BigDecimal.valueOf(100), 0, RoundingMode.DOWN).longValueExact();
    }
}

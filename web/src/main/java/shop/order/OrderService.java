package shop.order;

import java.math.BigDecimal;
import java.math.RoundingMode;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.function.ObjLongConsumer;
import java.util.function.ToLongFunction;

import org.springframework.stereotype.Service;

import shop.Db;
import shop.ShopException;

/**
 * 주문 흐름 (DB 규칙 순서는 tests/mysql/bulk.sql, docs/결제완료_배송생성_트랜잭션.md 와 같음)
 *   1) 주문서 제출: 주문(주문접수) + 상품 줄 + 결제(미결제) + 주문이력 + 쿠폰 예약(예약중) + 적립금 사용(사용 + 차감 상세).
 *      재고는 아직 안 뺌 (결제 때 뺌)
 *   2) 결제: 카드·간편결제·휴대폰·계좌이체는 바로 승인, 가상계좌·무통장입금은 승인대기 → 입금 확인 때 승인.
 *      승인되면 결제완료 → 주문 상품준비중 → 재고 이력(주문차감) → 배송 1행 → 쿠폰 사용완료. 한 트랜잭션
 *   3) 취소: 결제 전이면 주문만(쿠폰 예약은 DB가 풀어 줌) / 결제 뒤·발송 전이면 PG 취소 + 줄 취소 + 재고 복원 + 쿠폰 되돌림.
 *      쓴 적립금은 어느 경우든 복원
 *   4) 구매확정: 배송완료 뒤 고객이 (줄 + 주문 같이)
 * 상태를 바꾸는 UPDATE는 모두 "WHERE 상태 = 화면에서 본 값" 조건부 → 0건이면 그사이 다른 쪽이 처리한 것
 */
@Service
public class OrderService {
    public record Line(long productId, int optionSeq, int qty) {}
    public record Receiver(String name, String phone, String zipcode, String road, String detail, String message) {}
    public record Who(Long memberId, String adminId, String ip, boolean system, Long guestId) {
        public Who(Long memberId, String adminId, String ip) { this(memberId, adminId, ip, false, null); }
        public Who(Long memberId, String adminId, String ip, boolean system) { this(memberId, adminId, ip, system, null); }
        /** 자동 처리(결제 기한 취소·자동 구매확정) */
        public static Who auto() { return new Who(null, null, "127.0.0.1", true, null); }
        /** 비회원 (주문 조회 인증을 마친 그 주문만) */
        public static Who guest(long guestId, String ip) { return new Who(null, null, ip, false, guestId); }
        String actor() { return system ? "시스템" : adminId != null ? "관리자" : "고객"; }
    }
    /** 주문서에서 고른 혜택: 상품 쿠폰(카테고리·상품 대상, 한 줄에), 주문 쿠폰(전체 대상, 줄마다 나눔), 쓸 적립금 */
    public record Benefit(Long itemCouponId, Long orderCouponId, long usePoint) {
        public static final Benefit NONE = new Benefit(null, null, 0);
    }
    /** 결제창 입력 */
    public record PayInput(String method, String card, String cardType, int installment, String easy, String carrier, String phone,
                           String bank, String depositor, String receiptType, String receiptNo) {}

    public static final List<String> METHODS = List.of("카드", "간편결제", "휴대폰", "계좌이체", "가상계좌", "무통장입금");
    public static final List<String> EASY_PAYS = List.of("카카오페이", "네이버페이", "토스페이", "페이코");
    public static final List<String> CARRIERS = List.of("SKT", "KT", "LGU+", "알뜰폰");
    static final String PG = "토스페이먼츠";

    private final Db db;
    private final shop.FieldCrypto crypto;

    public OrderService(Db db, shop.FieldCrypto crypto) {
        this.db = db;
        this.crypto = crypto;
    }

    // ── 금액 계산 ─────────────────────────────────────

    /**
     * 주문 금액 계산 (주문서 화면·제출 모두). 할인 순서: 등급 할인 → 상품 쿠폰 → 주문 쿠폰 → 적립금. 모두 줄마다 원 단위 내림,
     * 주문 합계 = 줄 합계 (DB 규칙 -20046). 쓸 수 있는 쿠폰 목록과 각 쿠폰의 할인액도 같이 돌려줌
     */
    public Quote quote(Long memberId, List<Line> lines, String zipcode, Benefit b) {
        Map<String, Object> g;
        if (memberId == null) {   // 비회원: 등급 할인·적립·쿠폰·적립금 없음
            if (b.itemCouponId() != null || b.orderCouponId() != null || b.usePoint() != 0) throw new ShopException("쿠폰·적립금은 회원만 쓸 수 있어요");
            g = new java.util.HashMap<>();
            g.put("GRADE_NAME", null); g.put("DISCOUNT_RATE", BigDecimal.ZERO); g.put("POINT_RATE", BigDecimal.ZERO);
            g.put("FREE_SHIPPING_YN", "N"); g.put("TOTAL_POINT", 0L);
        } else g = db.one("""
                SELECT g.GRADE_NAME, g.DISCOUNT_RATE, g.POINT_RATE, g.FREE_SHIPPING_YN, m.TOTAL_POINT
                  FROM MEMBER m JOIN MEMBER_GRADE g ON g.GRADE_ID = m.GRADE_ID WHERE m.MEMBER_ID = ?""", memberId);
        BigDecimal rate = (BigDecimal) g.get("DISCOUNT_RATE"), pointRate = (BigDecimal) g.get("POINT_RATE");
        Quote q = new Quote((String) g.get("GRADE_NAME"), rate, pointRate);
        q.pointBalance = ((Number) g.get("TOTAL_POINT")).longValue();
        for (Line l : lines) {
            Map<String, Object> p = db.one("""
                    SELECT p.PRODUCT_NAME, p.PRODUCT_STATUS, p.ORIGINAL_PRICE, p.SALE_PRICE, p.CATEGORY_ID, c.PARENT_CATEGORY_ID,
                           o.ADD_PRICE, o.STOCK_QTY, o.OPTION_STATUS, o.COLOR_NAME, o.SIZE_NAME, o.OPTION_CODE, o.PURCHASE_COST,
                           (SELECT IMAGE_URL FROM PRODUCT_IMAGE i WHERE i.PRODUCT_ID = p.PRODUCT_ID AND i.IMAGE_TYPE = '대표' LIMIT 1) IMAGE_URL
                      FROM PRODUCT p JOIN PRODUCT_OPTION o ON o.PRODUCT_ID = p.PRODUCT_ID JOIN CATEGORY c ON c.CATEGORY_ID = p.CATEGORY_ID
                     WHERE p.PRODUCT_ID = ? AND o.OPTION_SEQ = ?""", l.productId(), l.optionSeq());
            if (p == null) throw new ShopException("없는 상품이에요");
            String name = (String) p.get("PRODUCT_NAME");
            if (!"판매중".equals(p.get("PRODUCT_STATUS")) || !"판매중".equals(p.get("OPTION_STATUS")))
                throw new ShopException(name + " (" + p.get("COLOR_NAME") + "/" + p.get("SIZE_NAME") + ")은 지금 팔지 않아요");
            if (((Number) p.get("STOCK_QTY")).intValue() < l.qty())
                throw new ShopException(name + " (" + p.get("COLOR_NAME") + "/" + p.get("SIZE_NAME") + ") 재고가 " + p.get("STOCK_QTY") + "개뿐이에요");
            QLine x = new QLine();
            x.line = l;
            x.name = name;
            x.option = p.get("COLOR_NAME") + " / " + p.get("SIZE_NAME");
            x.optionCode = (String) p.get("OPTION_CODE");
            x.imageUrl = (String) p.get("IMAGE_URL");
            x.addPrice = ((Number) p.get("ADD_PRICE")).longValue();
            x.originalPrice = ((Number) p.get("ORIGINAL_PRICE")).longValue() + x.addPrice;
            x.unitPrice = ((Number) p.get("SALE_PRICE")).longValue() + x.addPrice;
            x.unitCost = ((Number) p.get("PURCHASE_COST")).longValue();
            x.categoryId = ((Number) p.get("CATEGORY_ID")).longValue();
            x.parentCategoryId = p.get("PARENT_CATEGORY_ID") == null ? -1 : ((Number) p.get("PARENT_CATEGORY_ID")).longValue();
            x.amount = x.unitPrice * l.qty();
            x.gradeDiscount = pct(x.amount, rate);
            q.lines.add(x);
            q.productAmount += x.amount;
            q.gradeDiscount += x.gradeDiscount;
        }

        // 쿠폰: 지금 쓸 수 있는(사용가능·기간 안) 회원 쿠폰. 대상(전체 = 주문 쿠폰, 카테고리·상품 = 상품 쿠폰)
        List<Map<String, Object>> owned = memberId == null ? List.of() : db.list("""
                SELECT mc.MEMBER_COUPON_ID, c.COUPON_NAME, c.TARGET_TYPE, c.TARGET_CATEGORY_ID, c.TARGET_PRODUCT_ID, c.STACKABLE_YN,
                       c.DISCOUNT_TYPE, c.DISCOUNT_VALUE, c.MIN_ORDER_AMOUNT, c.MAX_DISCOUNT_AMOUNT, DATE_FORMAT(mc.EXPIRES_AT, '%Y-%m-%d') EXPIRES
                  FROM MEMBER_COUPON mc JOIN COUPON c ON c.COUPON_ID = mc.COUPON_ID
                 WHERE mc.MEMBER_ID = ? AND mc.HOLD_STATUS = '사용가능' AND mc.EXPIRES_AT > NOW() AND mc.ISSUED_AT <= NOW()
                   AND (c.VALID_FROM IS NULL OR c.VALID_FROM <= NOW()) AND (c.VALID_TO IS NULL OR c.VALID_TO > NOW())
                 ORDER BY mc.EXPIRES_AT, mc.MEMBER_COUPON_ID""", memberId);

        // 1) 상품 쿠폰: 대상 줄 중 할인이 가장 큰 한 줄에 (DB: 한 쿠폰은 한 줄에만 -20506, 대상 아닌 줄 -20507)
        CouponOption itemPick = null;
        for (var c : owned) {
            if ("전체".equals(c.get("TARGET_TYPE"))) continue;
            CouponOption o = option(c, "상품");
            int best = -1;
            long bestDc = 0;
            for (int i = 0; i < q.lines.size(); i++) {
                QLine x = q.lines.get(i);
                boolean target = "상품".equals(c.get("TARGET_TYPE"))
                        ? c.get("TARGET_PRODUCT_ID") != null && ((Number) c.get("TARGET_PRODUCT_ID")).longValue() == x.line.productId()
                        : c.get("TARGET_CATEGORY_ID") != null && (((Number) c.get("TARGET_CATEGORY_ID")).longValue() == x.categoryId
                                                                  || ((Number) c.get("TARGET_CATEGORY_ID")).longValue() == x.parentCategoryId);
                if (!target) continue;
                long dc = discount(c, x.amount - x.gradeDiscount);
                if (dc > bestDc) { bestDc = dc; best = i; }
            }
            if (best < 0) o.reason = "적용 대상 상품이 없어요";
            else if (q.productAmount < o.minOrder) o.reason = won(o.minOrder) + " 이상 주문 시";
            else { o.discount = bestDc; o.lineIndex = best; o.target = q.lines.get(best).name; }
            q.itemCoupons.add(o);
            if (b.itemCouponId() != null && b.itemCouponId() == o.id) itemPick = o;
        }
        if (b.itemCouponId() != null) {
            if (itemPick == null) throw new ShopException("고른 상품 쿠폰을 쓸 수 없어요 (이미 썼거나 기간이 지났어요)");
            if (itemPick.reason != null) throw new ShopException("'" + itemPick.name + "' 쿠폰을 쓸 수 없어요: " + itemPick.reason);
            QLine x = q.lines.get(itemPick.lineIndex);
            x.productCoupon = itemPick.discount;
            x.productCouponId = itemPick.id;
            q.itemCouponId = itemPick.id;
            q.itemCouponDiscount = itemPick.discount;
        }

        // 2) 주문 쿠폰: 등급 할인·상품 쿠폰을 뺀 금액에. 줄마다 금액 비율로 나눔
        long base = 0;
        for (QLine x : q.lines) base += x.amount - x.gradeDiscount - x.productCoupon;
        CouponOption orderPick = null;
        for (var c : owned) {
            if (!"전체".equals(c.get("TARGET_TYPE"))) continue;
            CouponOption o = option(c, "주문");
            if (q.productAmount < o.minOrder) o.reason = won(o.minOrder) + " 이상 주문 시";
            else o.discount = discount(c, base);
            q.orderCoupons.add(o);
            if (b.orderCouponId() != null && b.orderCouponId() == o.id) orderPick = o;
        }
        if (b.orderCouponId() != null) {
            if (orderPick == null) throw new ShopException("고른 주문 쿠폰을 쓸 수 없어요 (이미 썼거나 기간이 지났어요)");
            if (orderPick.reason != null) throw new ShopException("'" + orderPick.name + "' 쿠폰을 쓸 수 없어요: " + orderPick.reason);
            if (itemPick != null && !(orderPick.stackable && itemPick.stackable))
                throw new ShopException("'" + (orderPick.stackable ? itemPick.name : orderPick.name) + "' 쿠폰은 다른 쿠폰과 함께 쓸 수 없어요");
            spread(q.lines, orderPick.discount, x -> x.amount - x.gradeDiscount - x.productCoupon, (x, v) -> x.itemCoupon = v);
            q.orderCouponId = orderPick.id;
            q.orderCouponDiscount = orderPick.discount;
        }
        q.couponDiscount = q.itemCouponDiscount + q.orderCouponDiscount;

        // 3) 적립금: 보유 잔액까지, 할인 뒤 상품 금액까지 (DB: 사용적립금 ≤ 상품금액 − 쿠폰 − 등급 할인)
        q.maxPoint = Math.min(q.pointBalance, q.productAmount - q.couponDiscount - q.gradeDiscount);
        long use = Math.max(0, b.usePoint());
        if (use > q.pointBalance) throw new ShopException("보유 적립금(" + won(q.pointBalance) + ")보다 많이 쓸 수 없어요");
        if (use > q.maxPoint) throw new ShopException("적립금은 할인 뒤 상품 금액(" + won(q.maxPoint) + ")까지 쓸 수 있어요");
        spread(q.lines, use, x -> x.amount - x.gradeDiscount - x.productCoupon - x.itemCoupon, (x, v) -> x.usedPoint = v);
        q.usedPoint = use;

        for (QLine x : q.lines) {
            x.payAmount = x.amount - x.gradeDiscount - x.productCoupon - x.itemCoupon - x.usedPoint;
            x.point = pct(x.payAmount, pointRate);
            q.expectedPoint += x.point;
        }

        // 배송비: 기본 정책(최신) · 등급 무료배송 · 기준금액 이상 무료 · 제주/도서산간 추가금
        Map<String, Object> pol = db.one("SELECT BASE_FEE, FREE_THRESHOLD FROM SHIPPING_POLICY WHERE POLICY_TYPE = '기본' AND APPLIED_AT <= NOW() ORDER BY APPLIED_AT DESC LIMIT 1");
        long fee = pol == null ? 3000 : ((Number) pol.get("BASE_FEE")).longValue();
        q.freeThreshold = pol == null ? 50000 : ((Number) pol.get("FREE_THRESHOLD")).longValue();
        if ("Y".equals(g.get("FREE_SHIPPING_YN"))) { q.deliveryFee = 0; q.freeReason = "회원등급"; }
        else if (q.productAmount >= q.freeThreshold) { q.deliveryFee = 0; q.freeReason = "기준금액충족"; }
        else q.deliveryFee = fee;
        if (zipcode != null && zipcode.matches("\\d{5}"))
            q.remoteFee = db.num("""
                    SELECT IFNULL(MAX(EXTRA_FEE), 0) FROM SHIPPING_POLICY
                     WHERE POLICY_TYPE IN ('제주', '도서산간') AND APPLIED_AT <= NOW() AND ? BETWEEN ZIPCODE_FROM AND ZIPCODE_TO""", zipcode);
        q.finalAmount = q.productAmount - q.couponDiscount - q.gradeDiscount - q.usedPoint + q.deliveryFee + q.remoteFee;
        return q;
    }

    private static CouponOption option(Map<String, Object> c, String kind) {
        CouponOption o = new CouponOption();
        o.id = ((Number) c.get("MEMBER_COUPON_ID")).longValue();
        o.name = (String) c.get("COUPON_NAME");
        o.kind = kind;
        o.stackable = "Y".equals(c.get("STACKABLE_YN"));
        o.expires = (String) c.get("EXPIRES");
        o.minOrder = ((Number) c.get("MIN_ORDER_AMOUNT")).longValue();
        long v = ((Number) c.get("DISCOUNT_VALUE")).longValue();
        o.benefit = "정액".equals(c.get("DISCOUNT_TYPE")) ? won(v) + " 할인"
                : v + "% 할인" + (c.get("MAX_DISCOUNT_AMOUNT") != null ? " (최대 " + won(((Number) c.get("MAX_DISCOUNT_AMOUNT")).longValue()) + ")" : "");
        return o;
    }

    /** 쿠폰 할인액: 정액은 그대로, 정률은 내림 후 최대 할인액까지. 어느 쪽이든 대상 금액을 넘지 않음 */
    private static long discount(Map<String, Object> c, long base) {
        long v = ((Number) c.get("DISCOUNT_VALUE")).longValue();
        long dc = "정액".equals(c.get("DISCOUNT_TYPE")) ? v : base * v / 100;
        if (c.get("MAX_DISCOUNT_AMOUNT") != null) dc = Math.min(dc, ((Number) c.get("MAX_DISCOUNT_AMOUNT")).longValue());
        return Math.max(0, Math.min(dc, base));
    }

    /** 금액을 줄마다 비율로 나눔 (내림, 남는 원은 가장 큰 줄에). 줄마다 그 줄 남은 금액을 넘지 않음 */
    private static void spread(List<QLine> lines, long total, ToLongFunction<QLine> room, ObjLongConsumer<QLine> set) {
        int n = lines.size();
        long[] cap = new long[n], part = new long[n];
        long sum = 0;
        for (int i = 0; i < n; i++) { cap[i] = Math.max(0, room.applyAsLong(lines.get(i))); sum += cap[i]; }
        if (total > 0 && sum > 0) {
            long given = 0;
            for (int i = 0; i < n; i++) {
                part[i] = BigDecimal.valueOf(total).multiply(BigDecimal.valueOf(cap[i])).divide(BigDecimal.valueOf(sum), 0, RoundingMode.DOWN).longValue();
                given += part[i];
            }
            long left = total - given;   // 내림으로 남은 원: 금액이 큰 줄부터 자리만큼
            Integer[] order = new Integer[n];
            for (int i = 0; i < n; i++) order[i] = i;
            Arrays.sort(order, (a, c) -> Long.compare(cap[c], cap[a]));
            for (int i : order) {
                if (left == 0) break;
                long add = Math.min(left, cap[i] - part[i]);
                part[i] += add;
                left -= add;
            }
        }
        for (int i = 0; i < n; i++) set.accept(lines.get(i), part[i]);
    }

    private static long pct(long amount, BigDecimal rate) {
        return BigDecimal.valueOf(amount).multiply(rate).divide(BigDecimal.valueOf(100), 0, RoundingMode.DOWN).longValue();
    }

    static String won(long v) { return String.format("%,d원", v); }

    // ── 1) 주문서 제출 ────────────────────────────────

    /** requestKey가 같은 요청이 다시 오면 먼저 만든 주문번호를 돌려줌 (결제 버튼 여러 번) */
    public String place(Who w, List<Line> lines, Receiver r, Benefit b, String entryPath, String channel, String requestKey) {
        if (lines.isEmpty()) throw new ShopException("주문할 상품이 없어요");
        return db.tx(null, w.ip(), () -> {
            Map<String, Object> dup = db.one("SELECT ORDER_NO FROM ORDERS WHERE ORDER_REQUEST_KEY = ?", requestKey);
            if (dup != null) return (String) dup.get("ORDER_NO");
            db.one("SELECT MEMBER_ID FROM MEMBER WHERE MEMBER_ID = ? FOR UPDATE", w.memberId());   // 같은 회원 동시 주문: 적립금·쿠폰을 차례로
            Map<String, Object> m = db.one("SELECT MEMBER_NAME, MEMBER_PHONE, MEMBER_EMAIL FROM MEMBER WHERE MEMBER_ID = ?", w.memberId());
            return insert(w, null, (String) m.get("MEMBER_NAME"), (String) m.get("MEMBER_PHONE"), (String) m.get("MEMBER_EMAIL"),
                    lines, r, b, entryPath, channel, requestKey);
        });
    }

    /**
     * 비회원 주문 (관리자 화면 백엔드 OrderService.createGuest와 같은 규칙): 비회원 1행(휴대폰 인증 Y, 개인정보 파기 예정 5년 뒤)
     * + 비회원휴대전화인증이력(주문전·성공) + 주문을 한 트랜잭션. 등급 할인·적립·쿠폰·적립금 없음.
     * DB가 다시 확인: 휴대전화 인증을 끝낸 비회원만 주문 -20511, 비회원 하나는 주문 하나. 돌려주는 값 = {주문번호, 비회원ID}
     */
    public Object[] placeGuest(String ip, shop.auth.PhoneCode.Attempt verified, String name, String email, List<Line> lines, Receiver r,
                               String entryPath, String channel, String requestKey) {
        if (lines.isEmpty()) throw new ShopException("주문할 상품이 없어요");
        String nm = name == null ? "" : name.trim();
        if (nm.isEmpty() || nm.length() > 50) throw new ShopException("주문하시는 분 이름을 확인해 주세요");
        String em = email == null || email.isBlank() ? null : email.trim();
        if (em != null && (em.length() > 100 || !em.matches("[^@\\s]+@[^@\\s]+\\.[^@\\s]+"))) throw new ShopException("이메일 주소를 확인해 주세요");
        return db.tx(null, ip, () -> {
            Map<String, Object> dup = db.one("""
                    SELECT o.ORDER_NO, o.GUEST_ID FROM ORDERS o JOIN GUEST g ON g.GUEST_ID = o.GUEST_ID WHERE o.ORDER_REQUEST_KEY = ? AND g.GUEST_PHONE = ?""",
                    requestKey, verified.phone());
            if (dup != null) return new Object[]{dup.get("ORDER_NO"), ((Number) dup.get("GUEST_ID")).longValue()};
            db.update("""
                    INSERT INTO GUEST (GUEST_STATUS, GUEST_NAME, GUEST_PHONE, GUEST_EMAIL, PHONE_VERIFIED_YN, PHONE_VERIFIED_AT, PHONE_AUTH_TX_ID,
                                       PRIVACY_PURGE_DATE, CREATED_BY, UPDATED_BY)
                    VALUES ('주문진행', ?, ?, ?, 'Y', ?, ?, CURDATE() + INTERVAL 5 YEAR, 'GUEST', 'GUEST')""",
                    nm, verified.phone(), em, verified.verifiedAt(), verified.txId());
            long guestId = db.num("SELECT LAST_INSERT_ID()");
            db.update("""
                    INSERT INTO GUEST_PHONE_AUTH (GUEST_ID, AUTH_PURPOSE, AUTH_METHOD, SUCCESS_YN, REQUESTED_AT, VERIFIED_AT, EXPIRES_AT, ATTEMPT_COUNT, PROVIDER_TX_ID, ACCESS_IP, CREATED_BY)
                    VALUES (?, '주문전', 'SMS_OTP', 'Y', ?, ?, ?, ?, ?, ?, 'GUEST')""",
                    guestId, verified.sentAt(), verified.verifiedAt(), verified.expiresAt(), verified.tries(), verified.txId(), ip);
            String no = insert(Who.guest(guestId, ip), guestId, nm, verified.phone(), em, lines, r, Benefit.NONE, entryPath, channel, requestKey);
            return new Object[]{no, guestId};
        });
    }

    /** 주문·상품 줄·결제(미결제)·이력·쿠폰 예약·적립금 사용 (트랜잭션 안에서) */
    private String insert(Who w, Long guestId, String ordererName, String phone, String email, List<Line> lines, Receiver r, Benefit b,
                          String entryPath, String channel, String requestKey) {
        {
            Quote q = quote(w.memberId(), lines, r.zipcode(), b);
            Object terms = db.one("SELECT TERMS_ID FROM TERMS WHERE TERMS_TYPE = '주문고지' AND TERMS_STATUS = '시행중' ORDER BY TERMS_VERSION DESC LIMIT 1").get("TERMS_ID");
            String no = db.jdbc.queryForObject("SELECT CONCAT(DATE_FORMAT(NOW(), '%Y%m%d'), '-', LPAD(NEXTVAL('SEQ_WEB_ORDER_NO'), 6, '0'))", String.class);
            db.update("""
                    INSERT INTO ORDERS (ORDER_NO, ORDER_REQUEST_KEY, ORDER_STATUS, STATUS_CHANGED_AT, ORDERED_AT, PAYMENT_DUE_AT, ENTRY_PATH, ORDER_CHANNEL, ORDER_IP,
                                        GUEST_ID, MEMBER_ID, ORDERER_NAME, ORDERER_PHONE_ENC, ORDERER_PHONE_HASH, ORDERER_EMAIL_ENC, ORDERER_EMAIL_HASH,
                                        GRADE_NAME, GRADE_DISCOUNT_RATE, POINT_RATE, PRODUCT_AMOUNT, ORDER_COUPON_ID, COUPON_DISCOUNT, GRADE_DISCOUNT, USED_POINT,
                                        DELIVERY_FEE, FREE_SHIPPING_REASON, REMOTE_AREA_FEE, FINAL_AMOUNT, EXPECTED_POINT,
                                        RECEIVER_NAME, RECEIVER_PHONE, RECEIPT_METHOD, ZIPCODE, ROAD_ADDRESS, ADDRESS_DETAIL, DELIVERY_MESSAGE,
                                        ORDER_CONFIRM_AGREED_AT, TERMS_ID, MINOR_YN)
                    VALUES (?, ?, '주문접수', NOW(), NOW(), NOW() + INTERVAL 1 DAY, ?, ?, ?,  ?, ?, ?, ?, ?, ?, ?,  ?, ?, ?, ?, ?, ?, ?, ?,  ?, ?, ?, ?, ?,
                            ?, ?, '택배', ?, ?, ?, ?,  NOW(), ?, 'N')""",
                    no, requestKey, entryPath, channel, w.ip(),
                    guestId, w.memberId(), ordererName, crypto.encrypt(phone), crypto.phoneHash(phone),
                    crypto.encrypt(email), crypto.emailHash(email),
                    q.gradeName, q.gradeRate, q.pointRate, q.productAmount, q.orderCouponId, q.couponDiscount, q.gradeDiscount, q.usedPoint,
                    q.deliveryFee, q.freeReason, q.remoteFee, q.finalAmount, q.expectedPoint,
                    r.name(), r.phone(), r.zipcode(), r.road(), r.detail(), r.message(), terms);
            int code = 0;
            for (QLine l : q.lines) {
                db.update("""
                        INSERT INTO ORDER_DETAIL (ORDER_NO, ORDER_CODE, PRODUCT_ID, OPTION_SEQ, ITEM_STATUS, ITEM_STATUS_CHANGED_AT, PRODUCT_NAME, OPTION_NAME, OPTION_CODE, IMAGE_URL,
                                                  ORIGINAL_PRICE, OPTION_ADD_PRICE, SALE_PRICE, UNIT_COST, QUANTITY, ITEM_AMOUNT, BONUS_YN, MEMBER_COUPON_ID,
                                                  PRODUCT_COUPON_DISCOUNT, ITEM_COUPON_DISCOUNT, ITEM_GRADE_DISCOUNT, ITEM_USED_POINT, ITEM_PAY_AMOUNT, ITEM_POINT,
                                                  CANCELED_QTY, RETURNED_QTY, EXCHANGED_QTY)
                        VALUES (?, ?, ?, ?, '정상', NOW(), ?, ?, ?, ?,  ?, ?, ?, ?, ?, ?, 'N', ?,  ?, ?, ?, ?, ?, ?,  0, 0, 0)""",
                        no, ++code, l.line.productId(), l.line.optionSeq(), l.name, l.option, l.optionCode, l.imageUrl,
                        l.originalPrice, l.addPrice, l.unitPrice, l.unitCost, l.line.qty(), l.amount, l.productCouponId,
                        l.productCoupon, l.itemCoupon, l.gradeDiscount, l.usedPoint, l.payAmount, l.point);
            }
            db.update("INSERT INTO PAYMENT (PAYMENT_ID, ORDER_NO, PAY_STATUS) VALUES (?, ?, '미결제')", db.next("SEQ_WEB_PAYMENT"), no);
            history(w, no, null, "주문접수", "주문서 제출");
            // 쿠폰은 결제 기한까지 이 주문에 잡아 둠 (예약중 → 결제되면 사용완료, 주문취소면 DB가 사용가능으로)
            for (Long id : new Long[] { q.itemCouponId, q.orderCouponId }) {
                if (id == null) continue;
                if (db.update("""
                        UPDATE MEMBER_COUPON SET HOLD_STATUS = '예약중', RESERVED_ORDER_NO = ?, RESERVED_UNTIL = (SELECT PAYMENT_DUE_AT FROM ORDERS WHERE ORDER_NO = ?),
                               UPDATED_BY = 'WEB', UPDATED_AT = NOW()
                         WHERE MEMBER_COUPON_ID = ? AND MEMBER_ID = ? AND HOLD_STATUS = '사용가능'""", no, no, id, w.memberId()) == 0)
                    throw new ShopException("그사이 쿠폰을 다른 주문에 썼어요. 다시 골라 주세요");
            }
            if (q.usedPoint > 0) usePoint(w.memberId(), no, q.usedPoint);
            return no;
        }
    }

    /** 적립금 사용: 사용 1행 + 먼저 소멸될 적립부터 차감 상세 (DB: 잔액 -20316, 차감 합계 -20302) */
    private void usePoint(long memberId, String orderNo, long use) {
        long bal = db.num("SELECT IFNULL(SUM(POINT_AMOUNT), 0) FROM POINT_HISTORY WHERE MEMBER_ID = ? AND POINT_TYPE <> '적립예정'", memberId);
        if (bal < use) throw new ShopException("적립금 잔액이 부족해요 (" + won(bal) + ")");
        long useId = db.next("SEQ_WEB_POINT_HISTORY");
        db.update("""
                INSERT INTO POINT_HISTORY (POINT_HISTORY_ID, MEMBER_ID, ORDER_NO, POINT_TYPE, POINT_AMOUNT, BALANCE_AFTER, REASON, OCCURRED_AT, CREATED_BY, UPDATED_BY)
                VALUES (?, ?, ?, '사용', ?, ?, '주문 사용', NOW(), 'WEB', 'WEB')""", useId, memberId, orderNo, -use, bal - use);
        long left = use;
        for (var s : db.list("""
                SELECT h.POINT_HISTORY_ID, h.POINT_AMOUNT - IFNULL((SELECT SUM(u.DEDUCT_AMOUNT) FROM POINT_USE_DETAIL u WHERE u.SOURCE_POINT_HISTORY_ID = h.POINT_HISTORY_ID), 0) LEFT_AMT
                  FROM POINT_HISTORY h
                 WHERE h.MEMBER_ID = ? AND h.POINT_TYPE IN ('적립', '복원') AND (h.EXPIRE_DATE IS NULL OR h.EXPIRE_DATE > NOW())
                HAVING LEFT_AMT > 0 ORDER BY h.EXPIRE_DATE IS NULL, h.EXPIRE_DATE, h.POINT_HISTORY_ID""", memberId)) {
            if (left == 0) break;
            long take = Math.min(left, ((Number) s.get("LEFT_AMT")).longValue());
            db.update("""
                    INSERT INTO POINT_USE_DETAIL (POINT_USE_DETAIL_ID, USE_POINT_HISTORY_ID, SOURCE_POINT_HISTORY_ID, DEDUCT_AMOUNT, PROCESSED_AT, CREATED_BY, UPDATED_BY)
                    VALUES (?, ?, ?, ?, NOW(), 'WEB', 'WEB')""", db.next("SEQ_WEB_POINT_USE"), useId, s.get("POINT_HISTORY_ID"), take);
            left -= take;
        }
        if (left > 0) throw new ShopException("차감할 적립 내역이 부족해요 (고객센터 확인)");
    }

    /** 취소한 주문에 쓴 적립금 되돌림 (복원, 원래 적립의 소멸일 그대로) */
    private void restorePoint(Object memberId, String orderNo) {
        long used = db.num("SELECT IFNULL(-SUM(POINT_AMOUNT), 0) FROM POINT_HISTORY WHERE ORDER_NO = ? AND POINT_TYPE = '사용'", orderNo)
                - db.num("SELECT IFNULL(SUM(POINT_AMOUNT), 0) FROM POINT_HISTORY WHERE ORDER_NO = ? AND POINT_TYPE = '복원'", orderNo);
        if (used <= 0) return;
        long bal = db.num("SELECT IFNULL(SUM(POINT_AMOUNT), 0) FROM POINT_HISTORY WHERE MEMBER_ID = ? AND POINT_TYPE <> '적립예정'", memberId);
        Object expire = db.one("""
                SELECT IFNULL(MAX(s.EXPIRE_DATE), NOW() + INTERVAL 1 YEAR) EXP
                  FROM POINT_HISTORY u JOIN POINT_USE_DETAIL d ON d.USE_POINT_HISTORY_ID = u.POINT_HISTORY_ID
                  JOIN POINT_HISTORY s ON s.POINT_HISTORY_ID = d.SOURCE_POINT_HISTORY_ID
                 WHERE u.ORDER_NO = ? AND u.POINT_TYPE = '사용'""", orderNo).get("EXP");
        db.update("""
                INSERT INTO POINT_HISTORY (POINT_HISTORY_ID, MEMBER_ID, ORDER_NO, POINT_TYPE, POINT_AMOUNT, BALANCE_AFTER, REASON, OCCURRED_AT, EXPIRE_DATE, CREATED_BY, UPDATED_BY)
                VALUES (?, ?, ?, '복원', ?, ?, '주문취소 복원', NOW(), ?, 'WEB', 'WEB')""",
                db.next("SEQ_WEB_POINT_HISTORY"), memberId, orderNo, used, bal + used, expire);
    }

    // ── 2) 결제 ─────────────────────────────────────

    /**
     * 결제 (데모: PG 대신 이 프로그램이 바로 응답). 카드·간편결제·휴대폰·계좌이체는 승인 → 주문 완료까지 한 트랜잭션.
     * 가상계좌·무통장입금은 승인대기만 만들고 주문접수 그대로 (입금 확인 때 완료). 0원 주문은 결제상세 없이 바로 완료
     * @return true면 결제 완료, false면 입금 대기
     */
    public boolean pay(Who w, String orderNo, PayInput in) {
        return db.tx(null, w.ip(), () -> {
            Map<String, Object> o = lockOrder(orderNo, w);
            long amount = ((Number) o.get("FINAL_AMOUNT")).longValue(), payId = ((Number) o.get("PAYMENT_ID")).longValue();
            if (db.num("SELECT COUNT(*) FROM PAYMENT_DETAIL WHERE PAYMENT_ID = ? AND APPROVAL_STATUS IN ('승인대기', '승인요청')", payId) > 0)
                throw new ShopException("입금을 기다리는 결제가 있어요. 결제수단을 바꾸려면 '결제수단 변경'을 눌러 주세요");
            if (amount == 0) {
                complete(orderNo, payId);
                return true;
            }
            String method = in.method();
            if (!METHODS.contains(method)) throw new ShopException("결제수단을 골라 주세요");
            long pd = db.next("SEQ_WEB_PAYMENT_DETAIL");
            String approval = String.format("%08d", (pd * 7919) % 100000000), tid = "DEMO-" + method + "-" + pd;
            switch (method) {
                case "카드" -> {
                    if (in.card() == null || in.card().isBlank()) throw new ShopException("카드사를 골라 주세요");
                    boolean check = "체크".equals(in.cardType());
                    int months = check ? 0 : Math.max(0, in.installment());
                    if (months > 0 && amount < 50000) throw new ShopException("할부는 5만원 이상 결제할 때만 돼요");
                    String free = months >= 2 && months <= 3 ? "Y" : "N";    // 2~3개월 무이자 (데모 행사)
                    db.update("""
                            INSERT INTO PAYMENT_DETAIL (PAYMENT_DETAIL_ID, IDEMPOTENCY_KEY, PAYMENT_ID, PAY_METHOD, PG_PROVIDER, PAY_AMOUNT, REQUEST_IP, APPROVAL_STATUS,
                                                        CARD_COMPANY_CODE, CARD_TYPE, MASKED_CARD_NO, APPROVAL_NO, INSTALLMENT_MONTHS, INTEREST_FREE_YN, PARTIAL_CANCELABLE_YN, PG_TID, APPROVED_AT)
                            VALUES (?, ?, ?, '카드', ?, ?, ?, '승인', ?, ?, ?, ?, ?, ?, 'Y', ?, NOW())""",
                            pd, "WEB-" + pd, payId, PG, amount, w.ip(), in.card(), check ? "체크" : "신용",
                            "5365-10**-****-" + String.format("%04d", pd % 10000), approval, months, free, tid);
                }
                case "간편결제" -> {
                    if (!EASY_PAYS.contains(in.easy())) throw new ShopException("간편결제 서비스를 골라 주세요");
                    db.update("""
                            INSERT INTO PAYMENT_DETAIL (PAYMENT_DETAIL_ID, IDEMPOTENCY_KEY, PAYMENT_ID, PAY_METHOD, PG_PROVIDER, EASY_PAY_PROVIDER, PAY_AMOUNT, REQUEST_IP,
                                                        APPROVAL_STATUS, APPROVAL_NO, PARTIAL_CANCELABLE_YN, PG_TID, APPROVED_AT)
                            VALUES (?, ?, ?, '간편결제', ?, ?, ?, ?, '승인', ?, 'Y', ?, NOW())""",
                            pd, "WEB-" + pd, payId, PG, in.easy(), amount, w.ip(), approval, tid);
                }
                case "휴대폰" -> {
                    if (!CARRIERS.contains(in.carrier())) throw new ShopException("통신사를 골라 주세요");
                    String digits = in.phone() == null ? "" : in.phone().replaceAll("\\D", "");
                    if (!digits.matches("01\\d{8,9}")) throw new ShopException("휴대폰 번호를 확인해 주세요");
                    if (amount > 1_000_000) throw new ShopException("휴대폰 결제는 100만원까지예요");
                    db.update("""
                            INSERT INTO PAYMENT_DETAIL (PAYMENT_DETAIL_ID, IDEMPOTENCY_KEY, PAYMENT_ID, PAY_METHOD, PG_PROVIDER, PAY_AMOUNT, REQUEST_IP,
                                                        APPROVAL_STATUS, APPROVAL_NO, MOBILE_CARRIER, MASKED_PHONE_NO, PARTIAL_CANCELABLE_YN, PG_TID, APPROVED_AT)
                            VALUES (?, ?, ?, '휴대폰', ?, ?, ?, '승인', ?, ?, ?, 'N', ?, NOW())""",
                            pd, "WEB-" + pd, payId, PG, amount, w.ip(), approval, in.carrier(),
                            digits.substring(0, 3) + "-****-" + digits.substring(digits.length() - 4), tid);
                }
                case "계좌이체" -> db.update("""
                        INSERT INTO PAYMENT_DETAIL (PAYMENT_DETAIL_ID, IDEMPOTENCY_KEY, PAYMENT_ID, PAY_METHOD, PG_PROVIDER, PAY_AMOUNT, REQUEST_IP,
                                                    APPROVAL_STATUS, APPROVAL_NO, PARTIAL_CANCELABLE_YN, PG_TID, APPROVED_AT)
                        VALUES (?, ?, ?, '계좌이체', ?, ?, ?, '승인', ?, 'Y', ?, NOW())""",
                        pd, "WEB-" + pd, payId, PG, amount, w.ip(), approval, tid);
                case "가상계좌" -> {
                    if (in.bank() == null || in.bank().isBlank()) throw new ShopException("입금할 은행을 골라 주세요");
                    String depositor = need(in.depositor(), "입금자명을 적어 주세요");
                    db.update("""
                            INSERT INTO PAYMENT_DETAIL (PAYMENT_DETAIL_ID, IDEMPOTENCY_KEY, PAYMENT_ID, PAY_METHOD, PG_PROVIDER, PAY_AMOUNT, REQUEST_IP,
                                                        APPROVAL_STATUS, DEPOSIT_BANK_CODE, DEPOSIT_ACCOUNT_NO, DEPOSITOR_NAME, PARTIAL_CANCELABLE_YN)
                            VALUES (?, ?, ?, '가상계좌', ?, ?, ?, '승인대기', ?, ?, ?, 'N')""",
                            pd, "WEB-" + pd, payId, PG, amount, w.ip(), in.bank(), "79" + String.format("%012d", pd * 104729 % 1_000_000_000_000L), depositor);
                }
                case "무통장입금" -> {
                    String depositor = need(in.depositor(), "입금자명을 적어 주세요");
                    Map<String, Object> acct = db.one("SELECT BANK_ACCOUNT_ID FROM BANK_ACCOUNT WHERE ACCOUNT_STATUS = '사용중' ORDER BY DISPLAY_ORDER LIMIT 1");
                    if (acct == null) throw new ShopException("지금은 무통장입금을 받을 계좌가 없어요");
                    db.update("""
                            INSERT INTO PAYMENT_DETAIL (PAYMENT_DETAIL_ID, IDEMPOTENCY_KEY, PAYMENT_ID, PAY_METHOD, PAY_AMOUNT, REQUEST_IP, APPROVAL_STATUS, BANK_ACCOUNT_ID, DEPOSITOR_NAME)
                            VALUES (?, ?, ?, '무통장입금', ?, ?, '승인대기', ?, ?)""",
                            pd, "WEB-" + pd, payId, amount, w.ip(), acct.get("BANK_ACCOUNT_ID"), depositor);
                }
                default -> throw new ShopException("결제수단을 골라 주세요");
            }
            // 현금영수증 (계좌이체·가상계좌·무통장입금)
            if (Set.of("계좌이체", "가상계좌", "무통장입금").contains(method) && in.receiptType() != null && !in.receiptType().isBlank()) {
                String no = in.receiptNo() == null ? "" : in.receiptNo().replaceAll("\\D", "");
                if (no.length() < 10) throw new ShopException("현금영수증 번호(휴대폰·사업자번호)를 확인해 주세요");
                String type = "지출증빙".equals(in.receiptType()) ? "현금영수증지출증빙" : "현금영수증소득공제";
                db.update("UPDATE PAYMENT SET RECEIPT_TYPE = ?, RECEIPT_ID_NO = ? WHERE PAYMENT_ID = ?",
                        type, no.substring(0, 3) + "****" + no.substring(no.length() - 4), payId);
            }
            if (Set.of("가상계좌", "무통장입금").contains(method)) return false;
            complete(orderNo, payId);
            return true;
        });
    }

    /** 가상계좌 입금 (데모: 은행 입금 알림이 온 것처럼). 승인대기 → 승인 → 주문 완료 */
    public void vbankDeposit(Who w, String orderNo) {
        db.txRun(null, w.ip(), () -> {
            Map<String, Object> o = lockOrder(orderNo, w);
            Map<String, Object> d = db.one("SELECT PAYMENT_DETAIL_ID, PAY_AMOUNT FROM PAYMENT_DETAIL WHERE PAYMENT_ID = ? AND PAY_METHOD = '가상계좌' AND APPROVAL_STATUS = '승인대기'", o.get("PAYMENT_ID"));
            if (d == null) throw new ShopException("입금을 기다리는 가상계좌가 없어요");
            db.update("""
                    UPDATE PAYMENT_DETAIL SET APPROVAL_STATUS = '승인', APPROVED_AT = NOW(), DEPOSITED_AMOUNT = PAY_AMOUNT, PG_TID = ?, APPROVAL_NO = ?
                     WHERE PAYMENT_DETAIL_ID = ? AND APPROVAL_STATUS = '승인대기'""",
                    "DEMO-가상계좌-" + d.get("PAYMENT_DETAIL_ID"), "VB" + d.get("PAYMENT_DETAIL_ID"), d.get("PAYMENT_DETAIL_ID"));
            complete(orderNo, ((Number) o.get("PAYMENT_ID")).longValue());
        });
    }

    /** 입금 대기 결제를 접고 다른 수단으로 (승인대기 → 실패·사용자취소). 실패 5번이면 DB가 더 못 하게 막음 (-20017) */
    public void resetPending(Who w, String orderNo) {
        db.txRun(null, w.ip(), () -> {
            Map<String, Object> o = lockOrder(orderNo, w);
            failPending(o.get("PAYMENT_ID"), "결제수단 변경");
        });
    }

    private void failPending(Object paymentId, String reason) {
        db.update("""
                UPDATE PAYMENT_DETAIL SET APPROVAL_STATUS = '실패', FAIL_TYPE = '사용자취소', FAIL_REASON = ?
                 WHERE PAYMENT_ID = ? AND APPROVAL_STATUS = '승인대기'""", reason, paymentId);
    }

    /** 주문을 잠그고 결제할 수 있는 상태인지 확인 */
    private Map<String, Object> lockOrder(String orderNo, Who w) {
        Map<String, Object> o = db.one("""
                SELECT o.ORDER_STATUS, o.FINAL_AMOUNT, o.MEMBER_ID, o.GUEST_ID, o.PAYMENT_DUE_AT < NOW() EXPIRED, p.PAYMENT_ID, p.PAY_STATUS
                  FROM ORDERS o JOIN PAYMENT p ON p.ORDER_NO = o.ORDER_NO WHERE o.ORDER_NO = ? FOR UPDATE""", orderNo);
        mine(o, w);
        if (!"주문접수".equals(o.get("ORDER_STATUS")) || !"미결제".equals(o.get("PAY_STATUS")))
            throw new ShopException("이미 결제했거나 취소된 주문이에요");
        if (((Number) o.get("EXPIRED")).intValue() == 1) throw new ShopException("결제 기한이 지났어요. 다시 주문해 주세요");
        return o;
    }

    /** 결제가 끝난 뒤 한 번에: 결제완료 → 상품준비중(이력은 DB) → 재고 차감 → 배송 1행 → 쿠폰 사용완료 */
    private void complete(String orderNo, long payId) {
        if (db.update("UPDATE PAYMENT SET PAY_STATUS = '결제완료', PAID_AT = NOW() WHERE PAYMENT_ID = ? AND PAY_STATUS = '미결제'", payId) == 0)
            throw new ShopException("그사이 결제 상태가 바뀌었어요");
        if (db.update("UPDATE ORDERS SET ORDER_STATUS = '상품준비중', STATUS_CHANGED_AT = NOW() WHERE ORDER_NO = ? AND ORDER_STATUS = '주문접수'", orderNo) == 0)
            throw new ShopException("그사이 주문 상태가 바뀌었어요");
        for (var d : db.list("SELECT ORDER_CODE, PRODUCT_ID, OPTION_SEQ, QUANTITY, PRODUCT_NAME FROM ORDER_DETAIL WHERE ORDER_NO = ? ORDER BY ORDER_CODE", orderNo)) {
            long stock = db.num("SELECT STOCK_QTY FROM PRODUCT_OPTION WHERE PRODUCT_ID = ? AND OPTION_SEQ = ? FOR UPDATE", d.get("PRODUCT_ID"), d.get("OPTION_SEQ"));
            int qty = ((Number) d.get("QUANTITY")).intValue();
            if (stock < qty) throw new ShopException(d.get("PRODUCT_NAME") + " 재고가 그사이 부족해졌어요 (남은 " + stock + "개). 결제는 취소됐어요");
            stockHistory(d.get("PRODUCT_ID"), d.get("OPTION_SEQ"), "주문차감", -qty, stock - qty, orderNo, d.get("ORDER_CODE"));
        }
        db.update("""
                INSERT INTO SHIPMENT (SHIPMENT_ID, ORDER_NO, RECEIVER_NAME, RECEIVER_PHONE, RECEIPT_METHOD, ZIPCODE, ROAD_ADDRESS, ADDRESS_DETAIL, DELIVERY_MESSAGE, PROMISED_SHIP_DATE)
                SELECT ?, ORDER_NO, RECEIVER_NAME, RECEIVER_PHONE, RECEIPT_METHOD, ZIPCODE, ROAD_ADDRESS, ADDRESS_DETAIL, DELIVERY_MESSAGE, CURDATE() + INTERVAL 2 DAY
                  FROM ORDERS WHERE ORDER_NO = ?""", db.next("SEQ_WEB_SHIPMENT"), orderNo);
        // 쿠폰 사용완료 (DB: 결제가 성공한 뒤에만 -20516). 예전 사용취소일시는 지움 (사용취소 ≥ 사용일시 규칙)
        db.update("""
                UPDATE MEMBER_COUPON SET HOLD_STATUS = '사용완료', USED_AT = NOW(), USE_CANCELED_AT = NULL, RESERVED_ORDER_NO = NULL, RESERVED_UNTIL = NULL,
                       UPDATED_BY = 'WEB', UPDATED_AT = NOW()
                 WHERE RESERVED_ORDER_NO = ? AND HOLD_STATUS = '예약중'""", orderNo);
    }

    // ── 3) 취소 ─────────────────────────────────────

    /** 주문 전체 취소 (고객 또는 관리자). 발송을 시작했으면 취소가 아니라 반품으로 */
    public void cancel(Who w, String orderNo, String reason) {
        db.txRun(w.adminId(), w.ip(), () -> {
            Map<String, Object> o = db.one("""
                    SELECT o.ORDER_STATUS, o.FINAL_AMOUNT, o.MEMBER_ID, o.GUEST_ID, o.ORDER_COUPON_ID, p.PAYMENT_ID, p.PAY_STATUS
                      FROM ORDERS o JOIN PAYMENT p ON p.ORDER_NO = o.ORDER_NO WHERE o.ORDER_NO = ? FOR UPDATE""", orderNo);
            mine(o, w);
            String st = (String) o.get("ORDER_STATUS");
            String type = w.system() ? "결제기한초과" : w.adminId() != null ? "관리자취소" : "고객취소";
            if ("주문접수".equals(st)) {                                   // 결제 전: 뺀 재고·결제 없음. 예약 쿠폰은 DB(TRG_ORDERS_CANCEL_COUPON)가 풀어 줌
                failPending(o.get("PAYMENT_ID"), "주문 취소");
                if (db.update("UPDATE ORDERS SET ORDER_STATUS = '주문취소', CANCEL_TYPE = ?, CANCELED_AT = NOW(), STATUS_CHANGED_AT = NOW() WHERE ORDER_NO = ? AND ORDER_STATUS = '주문접수'", type, orderNo) == 0)
                    throw new ShopException("그사이 주문 상태가 바뀌었어요");
                history(w, orderNo, "주문접수", "주문취소", reason);
                restorePoint(o.get("MEMBER_ID"), orderNo);
                return;
            }
            if (!"상품준비중".equals(st)) throw new ShopException("'" + st + "' 상태라 취소할 수 없어요 (발송 뒤에는 반품으로)");
            if (db.num("SELECT COUNT(*) FROM DISPATCH d JOIN SHIPMENT s ON s.SHIPMENT_ID = d.SHIPMENT_ID WHERE s.ORDER_NO = ? AND d.SHIPMENT_STATUS <> '배송취소'", orderNo) > 0)
                throw new ShopException("이미 발송 준비를 시작했어요. 관리자에게 문의해 주세요");
            Map<String, Object> pd = db.one("SELECT PAYMENT_DETAIL_ID, PAY_METHOD FROM PAYMENT_DETAIL WHERE PAYMENT_ID = ? AND APPROVAL_STATUS = '승인' ORDER BY PAYMENT_DETAIL_ID LIMIT 1", o.get("PAYMENT_ID"));
            if (pd != null) {
                if (Set.of("가상계좌", "무통장입금").contains(pd.get("PAY_METHOD")))
                    throw new ShopException("무통장입금·가상계좌로 결제한 주문은 환불 계좌 본인 확인이 필요해요. 고객센터(1588-0000)에서 취소해 드려요");
                // PG 결제 전액 취소 (데모: 바로 완료)
                long pc = db.next("SEQ_WEB_PAYMENT_CANCEL");
                db.update("""
                        INSERT INTO PAYMENT_CANCEL (PAYMENT_CANCEL_ID, CANCEL_REQUEST_KEY, PAYMENT_DETAIL_ID, CANCEL_TYPE, CANCEL_REASON, CANCEL_REQUESTED_BY, CANCEL_METHOD,
                                                    CANCEL_AMOUNT, CANCEL_STATUS, PG_CANCEL_TID, CANCELED_AT)
                        VALUES (?, ?, ?, '주문취소', ?, ?, 'PG취소', ?, '완료', ?, NOW())""",
                        pc, "WEB-CK-" + pc, pd.get("PAYMENT_DETAIL_ID"), reason, w.actor(), o.get("FINAL_AMOUNT"), "DEMO-CANCEL-" + pc);
            }
            db.update("UPDATE PAYMENT SET PAY_STATUS = '결제취소' WHERE PAYMENT_ID = ?", o.get("PAYMENT_ID"));
            for (var d : db.list("SELECT ORDER_CODE, PRODUCT_ID, OPTION_SEQ, QUANTITY - CANCELED_QTY LEFT_QTY FROM ORDER_DETAIL WHERE ORDER_NO = ? ORDER BY ORDER_CODE", orderNo)) {
                int left = ((Number) d.get("LEFT_QTY")).intValue();
                if (left <= 0) continue;
                db.update("UPDATE ORDER_DETAIL SET CANCELED_QTY = QUANTITY, ITEM_STATUS = '취소', ITEM_STATUS_CHANGED_AT = NOW() WHERE ORDER_NO = ? AND ORDER_CODE = ?", orderNo, d.get("ORDER_CODE"));
                long stock = db.num("SELECT STOCK_QTY FROM PRODUCT_OPTION WHERE PRODUCT_ID = ? AND OPTION_SEQ = ? FOR UPDATE", d.get("PRODUCT_ID"), d.get("OPTION_SEQ"));
                stockHistory(d.get("PRODUCT_ID"), d.get("OPTION_SEQ"), "주문취소복원", left, stock + left, orderNo, d.get("ORDER_CODE"));
            }
            if (db.update("UPDATE ORDERS SET ORDER_STATUS = '주문취소', CANCEL_TYPE = ?, CANCELED_AT = NOW(), STATUS_CHANGED_AT = NOW() WHERE ORDER_NO = ? AND ORDER_STATUS = '상품준비중'", type, orderNo) == 0)
                throw new ShopException("그사이 주문 상태가 바뀌었어요");
            history(w, orderNo, "상품준비중", "주문취소", reason);
            // 쓴 쿠폰 되돌림: 기간이 남았으면 사용가능(사용취소), 지났으면 만료
            db.update("""
                    UPDATE MEMBER_COUPON SET HOLD_STATUS = IF(EXPIRES_AT >= NOW(), '사용가능', '만료'), USE_CANCELED_AT = NOW(), UPDATED_BY = ?, UPDATED_AT = NOW()
                     WHERE HOLD_STATUS = '사용완료' AND (MEMBER_COUPON_ID = ? OR MEMBER_COUPON_ID IN (SELECT MEMBER_COUPON_ID FROM ORDER_DETAIL WHERE ORDER_NO = ? AND MEMBER_COUPON_ID IS NOT NULL))""",
                    w.adminId() != null ? w.adminId() : "WEB", o.get("ORDER_COUPON_ID"), orderNo);
            restorePoint(o.get("MEMBER_ID"), orderNo);
        });
    }

    /** 4) 구매확정 (배송완료 뒤). 정상 줄 확정일시 + 주문 구매확정 */
    /** 구매확정 (고객이 누르거나, 배송완료 7일 뒤 자동). 확정하면 남은 상품 줄의 적립 예정액을 적립금으로 */
    public void confirm(Who w, String orderNo) {
        db.txRun(null, w.ip(), () -> {
            Map<String, Object> o = db.one("SELECT ORDER_STATUS, MEMBER_ID, GUEST_ID FROM ORDERS WHERE ORDER_NO = ? FOR UPDATE", orderNo);
            mine(o, w);
            if (!"배송완료".equals(o.get("ORDER_STATUS"))) throw new ShopException("배송완료된 주문만 구매확정할 수 있어요");
            if (db.num("SELECT COUNT(*) FROM CLAIM WHERE ORDER_NO = ? AND CLAIM_STATUS IN ('접수', '승인', '회수중')", orderNo) > 0)
                throw new ShopException("진행 중인 교환·반품 신청이 있어요. 끝난 뒤 구매확정할 수 있어요");
            db.update("""
                    UPDATE ORDER_DETAIL SET ITEM_CONFIRMED_AT = NOW()
                     WHERE ORDER_NO = ? AND ITEM_CONFIRMED_AT IS NULL AND QUANTITY > CANCELED_QTY + RETURNED_QTY""", orderNo);
            db.update("UPDATE ORDERS SET ORDER_STATUS = '구매확정', CONFIRMED_AT = NOW(), STATUS_CHANGED_AT = NOW() WHERE ORDER_NO = ? AND ORDER_STATUS = '배송완료'", orderNo);
            history(w, orderNo, "배송완료", "구매확정", w.system() ? "배송완료 7일 뒤 자동 구매확정" : "고객 구매확정");
            // 적립: 줄마다 적립 예정액 × (남은 수량 / 주문 수량), 원 단위 내림
            long earn = db.num("""
                    SELECT IFNULL(SUM(FLOOR(IFNULL(ITEM_POINT, 0) * (QUANTITY - CANCELED_QTY - RETURNED_QTY) / QUANTITY)), 0)
                      FROM ORDER_DETAIL WHERE ORDER_NO = ? AND QUANTITY > 0""", orderNo);
            Object member = o.get("MEMBER_ID");
            if (earn > 0 && member != null) {
                long bal = db.num("SELECT IFNULL(SUM(POINT_AMOUNT), 0) FROM POINT_HISTORY WHERE MEMBER_ID = ? AND POINT_TYPE <> '적립예정'", member);
                db.update("""
                        INSERT INTO POINT_HISTORY (POINT_HISTORY_ID, MEMBER_ID, ORDER_NO, POINT_TYPE, POINT_AMOUNT, BALANCE_AFTER, REASON, OCCURRED_AT, EXPIRE_DATE, CREATED_BY, UPDATED_BY)
                        VALUES (?, ?, ?, '적립', ?, ?, '구매확정 적립', NOW(), NOW() + INTERVAL 1 YEAR, 'WEB', 'WEB')""",
                        db.next("SEQ_WEB_POINT_HISTORY"), member, orderNo, earn, bal + earn);
            }
        });
    }

    // ── 자동 처리 (ShopBatch가 1분마다) ─────────────────────────

    /** 결제 기한이 지난 미결제 주문: 고객 취소와 같은 길로 (입금 대기 정리 → 주문취소 → 쿠폰 예약 풀기(DB) → 적립금 복원) */
    public java.util.List<String> overdueOrders() {
        return db.list("SELECT ORDER_NO FROM ORDERS WHERE ORDER_STATUS = '주문접수' AND PAYMENT_DUE_AT < NOW() ORDER BY ORDER_NO LIMIT 200")
                .stream().map(r -> (String) r.get("ORDER_NO")).toList();
    }

    /** 배송완료 뒤 7일이 지났고 진행 중인 교환·반품이 없는 주문 */
    public java.util.List<String> autoConfirmOrders() {
        return db.list("""
                SELECT o.ORDER_NO FROM ORDERS o
                 WHERE o.ORDER_STATUS = '배송완료' AND o.STATUS_CHANGED_AT < NOW() - INTERVAL 7 DAY
                   AND NOT EXISTS (SELECT 1 FROM CLAIM c WHERE c.ORDER_NO = o.ORDER_NO AND c.CLAIM_STATUS IN ('접수', '승인', '회수중'))
                 ORDER BY o.ORDER_NO LIMIT 200""").stream().map(r -> (String) r.get("ORDER_NO")).toList();
    }

    /** 기간이 지난 사용가능 쿠폰은 만료로 */
    public int expireCoupons() {
        return db.tx(null, "127.0.0.1", () -> db.update("""
                UPDATE MEMBER_COUPON SET HOLD_STATUS = '만료', UPDATED_BY = 'SYSTEM', UPDATED_AT = NOW()
                 WHERE HOLD_STATUS = '사용가능' AND EXPIRES_AT < NOW()"""));
    }

    // ── 공통 ─────────────────────────────────────────

    /** 고객은 자기 주문만 (관리자는 모두). 비회원은 인증한 그 비회원의 주문만 */
    private static void mine(Map<String, Object> o, Who w) {
        if (o == null) throw new ShopException("없는 주문이에요");
        if (w.system()) return;
        if (w.guestId() != null) {
            if (o.get("GUEST_ID") == null || ((Number) o.get("GUEST_ID")).longValue() != w.guestId()) throw new ShopException("없는 주문이에요");
            return;
        }
        if (w.adminId() == null && (o.get("MEMBER_ID") == null || ((Number) o.get("MEMBER_ID")).longValue() != w.memberId()))
            throw new ShopException("없는 주문이에요");
    }

    private static String need(String s, String msg) {
        if (s == null || s.isBlank()) throw new ShopException(msg);
        return s.trim();
    }

    void history(Who w, String orderNo, String before, String after, String reason) {
        db.update("""
                INSERT INTO ORDER_HISTORY (ORDER_HISTORY_ID, ORDER_NO, HISTORY_TYPE, BEFORE_VALUE, AFTER_VALUE, ACTOR, ADMIN_ID, REASON, ACCESS_IP, OCCURRED_AT)
                VALUES (NEXTVAL('SEQ_ORDER_HISTORY'), ?, '주문상태', ?, ?, ?, ?, ?, ?, NOW())""",
                orderNo, before, after, w.actor(), w.adminId(), reason, w.ip());
    }

    /** 재고는 재고 이력으로만 바꿈: DB 트리거(TRG_PHIST_STOCK_SYNC)가 이력의 '바뀐 뒤 재고'를 상품옵션에 반영 */
    private void stockHistory(Object productId, Object optionSeq, String type, int change, long after, String orderNo, Object orderCode) {
        db.update("""
                INSERT INTO PRODUCT_HISTORY (PRODUCT_HISTORY_ID, PRODUCT_ID, OPTION_SEQ, HISTORY_TYPE, CHANGE_TYPE, CHANGE_QTY, STOCK_AFTER, ORDER_NO, ORDER_CODE, ACTOR, OCCURRED_AT)
                VALUES (?, ?, ?, '재고', ?, ?, ?, ?, ?, '시스템', NOW())""",
                db.next("SEQ_WEB_PRODUCT_HISTORY"), productId, optionSeq, type, change, after, orderNo, orderCode);
    }

    // ── 금액 계산 결과 (화면에서 필드를 바로 읽음) ─────────────────

    public static class QLine {
        public Line line;
        public String name, option, optionCode, imageUrl;
        public long originalPrice, addPrice, unitPrice, unitCost, amount, categoryId, parentCategoryId;
        public long gradeDiscount, productCoupon, itemCoupon, usedPoint, payAmount, point;
        public Long productCouponId;
        public long getQty() { return line.qty(); }
        public long getDiscount() { return gradeDiscount + productCoupon + itemCoupon + usedPoint; }
    }

    public static class CouponOption {
        public long id, discount, minOrder;
        public int lineIndex = -1;
        public String name, kind, expires, benefit, reason, target;
        public boolean stackable;
    }

    public static class Quote {
        public final String gradeName;
        public final BigDecimal gradeRate, pointRate;
        public final List<QLine> lines = new ArrayList<>();
        public final List<CouponOption> itemCoupons = new ArrayList<>(), orderCoupons = new ArrayList<>();
        public long productAmount, gradeDiscount, itemCouponDiscount, orderCouponDiscount, couponDiscount, usedPoint,
                deliveryFee, remoteFee, finalAmount, expectedPoint, pointBalance, maxPoint, freeThreshold;
        public Long itemCouponId, orderCouponId;
        public String freeReason;

        Quote(String gradeName, BigDecimal gradeRate, BigDecimal pointRate) {
            this.gradeName = gradeName;
            this.gradeRate = gradeRate;
            this.pointRate = pointRate;
        }
    }
}

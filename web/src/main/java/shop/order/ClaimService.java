package shop.order;

import java.util.List;
import java.util.Map;

import org.springframework.stereotype.Service;

import shop.Db;
import shop.ShopException;
import shop.order.OrderService.Who;

/**
 * 교환·반품 (CLAIM). 흐름과 DB 규칙:
 *   고객 신청(접수, 배송완료 7일 안, 상품 줄·수량·사유) → 고객 철회 가능(접수일 때)
 *   관리자 승인 + 회수 접수(회수 상자: 원래 보낸 상품 줄을 가리킴 -20113·-20124, 승인된 신청만 -20133) → 회수중
 *     교환이면 승인할 때 바꿀 옵션 재고를 뺌(교환차감 -20540)
 *   회수 도착(회수 상자 배송완료, 신청 도착일시) → 검수(회수 상자 상품 줄만 -20538) → 정상이면 반품복원(-20539)
 *   반품 완료: 줄 실결제액 × 수량 비율 − 반품 배송비를 PG 부분취소(신청 번호로, -20005·-20015), 쓴 적립금 비율만큼 복원
 *   교환 완료: 재발송 상자(교환 신청만 -20133) → 관리자가 배송 단계 진행
 *   관리자 거절(접수일 때, 사유)
 */
@Service
public class ClaimService {
    public static final List<String> REASONS = List.of("단순변심", "상품불량", "오배송");
    public static final int DAYS = 7;
    private final Db db;
    private final OrderService orders;

    public ClaimService(Db db, OrderService orders) {
        this.db = db;
        this.orders = orders;
    }

    /** 신청할 수 있는 상품 줄 (배송완료 7일 안, 남은 수량 = 주문 − 취소 − 반품 − 교환 − 진행 중 신청) */
    public List<Map<String, Object>> claimable(String orderNo) {
        return db.list("""
                SELECT d.ORDER_CODE, d.PRODUCT_ID, d.OPTION_SEQ, d.PRODUCT_NAME, d.OPTION_NAME, d.IMAGE_URL, d.QUANTITY,
                       d.QUANTITY - d.CANCELED_QTY - d.RETURNED_QTY - d.EXCHANGED_QTY
                         - IFNULL((SELECT SUM(c.CLAIM_QTY) FROM CLAIM c WHERE c.ORDER_NO = d.ORDER_NO AND c.ORDER_CODE = d.ORDER_CODE AND c.CLAIM_STATUS IN ('접수', '승인', '회수중')), 0) LEFT_QTY
                  FROM ORDER_DETAIL d JOIN ORDERS o ON o.ORDER_NO = d.ORDER_NO
                 WHERE d.ORDER_NO = ? AND o.ORDER_STATUS = '배송완료' AND d.ITEM_CONFIRMED_AT IS NULL
                   AND o.STATUS_CHANGED_AT >= NOW() - INTERVAL %d DAY
                HAVING LEFT_QTY > 0 ORDER BY d.ORDER_CODE""".formatted(DAYS), orderNo);
    }

    /** 교환할 수 있는 같은 상품의 다른 옵션 (재고 있는 판매중 옵션, 같은 가격) */
    public List<Map<String, Object>> exchangeOptions(String orderNo) {
        return db.list("""
                SELECT d.ORDER_CODE, o.OPTION_SEQ, CONCAT(o.COLOR_NAME, ' / ', o.SIZE_NAME) NAME, o.STOCK_QTY
                  FROM ORDER_DETAIL d JOIN PRODUCT_OPTION o ON o.PRODUCT_ID = d.PRODUCT_ID
                 WHERE d.ORDER_NO = ? AND o.OPTION_SEQ <> d.OPTION_SEQ AND o.OPTION_STATUS = '판매중' AND o.STOCK_QTY > 0 AND o.ADD_PRICE = d.OPTION_ADD_PRICE
                 ORDER BY d.ORDER_CODE, o.SORT_ORDER""", orderNo);
    }

    public List<Map<String, Object>> claims(String orderNo) {
        return db.list("""
                SELECT c.CLAIM_ID, c.ORDER_CODE, c.CLAIM_TYPE, c.CLAIM_STATUS, c.CLAIM_QTY, c.REASON_TYPE, c.REASON_DETAIL, c.FAULT_PARTY,
                       c.RETURN_FEE, c.REMOTE_RETURN_FEE, c.RETURN_FEE_METHOD, c.REFUND_AMOUNT, c.RESTORED_POINT, c.REJECT_REASON,
                       DATE_FORMAT(c.REQUESTED_AT, '%Y-%m-%d %H:%i') REQUESTED, DATE_FORMAT(c.RECEIVED_AT, '%m-%d %H:%i') RECEIVED,
                       DATE_FORMAT(c.COMPLETED_AT, '%Y-%m-%d %H:%i') COMPLETED,
                       d.PRODUCT_NAME, d.OPTION_NAME, d.IMAGE_URL,
                       (SELECT CONCAT(x.COLOR_NAME, ' / ', x.SIZE_NAME) FROM PRODUCT_OPTION x WHERE x.PRODUCT_ID = c.EXCHANGE_PRODUCT_ID AND x.OPTION_SEQ = c.EXCHANGE_OPTION_SEQ) EXCHANGE_OPTION,
                       (SELECT CONCAT(p.SHIPMENT_STATUS, '|', IFNULL(p.TRACKING_NO, ''), '|', p.DISPATCH_ID) FROM DISPATCH p JOIN DISPATCH_ITEM i ON i.DISPATCH_ID = p.DISPATCH_ID
                         WHERE i.CLAIM_ID = c.CLAIM_ID AND p.SHIPMENT_TYPE = '회수' AND p.SHIPMENT_STATUS <> '배송취소' LIMIT 1) PICKUP,
                       (SELECT CONCAT(p.SHIPMENT_STATUS, '|', IFNULL(p.TRACKING_NO, ''), '|', p.DISPATCH_ID) FROM DISPATCH p JOIN DISPATCH_ITEM i ON i.DISPATCH_ID = p.DISPATCH_ID
                         WHERE i.CLAIM_ID = c.CLAIM_ID AND p.SHIPMENT_TYPE = '재발송' AND p.SHIPMENT_STATUS <> '배송취소' LIMIT 1) RESEND,
                       (SELECT CONCAT(ci.INSPECTION_RESULT, ' · ', ci.INSPECTION_GRADE, '등급') FROM CLAIM_INSPECTION ci WHERE ci.CLAIM_ID = c.CLAIM_ID ORDER BY ci.INSPECTION_NO DESC LIMIT 1) INSPECTION
                  FROM CLAIM c JOIN ORDER_DETAIL d ON d.ORDER_NO = c.ORDER_NO AND d.ORDER_CODE = c.ORDER_CODE
                 WHERE c.ORDER_NO = ? ORDER BY c.CLAIM_ID DESC""", orderNo);
    }

    // ── 고객 ─────────────────────────────────────

    public long request(Who w, String orderNo, int orderCode, String type, int qty, String reason, String detail, Integer exchangeOption) {
        if (!"반품".equals(type) && !"교환".equals(type)) throw new ShopException("교환 또는 반품을 골라 주세요");
        if (!REASONS.contains(reason)) throw new ShopException("사유를 골라 주세요");
        if (qty < 1) throw new ShopException("수량을 확인해 주세요");
        String text = detail == null ? "" : detail.trim();
        if (!"단순변심".equals(reason) && text.length() < 5) throw new ShopException("불량·오배송은 어떤 문제인지 5자 이상 적어 주세요");
        if (text.length() > 1000) throw new ShopException("내용은 1,000자까지 적을 수 있어요");
        return db.tx(null, w.ip(), () -> {
            Map<String, Object> o = db.one("SELECT MEMBER_ID, GUEST_ID, ORDER_STATUS, ZIPCODE FROM ORDERS WHERE ORDER_NO = ? FOR UPDATE", orderNo);
            if (o == null || !owns(o, w)) throw new ShopException("없는 주문이에요");
            Map<String, Object> line = claimable(orderNo).stream().filter(r -> ((Number) r.get("ORDER_CODE")).intValue() == orderCode).findFirst()
                    .orElseThrow(() -> new ShopException("배송완료 뒤 " + DAYS + "일 안에, 구매확정 전에만 신청할 수 있어요"));
            if (qty > ((Number) line.get("LEFT_QTY")).intValue()) throw new ShopException("신청할 수 있는 수량은 " + line.get("LEFT_QTY") + "개예요");
            Long exProduct = null;
            if ("교환".equals(type)) {
                if (exchangeOption == null) throw new ShopException("바꿀 옵션을 골라 주세요");
                Map<String, Object> ex = db.one("""
                        SELECT o.PRODUCT_ID, o.STOCK_QTY FROM ORDER_DETAIL d JOIN PRODUCT_OPTION o ON o.PRODUCT_ID = d.PRODUCT_ID
                         WHERE d.ORDER_NO = ? AND d.ORDER_CODE = ? AND o.OPTION_SEQ = ? AND o.OPTION_SEQ <> d.OPTION_SEQ AND o.OPTION_STATUS = '판매중' AND o.ADD_PRICE = d.OPTION_ADD_PRICE""",
                        orderNo, orderCode, exchangeOption);
                if (ex == null) throw new ShopException("바꿀 수 없는 옵션이에요 (같은 상품, 같은 가격의 판매중 옵션만)");
                if (((Number) ex.get("STOCK_QTY")).intValue() < qty) throw new ShopException("바꿀 옵션의 재고가 부족해요 (남은 " + ex.get("STOCK_QTY") + "개)");
                exProduct = ((Number) ex.get("PRODUCT_ID")).longValue();
            }
            // 배송비: 단순변심이면 고객 (반품 편도 / 교환 왕복 + 도서산간 추가), 불량·오배송이면 판매자
            boolean buyer = "단순변심".equals(reason);
            Map<String, Object> pol = db.one("SELECT RETURN_FEE, EXCHANGE_FEE FROM SHIPPING_POLICY WHERE POLICY_TYPE = '기본' AND APPLIED_AT <= NOW() ORDER BY APPLIED_AT DESC LIMIT 1");
            long fee = !buyer ? 0 : ((Number) pol.get("반품".equals(type) ? "RETURN_FEE" : "EXCHANGE_FEE")).longValue();
            long remote = !buyer ? 0 : db.num("""
                    SELECT IFNULL(MAX(EXTRA_RETURN_FEE), 0) FROM SHIPPING_POLICY
                     WHERE POLICY_TYPE IN ('제주', '도서산간') AND APPLIED_AT <= NOW() AND ? BETWEEN ZIPCODE_FROM AND ZIPCODE_TO""", o.get("ZIPCODE")) * ("교환".equals(type) ? 2 : 1);
            long id = db.next("SEQ_WEB_CLAIM");
            db.update("""
                    INSERT INTO CLAIM (CLAIM_ID, ORDER_NO, ORDER_CODE, CLAIM_STATUS, REQUESTED_AT, CLAIM_TYPE, CLAIM_QTY, REASON_TYPE, REASON_DETAIL, REQUESTED_BY,
                                       FAULT_PARTY, RETURN_DUE_DATE, EXCHANGE_PRODUCT_ID, EXCHANGE_OPTION_SEQ, RETURN_FEE, REMOTE_RETURN_FEE, RETURN_FEE_METHOD, COUPON_RESTORE_YN,
                                       CREATED_BY, UPDATED_BY)
                    VALUES (?, ?, ?, '접수', NOW(), ?, ?, ?, ?, '고객',  ?, NOW() + INTERVAL 3 DAY, ?, ?, ?, ?, ?, 'N', 'WEB', 'WEB')""",
                    id, orderNo, orderCode, type, qty, reason, text.isEmpty() ? null : text,
                    buyer ? "구매자" : "판매자", exProduct, "교환".equals(type) ? exchangeOption : null, fee, remote,
                    fee + remote == 0 ? null : "반품".equals(type) ? "환불금차감" : "동봉");
            log(w, orderNo, orderCode, id, null, type + " 신청", "신청 " + id + " · " + line.get("PRODUCT_NAME") + " " + qty + "개 · " + reason);
            return id;
        });
    }

    public void withdraw(Who w, long claimId) {
        db.txRun(null, w.ip(), () -> {
            Map<String, Object> c = lock(claimId);
            if (w.adminId() == null && !owns(c, w)) throw new ShopException("없는 신청이에요");
            if (!"접수".equals(c.get("CLAIM_STATUS"))) throw new ShopException("접수 상태일 때만 철회할 수 있어요 (지금 " + c.get("CLAIM_STATUS") + ")");
            db.update("UPDATE CLAIM SET CLAIM_STATUS = '철회', WITHDRAWN_AT = NOW(), UPDATED_BY = 'WEB', UPDATED_AT = NOW() WHERE CLAIM_ID = ?", claimId);
            log(w, (String) c.get("ORDER_NO"), c.get("ORDER_CODE"), claimId, c.get("CLAIM_TYPE") + " 신청", "철회", "신청 " + claimId + " 고객 철회");
        });
    }

    // ── 도우미 ─────────────────────────────────────

    /** 회원이면 그 회원의, 비회원이면 인증한 그 비회원의 주문 */
    private static boolean owns(Map<String, Object> o, Who w) {
        if (w.guestId() != null) return o.get("GUEST_ID") != null && ((Number) o.get("GUEST_ID")).longValue() == w.guestId();
        return w.memberId() != null && o.get("MEMBER_ID") != null && ((Number) o.get("MEMBER_ID")).longValue() == w.memberId();
    }

    /** 주문 이력에 신청 상태 변화 (이력종류 신청상태, 상품 줄·신청 번호와 함께) */
    private void log(Who w, String orderNo, Object orderCode, long claimId, String before, String after, String reason) {
        db.update("""
                INSERT INTO ORDER_HISTORY (ORDER_HISTORY_ID, ORDER_NO, ORDER_CODE, CLAIM_ID, HISTORY_TYPE, BEFORE_VALUE, AFTER_VALUE, ACTOR, ADMIN_ID, REASON, ACCESS_IP, OCCURRED_AT)
                VALUES (NEXTVAL('SEQ_ORDER_HISTORY'), ?, ?, ?, '신청상태', ?, ?, ?, ?, ?, ?, NOW())""",
                orderNo, orderCode, claimId, before, after, w.adminId() != null ? "관리자" : "고객", w.adminId(), reason, w.ip());
    }

    private Map<String, Object> lock(long claimId) {
        Map<String, Object> c = db.one("""
                SELECT c.*, o.MEMBER_ID, o.GUEST_ID FROM CLAIM c JOIN ORDERS o ON o.ORDER_NO = c.ORDER_NO WHERE c.CLAIM_ID = ? FOR UPDATE""", claimId);
        if (c == null) throw new ShopException("없는 신청이에요");
        return c;
    }
}

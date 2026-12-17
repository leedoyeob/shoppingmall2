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
            Map<String, Object> o = db.one("SELECT MEMBER_ID, ORDER_STATUS, ZIPCODE FROM ORDERS WHERE ORDER_NO = ? FOR UPDATE", orderNo);
            if (o == null || o.get("MEMBER_ID") == null || ((Number) o.get("MEMBER_ID")).longValue() != w.memberId()) throw new ShopException("없는 주문이에요");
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
            if (w.adminId() == null && ((Number) c.get("MEMBER_ID")).longValue() != w.memberId()) throw new ShopException("없는 신청이에요");
            if (!"접수".equals(c.get("CLAIM_STATUS"))) throw new ShopException("접수 상태일 때만 철회할 수 있어요 (지금 " + c.get("CLAIM_STATUS") + ")");
            db.update("UPDATE CLAIM SET CLAIM_STATUS = '철회', WITHDRAWN_AT = NOW(), UPDATED_BY = 'WEB', UPDATED_AT = NOW() WHERE CLAIM_ID = ?", claimId);
            log(w, (String) c.get("ORDER_NO"), c.get("ORDER_CODE"), claimId, c.get("CLAIM_TYPE") + " 신청", "철회", "신청 " + claimId + " 고객 철회");
        });
    }

    // ── 관리자 ─────────────────────────────────────

    /** 승인 + 회수 접수: 원래 보낸 상자의 그 상품 줄을 회수 상자에 담고 송장 등록(배송대기) → 신청 회수중 */
    public void approve(Who w, long claimId, String carrier, String tracking) {
        if (tracking == null || !tracking.matches("[0-9A-Z]{6,30}")) throw new ShopException("회수 송장번호를 확인해 주세요 (숫자·영문 대문자 6~30자)");
        db.txRun(w.adminId(), w.ip(), () -> {
            Map<String, Object> c = lock(claimId);
            if (!"접수".equals(c.get("CLAIM_STATUS"))) throw new ShopException("접수 상태일 때만 승인할 수 있어요");
            String orderNo = (String) c.get("ORDER_NO");
            if ("반품".equals(c.get("CLAIM_TYPE"))) refundable(orderNo);          // 환불할 수 없는 결제수단이면 미리 막음
            db.update("UPDATE CLAIM SET CLAIM_STATUS = '승인', UPDATED_BY = ?, UPDATED_AT = NOW() WHERE CLAIM_ID = ?", w.adminId(), claimId);
            if ("교환".equals(c.get("CLAIM_TYPE"))) {                             // 바꿀 옵션 재고를 지금 뺌
                Object pid = c.get("EXCHANGE_PRODUCT_ID"), opt = c.get("EXCHANGE_OPTION_SEQ");
                int qty = ((Number) c.get("CLAIM_QTY")).intValue();
                long stock = db.num("SELECT STOCK_QTY FROM PRODUCT_OPTION WHERE PRODUCT_ID = ? AND OPTION_SEQ = ? FOR UPDATE", pid, opt);
                if (stock < qty) throw new ShopException("바꿀 옵션 재고가 부족해요 (남은 " + stock + "개). 거절하거나 입고 뒤 승인해 주세요");
                stock(pid, opt, "교환차감", -qty, stock - qty, orderNo, c.get("ORDER_CODE"), claimId, null, w);
            }
            Map<String, Object> orig = db.one("""
                    SELECT i.DISPATCH_ITEM_ID, d.SHIPMENT_ID FROM DISPATCH_ITEM i JOIN DISPATCH d ON d.DISPATCH_ID = i.DISPATCH_ID
                     WHERE i.ORDER_NO = ? AND i.ORDER_CODE = ? AND d.SHIPMENT_TYPE IN ('출고', '재발송') AND d.SHIPMENT_STATUS = '배송완료'
                     ORDER BY d.DELIVERED_AT DESC, i.DISPATCH_ITEM_ID DESC LIMIT 1""", orderNo, c.get("ORDER_CODE"));
            if (orig == null) throw new ShopException("배송완료된 상자가 없어 회수할 수 없어요");
            Map<String, Object> s = db.one("SELECT RECEIVER_NAME, RECEIVER_PHONE, ZIPCODE, ROAD_ADDRESS, ADDRESS_DETAIL FROM SHIPMENT WHERE SHIPMENT_ID = ?", orig.get("SHIPMENT_ID"));
            long dispatchId = db.next("SEQ_WEB_DISPATCH");
            db.update("""
                    INSERT INTO DISPATCH (DISPATCH_ID, SHIPMENT_ID, SHIPMENT_TYPE, DELIVERY_METHOD, SHIPMENT_STATUS, ADMIN_ID,
                                          PICKUP_NAME, PICKUP_PHONE, PICKUP_ZIPCODE, PICKUP_ROAD_ADDRESS, PICKUP_ADDRESS_DETAIL, PICKUP_MEMO)
                    VALUES (?, ?, '회수', '계약택배', '배송준비중', ?, ?, ?, ?, ?, ?, ?)""",
                    dispatchId, orig.get("SHIPMENT_ID"), w.adminId(), s.get("RECEIVER_NAME"), s.get("RECEIVER_PHONE"), s.get("ZIPCODE"),
                    s.get("ROAD_ADDRESS"), s.get("ADDRESS_DETAIL"), c.get("CLAIM_TYPE") + " 신청 " + claimId + " 회수");
            db.update("INSERT INTO DISPATCH_ITEM (DISPATCH_ITEM_ID, DISPATCH_ID, ORDER_NO, ORDER_CODE, ORIGINAL_DISPATCH_ITEM_ID, CLAIM_ID, QUANTITY) VALUES (?, ?, ?, ?, ?, ?, ?)",
                    db.next("SEQ_WEB_DISPATCH_ITEM"), dispatchId, orderNo, c.get("ORDER_CODE"), orig.get("DISPATCH_ITEM_ID"), claimId, c.get("CLAIM_QTY"));
            db.update("""
                    UPDATE DISPATCH SET SHIPMENT_STATUS = '배송대기', CARRIER_CODE = ?, TRACKING_NO = ?, TRACKING_REGISTERED_AT = NOW(),
                           LABEL_PRINTED_AT = NOW(), LABEL_PRINT_COUNT = 1 WHERE DISPATCH_ID = ?""", carrier, tracking, dispatchId);
            db.update("UPDATE CLAIM SET CLAIM_STATUS = '회수중', UPDATED_BY = ?, UPDATED_AT = NOW() WHERE CLAIM_ID = ?", w.adminId(), claimId);
            log(w, orderNo, c.get("ORDER_CODE"), claimId, c.get("CLAIM_TYPE") + " 신청", "회수중", "신청 " + claimId + " 승인 · 회수 송장 " + tracking);
        });
    }

    public void reject(Who w, long claimId, String reason) {
        if (reason == null || reason.isBlank()) throw new ShopException("거절 사유를 적어 주세요 (고객에게 보여요)");
        db.txRun(w.adminId(), w.ip(), () -> {
            Map<String, Object> c = lock(claimId);
            if (!"접수".equals(c.get("CLAIM_STATUS"))) throw new ShopException("접수 상태일 때만 거절할 수 있어요");
            db.update("UPDATE CLAIM SET CLAIM_STATUS = '거절', REJECT_REASON = ?, COMPLETED_AT = NOW(), UPDATED_BY = ?, UPDATED_AT = NOW() WHERE CLAIM_ID = ?",
                    reason.trim(), w.adminId(), claimId);
            log(w, (String) c.get("ORDER_NO"), c.get("ORDER_CODE"), claimId, c.get("CLAIM_TYPE") + " 신청", "거절", "신청 " + claimId + " · " + reason.trim());
        });
    }

    /** 회수 상자가 물류센터에 도착 (택배사 인수 → 도착을 한 번에) */
    public void received(Who w, long claimId) {
        db.txRun(w.adminId(), w.ip(), () -> {
            Map<String, Object> c = lock(claimId);
            if (!"회수중".equals(c.get("CLAIM_STATUS")) || c.get("RECEIVED_AT") != null) throw new ShopException("회수를 기다리는 신청이 아니에요");
            Object dispatchId = pickupBox(claimId).get("DISPATCH_ID");
            db.update("UPDATE DISPATCH SET SHIPMENT_STATUS = '배송중', SHIPPED_AT = NOW() - INTERVAL 1 MINUTE WHERE DISPATCH_ID = ? AND SHIPMENT_STATUS = '배송대기'", dispatchId);
            db.update("UPDATE DISPATCH SET SHIPMENT_STATUS = '배송완료', DELIVERED_AT = NOW() WHERE DISPATCH_ID = ? AND SHIPMENT_STATUS = '배송중'", dispatchId);
            db.update("UPDATE CLAIM SET RECEIVED_AT = NOW(), UPDATED_BY = ?, UPDATED_AT = NOW() WHERE CLAIM_ID = ?", w.adminId(), claimId);
            log(w, (String) c.get("ORDER_NO"), c.get("ORDER_CODE"), claimId, "회수중", "회수 도착", "신청 " + claimId + " 물류센터 도착");
        });
    }

    /**
     * 검수 + 완료. result: 정상(다시 팔기, A등급) / 불량(격리, C등급).
     * 반품: 환불(PG 부분취소) + 쓴 적립금 비율만큼 복원 + 줄 반품수량. 교환: 재발송 상자(송장) + 줄 교환수량
     */
    public void complete(Who w, long claimId, String result, String carrier, String tracking) {
        if (!"정상".equals(result) && !"불량".equals(result)) throw new ShopException("검수 결과를 골라 주세요");
        db.txRun(w.adminId(), w.ip(), () -> {
            Map<String, Object> c = lock(claimId);
            if (!"회수중".equals(c.get("CLAIM_STATUS")) || c.get("RECEIVED_AT") == null) throw new ShopException("회수가 도착한 신청만 검수할 수 있어요");
            String orderNo = (String) c.get("ORDER_NO"), type = (String) c.get("CLAIM_TYPE");
            Object code = c.get("ORDER_CODE");
            int qty = ((Number) c.get("CLAIM_QTY")).intValue();
            boolean ok = "정상".equals(result);
            if ("교환".equals(type) && (tracking == null || !tracking.matches("[0-9A-Z]{6,30}")))
                throw new ShopException("교환 상품을 보낼 송장번호를 적어 주세요 (숫자·영문 대문자 6~30자)");
            // 검수 (회수 상자의 상품 줄)
            Map<String, Object> box = pickupBox(claimId);
            db.update("""
                    INSERT INTO CLAIM_INSPECTION (CLAIM_ID, INSPECTION_NO, DISPATCH_ITEM_ID, INSPECTED_QTY, INSPECTION_RESULT, INSPECTION_GRADE, RESTOCK_QTY, QUARANTINE_QTY, HOLD_QTY,
                                                  INSPECTION_STATUS, INSPECTION_MEMO, ADMIN_ID, INSPECTED_AT)
                    VALUES (?, 1, ?, ?, ?, ?, ?, ?, 0, '검수완료', ?, ?, NOW())""",
                    claimId, box.get("DISPATCH_ITEM_ID"), qty, result, ok ? "A" : "C", ok ? qty : 0, ok ? 0 : qty,
                    ok ? "다시 팔 수 있음" : "격리 (판매 불가)", w.adminId());
            Map<String, Object> d = db.one("""
                    SELECT PRODUCT_ID, OPTION_SEQ, QUANTITY, CANCELED_QTY, RETURNED_QTY, EXCHANGED_QTY, ITEM_PAY_AMOUNT, IFNULL(ITEM_USED_POINT, 0) USED_POINT
                      FROM ORDER_DETAIL WHERE ORDER_NO = ? AND ORDER_CODE = ? FOR UPDATE""", orderNo, code);
            if (ok) {
                long stock = db.num("SELECT STOCK_QTY FROM PRODUCT_OPTION WHERE PRODUCT_ID = ? AND OPTION_SEQ = ? FOR UPDATE", d.get("PRODUCT_ID"), d.get("OPTION_SEQ"));
                stock(d.get("PRODUCT_ID"), d.get("OPTION_SEQ"), "반품복원", qty, stock + qty, orderNo, code, claimId, 1, w);
            } else quarantine(d.get("PRODUCT_ID"), d.get("OPTION_SEQ"), "반품불량", null, null, claimId, 1, qty, "반품 검수 불량 (C등급)", w.adminId());
            int lineQty = ((Number) d.get("QUANTITY")).intValue();
            if ("반품".equals(type)) {
                long fee = ((Number) c.get("RETURN_FEE")).longValue() + ((Number) c.get("REMOTE_RETURN_FEE")).longValue();
                long paid = ((Number) d.get("ITEM_PAY_AMOUNT")).longValue() * qty / lineQty;
                long refund = Math.max(0, paid - fee);
                long point = ((Number) d.get("USED_POINT")).longValue() * qty / lineQty;
                if (refund > 0) {
                    Map<String, Object> pd = refundable(orderNo);
                    long left = ((Number) pd.get("PAY_AMOUNT")).longValue() - ((Number) pd.get("CANCELED")).longValue();
                    if (refund > left) refund = left;
                    long pc = db.next("SEQ_WEB_PAYMENT_CANCEL");
                    db.update("""
                            INSERT INTO PAYMENT_CANCEL (PAYMENT_CANCEL_ID, CANCEL_REQUEST_KEY, PAYMENT_DETAIL_ID, CLAIM_ID, CANCEL_TYPE, CANCEL_REQUESTED_BY, CANCEL_METHOD,
                                                        CANCEL_AMOUNT, CANCEL_STATUS, PG_CANCEL_TID, CANCELED_AT)
                            VALUES (?, ?, ?, ?, '주문취소', '관리자', 'PG취소', ?, '완료', ?, NOW())""",
                            pc, "WEB-CL-" + pc, pd.get("PAYMENT_DETAIL_ID"), claimId, refund, "DEMO-CANCEL-" + pc);
                    db.update("UPDATE PAYMENT SET PAY_STATUS = IF(? >= ?, '결제취소', '부분취소') WHERE ORDER_NO = ?", refund, left, orderNo);
                }
                if (point > 0) restorePoint(orderNo, point, claimId);
                int returned = ((Number) d.get("RETURNED_QTY")).intValue() + qty;
                db.update("UPDATE ORDER_DETAIL SET RETURNED_QTY = ?, ITEM_STATUS = ?, ITEM_STATUS_CHANGED_AT = NOW() WHERE ORDER_NO = ? AND ORDER_CODE = ?",
                        returned, returned + ((Number) d.get("CANCELED_QTY")).intValue() >= lineQty ? "반품" : "부분반품", orderNo, code);
                db.update("""
                        UPDATE CLAIM SET CLAIM_STATUS = '완료', COMPLETED_AT = NOW(), REFUND_AMOUNT = ?, RESTORED_POINT = ?, SHIPPING_REFUND = 0, SHIPPING_DEDUCTION = ?,
                               UPDATED_BY = ?, UPDATED_AT = NOW() WHERE CLAIM_ID = ?""", refund, point, Math.min(fee, paid), w.adminId(), claimId);
                log(w, orderNo, c.get("ORDER_CODE"), claimId, "회수 도착", "반품 완료", "신청 " + claimId + " 검수 " + result + " · 환불 " + String.format("%,d", refund) + "원"
                        + (point > 0 ? " · 적립금 " + String.format("%,d", point) + " 복원" : ""));
            } else {
                long dispatchId = db.next("SEQ_WEB_DISPATCH");
                db.update("INSERT INTO DISPATCH (DISPATCH_ID, SHIPMENT_ID, SHIPMENT_TYPE, DELIVERY_METHOD, SHIPMENT_STATUS, ADMIN_ID) VALUES (?, ?, '재발송', '계약택배', '배송준비중', ?)",
                        dispatchId, box.get("SHIPMENT_ID"), w.adminId());
                db.update("INSERT INTO DISPATCH_ITEM (DISPATCH_ITEM_ID, DISPATCH_ID, ORDER_NO, ORDER_CODE, ORIGINAL_DISPATCH_ITEM_ID, CLAIM_ID, QUANTITY) VALUES (?, ?, ?, ?, ?, ?, ?)",
                        db.next("SEQ_WEB_DISPATCH_ITEM"), dispatchId, orderNo, code, box.get("ORIGINAL_DISPATCH_ITEM_ID"), claimId, qty);
                db.update("""
                        UPDATE DISPATCH SET SHIPMENT_STATUS = '배송대기', CARRIER_CODE = ?, TRACKING_NO = ?, TRACKING_REGISTERED_AT = NOW(),
                               LABEL_PRINTED_AT = NOW(), LABEL_PRINT_COUNT = 1 WHERE DISPATCH_ID = ?""", carrier, tracking, dispatchId);
                db.update("UPDATE ORDER_DETAIL SET EXCHANGED_QTY = EXCHANGED_QTY + ?, ITEM_STATUS = '교환', ITEM_STATUS_CHANGED_AT = NOW() WHERE ORDER_NO = ? AND ORDER_CODE = ?",
                        qty, orderNo, code);
                db.update("UPDATE CLAIM SET CLAIM_STATUS = '완료', COMPLETED_AT = NOW(), REFUND_AMOUNT = 0, UPDATED_BY = ?, UPDATED_AT = NOW() WHERE CLAIM_ID = ?", w.adminId(), claimId);
                log(w, orderNo, c.get("ORDER_CODE"), claimId, "회수 도착", "교환 완료", "신청 " + claimId + " 검수 " + result + " · 교환 상품 발송 " + tracking);
            }
        });
    }

    // ── 도우미 ─────────────────────────────────────

    /** 주문 이력에 신청 상태 변화 (이력종류 신청상태, 상품 줄·신청 번호와 함께) */
    private void log(Who w, String orderNo, Object orderCode, long claimId, String before, String after, String reason) {
        db.update("""
                INSERT INTO ORDER_HISTORY (ORDER_HISTORY_ID, ORDER_NO, ORDER_CODE, CLAIM_ID, HISTORY_TYPE, BEFORE_VALUE, AFTER_VALUE, ACTOR, ADMIN_ID, REASON, ACCESS_IP, OCCURRED_AT)
                VALUES (NEXTVAL('SEQ_ORDER_HISTORY'), ?, ?, ?, '신청상태', ?, ?, ?, ?, ?, ?, NOW())""",
                orderNo, orderCode, claimId, before, after, w.adminId() != null ? "관리자" : "고객", w.adminId(), reason, w.ip());
    }


    private Map<String, Object> lock(long claimId) {
        Map<String, Object> c = db.one("""
                SELECT c.*, o.MEMBER_ID FROM CLAIM c JOIN ORDERS o ON o.ORDER_NO = c.ORDER_NO WHERE c.CLAIM_ID = ? FOR UPDATE""", claimId);
        if (c == null) throw new ShopException("없는 신청이에요");
        return c;
    }

    private Map<String, Object> pickupBox(long claimId) {
        Map<String, Object> b = db.one("""
                SELECT p.DISPATCH_ID, p.SHIPMENT_ID, i.DISPATCH_ITEM_ID, i.ORIGINAL_DISPATCH_ITEM_ID, p.SHIPMENT_STATUS
                  FROM DISPATCH p JOIN DISPATCH_ITEM i ON i.DISPATCH_ID = p.DISPATCH_ID
                 WHERE i.CLAIM_ID = ? AND p.SHIPMENT_TYPE = '회수' AND p.SHIPMENT_STATUS <> '배송취소' LIMIT 1""", claimId);
        if (b == null) throw new ShopException("회수 상자가 없어요");
        return b;
    }

    /** PG로 부분 환불할 수 있는 결제인지: 카드·간편결제·계좌이체만. 휴대폰(부분취소 안 됨)·가상계좌·무통장(계좌환불)은 고객센터로 */
    private Map<String, Object> refundable(String orderNo) {
        Map<String, Object> pd = db.one("""
                SELECT d.PAYMENT_DETAIL_ID, d.PAY_METHOD, d.PAY_AMOUNT, d.PARTIAL_CANCELABLE_YN,
                       IFNULL((SELECT SUM(x.CANCEL_AMOUNT) FROM PAYMENT_CANCEL x WHERE x.PAYMENT_DETAIL_ID = d.PAYMENT_DETAIL_ID AND x.CANCEL_STATUS IN ('요청', '처리중', '완료')), 0) CANCELED
                  FROM PAYMENT p JOIN PAYMENT_DETAIL d ON d.PAYMENT_ID = p.PAYMENT_ID
                 WHERE p.ORDER_NO = ? AND d.APPROVAL_STATUS = '승인' ORDER BY d.PAYMENT_DETAIL_ID LIMIT 1""", orderNo);
        if (pd == null) return Map.of("PAYMENT_DETAIL_ID", 0, "PAY_AMOUNT", 0L, "CANCELED", 0L);   // 0원 주문: 환불할 돈 없음
        if (!"Y".equals(pd.get("PARTIAL_CANCELABLE_YN")))
            throw new ShopException(pd.get("PAY_METHOD") + " 결제는 부분 환불을 계좌로 해야 해서 환불 계좌 본인 확인이 필요해요. 고객센터(1588-0000)에서 처리해요");
        return pd;
    }

    private void restorePoint(String orderNo, long amount, long claimId) {
        Object member = db.one("SELECT MEMBER_ID FROM ORDERS WHERE ORDER_NO = ?", orderNo).get("MEMBER_ID");
        long bal = db.num("SELECT IFNULL(SUM(POINT_AMOUNT), 0) FROM POINT_HISTORY WHERE MEMBER_ID = ? AND POINT_TYPE <> '적립예정'", member);
        db.update("""
                INSERT INTO POINT_HISTORY (POINT_HISTORY_ID, MEMBER_ID, ORDER_NO, POINT_TYPE, POINT_AMOUNT, BALANCE_AFTER, REASON, OCCURRED_AT, EXPIRE_DATE, CREATED_BY, UPDATED_BY)
                VALUES (?, ?, ?, '복원', ?, ?, ?, NOW(), NOW() + INTERVAL 1 YEAR, 'WEB', 'WEB')""",
                db.next("SEQ_WEB_POINT_HISTORY"), member, orderNo, amount, bal + amount, "반품 복원 (신청 " + claimId + ")");
    }

    private void stock(Object productId, Object optionSeq, String type, int change, long after, String orderNo, Object orderCode, long claimId, Integer inspectionNo, Who w) {
        db.update("""
                INSERT INTO PRODUCT_HISTORY (PRODUCT_HISTORY_ID, PRODUCT_ID, OPTION_SEQ, HISTORY_TYPE, CHANGE_TYPE, CHANGE_QTY, STOCK_AFTER, ORDER_NO, ORDER_CODE,
                                             CLAIM_ID, INSPECTION_NO, ACTOR, ADMIN_ID, OCCURRED_AT)
                VALUES (?, ?, ?, '재고', ?, ?, ?, ?, ?, ?, ?, '관리자', ?, NOW())""",
                db.next("SEQ_WEB_PRODUCT_HISTORY"), productId, optionSeq, type, change, after, orderNo, orderCode, claimId, inspectionNo, w.adminId());
    }

    /** 비판매재고 격리: 입고불량(입고 줄) 또는 반품불량(신청·검수 번호) 1건 + 격리 이력 (점검 W2·W3) */
    public void quarantine(Object productId, Object optionSeq, String source, Long receiptId, Integer lineNo, Long claimId, Integer inspectionNo,
                           int qty, String reason, String adminId) {
        long id = db.next("SEQ_WEB_NONSALE");
        db.update("""
                INSERT INTO NONSALE_STOCK (NONSALE_STOCK_ID, PRODUCT_ID, OPTION_SEQ, SOURCE_TYPE, RECEIPT_ID, RECEIPT_LINE_NO, CLAIM_ID, INSPECTION_NO, REASON, QUARANTINED_AT, ADMIN_ID)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, NOW(), ?)""", id, productId, optionSeq, source, receiptId, lineNo, claimId, inspectionNo, reason, adminId);
        db.update("""
                INSERT INTO NONSALE_STOCK_HISTORY (NONSALE_HISTORY_ID, NONSALE_STOCK_ID, CHANGE_TYPE, CHANGE_QTY, REMAIN_AFTER, REASON, ADMIN_ID, OCCURRED_AT)
                VALUES (?, ?, '격리', ?, ?, ?, ?, NOW())""", db.next("SEQ_WEB_NONSALE_HISTORY"), id, qty, qty, reason, adminId);
    }
}

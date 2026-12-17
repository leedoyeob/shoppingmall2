package shop.order;

import java.util.Map;

import org.springframework.stereotype.Service;

import shop.Db;
import shop.ShopException;
import shop.order.OrderService.Who;

/**
 * 관리자 발송 처리 (배송 영역). 주문 상태(배송중·배송완료)는 DB가 발송 상태를 보고 자동으로 바꿈 (PR_SYNC_ORDER_STATUS)
 *   발송 등록: 상자(발송, 배송준비중) + 상자에 든 상품 줄 → 송장 등록(배송대기)
 *   택배사 인수: 배송중 · 배송 완료: 배송완료
 */
@Service
public class ShippingService {
    private final Db db;

    public ShippingService(Db db) {
        this.db = db;
    }

    public void register(Who w, String orderNo, String carrierCode, String trackingNo) {
        if (trackingNo == null || !trackingNo.matches("[0-9A-Za-z-]{6,30}")) throw new ShopException("송장번호를 확인해 주세요 (숫자·영문 6~30자)");
        db.txRun(w.adminId(), w.ip(), () -> {
            Map<String, Object> o = db.one("""
                    SELECT o.ORDER_STATUS, s.SHIPMENT_ID FROM ORDERS o LEFT JOIN SHIPMENT s ON s.ORDER_NO = o.ORDER_NO WHERE o.ORDER_NO = ? FOR UPDATE""", orderNo);
            if (o == null) throw new ShopException("없는 주문이에요");
            if (!"상품준비중".equals(o.get("ORDER_STATUS")) || o.get("SHIPMENT_ID") == null)
                throw new ShopException("결제가 끝나고 발송 전인 주문(상품준비중)만 발송 등록할 수 있어요");
            Object shipmentId = o.get("SHIPMENT_ID");
            if (db.num("SELECT COUNT(*) FROM DISPATCH WHERE SHIPMENT_ID = ? AND SHIPMENT_TYPE = '출고' AND SHIPMENT_STATUS <> '배송취소'", shipmentId) > 0)
                throw new ShopException("이미 발송 등록한 주문이에요");
            long dispatchId = db.next("SEQ_WEB_DISPATCH");
            db.update("INSERT INTO DISPATCH (DISPATCH_ID, SHIPMENT_ID, SHIPMENT_TYPE, DELIVERY_METHOD, SHIPMENT_STATUS, ADMIN_ID) VALUES (?, ?, '출고', '계약택배', '배송준비중', ?)",
                    dispatchId, shipmentId, w.adminId());
            int n = 0;
            for (var d : db.list("SELECT ORDER_CODE, QUANTITY - CANCELED_QTY LEFT_QTY FROM ORDER_DETAIL WHERE ORDER_NO = ? ORDER BY ORDER_CODE", orderNo)) {
                int left = ((Number) d.get("LEFT_QTY")).intValue();
                if (left <= 0) continue;
                db.update("INSERT INTO DISPATCH_ITEM (DISPATCH_ITEM_ID, DISPATCH_ID, ORDER_NO, ORDER_CODE, QUANTITY) VALUES (?, ?, ?, ?, ?)",
                        db.next("SEQ_WEB_DISPATCH_ITEM"), dispatchId, orderNo, d.get("ORDER_CODE"), left);
                n++;
            }
            if (n == 0) throw new ShopException("보낼 상품 줄이 없어요 (모두 취소됨)");
            db.update("""
                    UPDATE DISPATCH SET SHIPMENT_STATUS = '배송대기', CARRIER_CODE = ?, TRACKING_NO = ?, TRACKING_REGISTERED_AT = NOW(),
                           LABEL_PRINTED_AT = NOW(), LABEL_PRINT_COUNT = 1, ADMIN_ID = ? WHERE DISPATCH_ID = ?""",
                    carrierCode, trackingNo, w.adminId(), dispatchId);
        });
    }

    /** 배송대기 → 배송중 (택배사 인수), 배송중 → 배송완료 */
    public void advance(Who w, long dispatchId) {
        db.txRun(w.adminId(), w.ip(), () -> {
            Map<String, Object> d = db.one("SELECT SHIPMENT_STATUS FROM DISPATCH WHERE DISPATCH_ID = ? FOR UPDATE", dispatchId);
            if (d == null) throw new ShopException("없는 발송이에요");
            String st = (String) d.get("SHIPMENT_STATUS");
            int n = switch (st) {
                case "배송대기" -> db.update("UPDATE DISPATCH SET SHIPMENT_STATUS = '배송중', SHIPPED_AT = NOW(), ADMIN_ID = ? WHERE DISPATCH_ID = ? AND SHIPMENT_STATUS = '배송대기'", w.adminId(), dispatchId);
                case "배송중" -> db.update("UPDATE DISPATCH SET SHIPMENT_STATUS = '배송완료', DELIVERED_AT = NOW(), ADMIN_ID = ? WHERE DISPATCH_ID = ? AND SHIPMENT_STATUS = '배송중'", w.adminId(), dispatchId);
                default -> throw new ShopException("'" + st + "' 상태에서는 다음 단계가 없어요");
            };
            if (n == 0) throw new ShopException("그사이 발송 상태가 바뀌었어요");
        });
    }
}

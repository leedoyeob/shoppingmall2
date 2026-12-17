package shop.web;

import java.util.Map;

import org.springframework.ui.Model;

import shop.Db;

/** 주문 상세 한 화면에 필요한 것 (고객 마이페이지·관리자 공통). memberId가 있으면 그 회원 주문만 */
final class OrderView {
    private OrderView() {}

    static boolean load(Db db, String no, Long memberId, Model m) {
        Map<String, Object> o = db.one("""
                SELECT o.*, DATE_FORMAT(o.ORDERED_AT, '%Y-%m-%d %H:%i') ORDERED, DATE_FORMAT(o.PAYMENT_DUE_AT, '%m-%d %H:%i') DUE,
                       mem.LOGIN_ID, mem.MEMBER_NAME, p.PAY_STATUS, DATE_FORMAT(p.PAID_AT, '%Y-%m-%d %H:%i') PAID
                  FROM ORDERS o LEFT JOIN MEMBER mem ON mem.MEMBER_ID = o.MEMBER_ID LEFT JOIN PAYMENT p ON p.ORDER_NO = o.ORDER_NO
                 WHERE o.ORDER_NO = ? AND (? IS NULL OR o.MEMBER_ID = ?)""", no, memberId, memberId);
        if (o == null) return false;
        m.addAttribute("o", o);
        m.addAttribute("lines", db.list("SELECT * FROM ORDER_DETAIL WHERE ORDER_NO = ? ORDER BY ORDER_CODE", no));
        // 결제 수단마다 보여 줄 한 줄 설명 (카드사·할부 / 간편결제사 / 통신사 / 입금 은행·계좌)
        m.addAttribute("pays", db.list("""
                SELECT d.PAY_METHOD, d.PAY_AMOUNT, d.APPROVAL_STATUS, d.FAIL_REASON, DATE_FORMAT(d.APPROVED_AT, '%Y-%m-%d %H:%i') APPROVED,
                       CASE d.PAY_METHOD
                         WHEN '카드' THEN CONCAT(f.INSTITUTION_NAME, ' ', d.CARD_TYPE, ' ', d.MASKED_CARD_NO, ' · ',
                                                IF(d.INSTALLMENT_MONTHS > 0, CONCAT(d.INSTALLMENT_MONTHS, '개월', IF(d.INTEREST_FREE_YN = 'Y', ' 무이자', '')), '일시불'))
                         WHEN '간편결제' THEN d.EASY_PAY_PROVIDER
                         WHEN '휴대폰' THEN CONCAT(d.MOBILE_CARRIER, ' ', d.MASKED_PHONE_NO)
                         WHEN '가상계좌' THEN CONCAT(vb.INSTITUTION_NAME, ' ', d.DEPOSIT_ACCOUNT_NO, ' · 입금자 ', d.DEPOSITOR_NAME)
                         WHEN '무통장입금' THEN CONCAT(sb.INSTITUTION_NAME, ' ', a.ACCOUNT_NO, ' (', a.ACCOUNT_HOLDER, ') · 입금자 ', d.DEPOSITOR_NAME,
                                                     IF(d.DEPOSIT_CONFIRMED_BY IS NOT NULL, CONCAT(' · 확인 ', d.DEPOSIT_CONFIRMED_BY), ''))
                         ELSE '' END INFO
                  FROM PAYMENT p JOIN PAYMENT_DETAIL d ON d.PAYMENT_ID = p.PAYMENT_ID
                  LEFT JOIN FINANCIAL_INSTITUTION f ON f.INSTITUTION_CODE = d.CARD_COMPANY_CODE
                  LEFT JOIN FINANCIAL_INSTITUTION vb ON vb.INSTITUTION_CODE = d.DEPOSIT_BANK_CODE
                  LEFT JOIN BANK_ACCOUNT a ON a.BANK_ACCOUNT_ID = d.BANK_ACCOUNT_ID LEFT JOIN FINANCIAL_INSTITUTION sb ON sb.INSTITUTION_CODE = a.BANK_CODE
                 WHERE p.ORDER_NO = ? ORDER BY d.PAYMENT_DETAIL_ID""", no));
        m.addAttribute("receipt", db.one("SELECT RECEIPT_TYPE, RECEIPT_ID_NO FROM PAYMENT WHERE ORDER_NO = ? AND RECEIPT_TYPE IS NOT NULL", no));
        m.addAttribute("coupons", db.list("""
                SELECT c.COUPON_NAME, mc.HOLD_STATUS, IF(o.ORDER_COUPON_ID = mc.MEMBER_COUPON_ID, '주문 쿠폰', '상품 쿠폰') KIND
                  FROM ORDERS o JOIN MEMBER_COUPON mc ON mc.MEMBER_COUPON_ID = o.ORDER_COUPON_ID
                    OR mc.MEMBER_COUPON_ID IN (SELECT d.MEMBER_COUPON_ID FROM ORDER_DETAIL d WHERE d.ORDER_NO = o.ORDER_NO)
                  JOIN COUPON c ON c.COUPON_ID = mc.COUPON_ID
                 WHERE o.ORDER_NO = ? ORDER BY KIND DESC""", no));
        m.addAttribute("keptLines", db.num("SELECT COUNT(*) FROM ORDER_DETAIL WHERE ORDER_NO = ? AND QUANTITY > CANCELED_QTY + RETURNED_QTY", no));
        m.addAttribute("restoredPoint", db.num("SELECT IFNULL(SUM(POINT_AMOUNT), 0) FROM POINT_HISTORY WHERE ORDER_NO = ? AND POINT_TYPE = '복원'", no));
        m.addAttribute("cancels", db.list("""
                SELECT c.CANCEL_AMOUNT, c.CANCEL_STATUS, c.CANCEL_REQUESTED_BY, IFNULL(c.CANCEL_REASON, CONCAT('반품 신청 ', c.CLAIM_ID)) CANCEL_REASON, DATE_FORMAT(c.CANCELED_AT, '%Y-%m-%d %H:%i') CANCELED
                  FROM PAYMENT p JOIN PAYMENT_DETAIL d ON d.PAYMENT_ID = p.PAYMENT_ID JOIN PAYMENT_CANCEL c ON c.PAYMENT_DETAIL_ID = d.PAYMENT_DETAIL_ID
                 WHERE p.ORDER_NO = ? ORDER BY c.PAYMENT_CANCEL_ID""", no));
        m.addAttribute("dispatches", db.list("""
                SELECT d.DISPATCH_ID, d.SHIPMENT_TYPE, d.SHIPMENT_STATUS, c.CARRIER_NAME, d.TRACKING_NO,
                       DATE_FORMAT(d.SHIPPED_AT, '%m-%d %H:%i') SHIPPED, DATE_FORMAT(d.DELIVERED_AT, '%m-%d %H:%i') DELIVERED,
                       (SELECT GROUP_CONCAT(CONCAT(i.ORDER_CODE, '번 줄 ', i.QUANTITY, '개') ORDER BY i.ORDER_CODE SEPARATOR ', ') FROM DISPATCH_ITEM i WHERE i.DISPATCH_ID = d.DISPATCH_ID) ITEMS
                  FROM SHIPMENT s JOIN DISPATCH d ON d.SHIPMENT_ID = s.SHIPMENT_ID LEFT JOIN CARRIER c ON c.CARRIER_CODE = d.CARRIER_CODE
                 WHERE s.ORDER_NO = ? ORDER BY d.DISPATCH_ID""", no));
        m.addAttribute("history", db.list("""
                SELECT DATE_FORMAT(OCCURRED_AT, '%Y-%m-%d %H:%i') AT, HISTORY_TYPE, TARGET_ITEM, BEFORE_VALUE, AFTER_VALUE, ACTOR, ADMIN_ID, REASON
                  FROM ORDER_HISTORY WHERE ORDER_NO = ? ORDER BY OCCURRED_AT, ORDER_HISTORY_ID""", no));
        m.addAttribute("hasShipment", db.num("SELECT COUNT(*) FROM SHIPMENT WHERE ORDER_NO = ?", no) > 0);
        return true;
    }
}

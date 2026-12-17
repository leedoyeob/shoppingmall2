package shop.web;

import java.net.URLEncoder;
import java.nio.charset.StandardCharsets;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;

import org.springframework.stereotype.Controller;
import org.springframework.ui.Model;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.ResponseBody;
import org.springframework.web.servlet.mvc.support.RedirectAttributes;

import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpSession;
import shop.Db;
import shop.auth.Auth;
import shop.order.OrderService;
import shop.order.OrderService.Benefit;
import shop.order.OrderService.CouponOption;
import shop.order.OrderService.Line;
import shop.order.OrderService.PayInput;
import shop.order.OrderService.QLine;
import shop.order.OrderService.Quote;
import shop.order.OrderService.Receiver;
import shop.order.OrderService.Who;

/** 고객: 주문서 → (데모) 결제창 → 주문 내역·취소·구매확정 */
@Controller
public class OrderController {
    private final Db db;
    private final OrderService orders;
    private final shop.order.ClaimService claims;

    public OrderController(Db db, OrderService orders, shop.order.ClaimService claims) {
        this.claims = claims;
        this.db = db;
        this.orders = orders;
    }

    static Who who(HttpSession s, HttpServletRequest req) {
        return new Who(Auth.member(s).id(), null, req.getRemoteAddr());
    }

    /** 결제하는 사람: 이 주문의 비회원 조회 권한이 있으면 비회원, 아니면 로그인한 회원, 둘 다 아니면 null */
    static Who payer(HttpSession s, HttpServletRequest req, String no) {
        Long g = GuestAccess.guestId(s, no);
        if (g != null) return Who.guest(g, req.getRemoteAddr());
        Auth.Member me = Auth.member(s);
        return me == null ? null : new Who(me.id(), null, req.getRemoteAddr());
    }

    /** 결제가 끝난 뒤 갈 주문 상세 */
    static String detail(Who w, String no) {
        return (w.guestId() != null ? "/guest/orders/" : "/my/orders/") + no;
    }

    private static String needLogin(String no) {
        return "redirect:/login?next=%2Fpay%2F" + no;
    }

    @SuppressWarnings("unchecked")
    static List<Line> lines(HttpSession s, boolean direct) {
        return direct ? (List<Line>) s.getAttribute("buyNow") : StoreController.cart(s);
    }

    @GetMapping("/order/form")
    public String form(@RequestParam(defaultValue = "0") int direct, HttpSession s, Model m, RedirectAttributes ra) {
        List<Line> lines = lines(s, direct == 1);
        if (lines == null || lines.isEmpty()) return "redirect:/cart";
        long memberId = Auth.member(s).id();
        List<Map<String, Object>> book = db.list("""
                SELECT ADDRESS_ID, IFNULL(ADDRESS_ALIAS, '배송지') ALIAS, DEFAULT_YN, RECEIVER_NAME, RECEIVER_PHONE, ZIPCODE, BASE_ADDRESS, IFNULL(DETAIL_ADDRESS, '') DETAIL_ADDRESS
                  FROM ADDRESS_BOOK WHERE MEMBER_ID = ? ORDER BY DEFAULT_YN = 'Y' DESC, ADDRESS_ID""", memberId);
        Map<String, Object> me = db.one("SELECT MEMBER_NAME, MEMBER_PHONE, MEMBER_EMAIL FROM MEMBER WHERE MEMBER_ID = ?", memberId);
        Map<String, Object> addr = book.isEmpty()
                ? Map.of("RECEIVER_NAME", me.get("MEMBER_NAME"), "RECEIVER_PHONE", me.get("MEMBER_PHONE"), "ZIPCODE", "", "BASE_ADDRESS", "", "DETAIL_ADDRESS", "")
                : book.get(0);
        try {
            m.addAttribute("q", orders.quote(memberId, lines, (String) addr.get("ZIPCODE"), Benefit.NONE));
        } catch (RuntimeException e) {
            ra.addFlashAttribute("err", Db.friendly(e));
            return direct == 1 ? "redirect:/products/" + lines.get(0).productId() : "redirect:/cart";
        }
        m.addAttribute("me2", me);
        m.addAttribute("book", book);
        m.addAttribute("addr", addr);
        m.addAttribute("direct", direct);
        m.addAttribute("methods", OrderService.METHODS);
        m.addAttribute("requestKey", UUID.randomUUID().toString());   // 결제 버튼을 여러 번 눌러도 주문 1건
        return "store/order_form";
    }

    /** 주문서에서 쿠폰·적립금·우편번호를 바꿀 때마다 금액 다시 계산 (화면은 이 값만 보여 줌, 계산은 서버 한 곳) */
    @PostMapping("/order/quote")
    @ResponseBody
    public Map<String, Object> quote(@RequestParam(defaultValue = "0") int direct, @RequestParam(defaultValue = "") String zipcode,
                                     @RequestParam(required = false) Long itemCoupon, @RequestParam(required = false) Long orderCoupon,
                                     @RequestParam(defaultValue = "0") long usePoint, HttpSession s) {
        List<Line> lines = lines(s, direct == 1);
        Map<String, Object> r = new LinkedHashMap<>();
        if (lines == null || lines.isEmpty()) { r.put("error", "주문할 상품이 없어요"); return r; }
        long memberId = Auth.member(s).id();
        Quote q;
        try {
            q = orders.quote(memberId, lines, zipcode, new Benefit(itemCoupon, orderCoupon, usePoint));
        } catch (RuntimeException e) {
            r.put("error", Db.friendly(e));
            return r;
        }
        for (String k : List.of("productAmount", "gradeDiscount", "itemCouponDiscount", "orderCouponDiscount", "couponDiscount", "usedPoint",
                "deliveryFee", "remoteFee", "finalAmount", "expectedPoint", "pointBalance", "maxPoint")) {
            try { r.put(k, Quote.class.getField(k).get(q)); } catch (ReflectiveOperationException e) { throw new IllegalStateException(e); }
        }
        r.put("freeReason", q.freeReason);
        List<Map<String, Object>> coupons = new java.util.ArrayList<>();
        for (CouponOption c : q.itemCoupons) coupons.add(Map.of("id", c.id, "discount", c.discount, "reason", c.reason == null ? "" : c.reason));
        for (CouponOption c : q.orderCoupons) coupons.add(Map.of("id", c.id, "discount", c.discount, "reason", c.reason == null ? "" : c.reason));
        r.put("coupons", coupons);
        List<Map<String, Object>> ls = new java.util.ArrayList<>();
        for (QLine l : q.lines) ls.add(Map.of("discount", l.getDiscount(), "pay", l.payAmount));
        r.put("lines", ls);
        return r;
    }

    @PostMapping("/order")
    public String place(@RequestParam int direct, @RequestParam String requestKey, @RequestParam String name, @RequestParam String phone,
                        @RequestParam String zipcode, @RequestParam String road, @RequestParam(defaultValue = "") String detail,
                        @RequestParam(defaultValue = "") String message, @RequestParam(defaultValue = "") String messageText,
                        @RequestParam(defaultValue = "") String agree, @RequestParam(defaultValue = "") String agree2,
                        @RequestParam(required = false) Long itemCoupon, @RequestParam(required = false) Long orderCoupon,
                        @RequestParam(defaultValue = "0") long usePoint, @RequestParam(defaultValue = "카드") String method,
                        HttpSession s, HttpServletRequest req, RedirectAttributes ra) {
        if ("직접 입력".equals(message)) message = messageText;
        // 같은 주문서를 다시 제출(버튼 여러 번·새로고침)하면 먼저 만든 주문으로 (주문중복방지키)
        String pay = "?method=" + URLEncoder.encode(method, StandardCharsets.UTF_8);
        Map<String, Object> done = db.one("SELECT ORDER_NO FROM ORDERS WHERE ORDER_REQUEST_KEY = ? AND MEMBER_ID = ?", requestKey, Auth.member(s).id());
        if (done != null) return "redirect:/pay/" + done.get("ORDER_NO") + pay;
        List<Line> lines = lines(s, direct == 1);
        String back = "redirect:/order/form?direct=" + direct;
        if (lines == null || lines.isEmpty()) return "redirect:/cart";
        if (!"Y".equals(agree) || !"Y".equals(agree2)) { ra.addFlashAttribute("err", "필수 동의 항목에 체크해 주세요"); return back; }
        if (name.isBlank() || !phone.matches("01\\d-?\\d{3,4}-?\\d{4}") || !zipcode.matches("\\d{5}") || road.isBlank()) {
            ra.addFlashAttribute("err", "받는 분·휴대전화(010-0000-0000)·우편번호(숫자 5자리)·주소를 확인해 주세요");
            return back;
        }
        String ua = String.valueOf(req.getHeader("User-Agent"));
        String channel = ua.contains("Mobile") ? "모바일웹" : "PC웹";
        try {
            String no = orders.place(who(s, req), lines, new Receiver(name.trim(), phone.trim(), zipcode, road.trim(), blank(detail), blank(message)),
                    new Benefit(itemCoupon, orderCoupon, usePoint), direct == 1 ? "바로구매" : "장바구니", channel, requestKey);
            if (direct == 1) s.removeAttribute("buyNow"); else StoreController.cart(s).clear();   // 주문한 장바구니 줄 비움
            return "redirect:/pay/" + no + pay;
        } catch (RuntimeException e) {
            ra.addFlashAttribute("err", Db.friendly(e));
            return back;
        }
    }

    private static String blank(String s) { return s == null || s.isBlank() ? null : s.trim(); }

    // ── 데모 결제창 (실제 PG 대신) ───────────────────────────

    @GetMapping("/pay/{no}")
    public String payForm(@PathVariable String no, @RequestParam(defaultValue = "카드") String method, HttpSession s, HttpServletRequest req, Model m) {
        Who w = payer(s, req, no);
        if (w == null) return needLogin(no);
        Map<String, Object> o = db.one("""
                SELECT o.ORDER_NO, o.FINAL_AMOUNT, o.PRODUCT_AMOUNT, o.GRADE_DISCOUNT, o.COUPON_DISCOUNT, o.USED_POINT, o.DELIVERY_FEE + o.REMOTE_AREA_FEE SHIP,
                       o.ORDER_STATUS, o.RECEIVER_NAME, DATE_FORMAT(o.PAYMENT_DUE_AT, '%Y-%m-%d %H:%i') DUE, IFNULL(m.MEMBER_NAME, g.GUEST_NAME) MEMBER_NAME, IFNULL(m.MEMBER_PHONE, g.GUEST_PHONE) MEMBER_PHONE,
                       (SELECT CONCAT((SELECT d1.PRODUCT_NAME FROM ORDER_DETAIL d1 WHERE d1.ORDER_NO = o.ORDER_NO ORDER BY d1.ORDER_CODE LIMIT 1), IF(COUNT(*) > 1, CONCAT(' 외 ', COUNT(*) - 1, '건'), '')) FROM ORDER_DETAIL d WHERE d.ORDER_NO = o.ORDER_NO) ITEMS,
                       (SELECT d.IMAGE_URL FROM ORDER_DETAIL d WHERE d.ORDER_NO = o.ORDER_NO ORDER BY d.ORDER_CODE LIMIT 1) IMG
                  FROM ORDERS o LEFT JOIN MEMBER m ON m.MEMBER_ID = o.MEMBER_ID LEFT JOIN GUEST g ON g.GUEST_ID = o.GUEST_ID
                 WHERE o.ORDER_NO = ? AND (o.MEMBER_ID = ? OR o.GUEST_ID = ?)""", no, w.memberId(), w.guestId());
        if (o == null) return w.guestId() != null ? "redirect:/guest/orders" : "redirect:/my/orders";
        if (!"주문접수".equals(o.get("ORDER_STATUS"))) return "redirect:" + detail(w, no);
        m.addAttribute("o", o);
        m.addAttribute("pending", pending(no));
        m.addAttribute("method", OrderService.METHODS.contains(method) ? method : "카드");
        m.addAttribute("methods", OrderService.METHODS);
        m.addAttribute("easyPays", OrderService.EASY_PAYS);
        m.addAttribute("carriers", OrderService.CARRIERS);
        m.addAttribute("cards", db.list("SELECT INSTITUTION_CODE, INSTITUTION_NAME FROM FINANCIAL_INSTITUTION WHERE INSTITUTION_TYPE = '카드사' AND USE_YN = 'Y' ORDER BY DISPLAY_ORDER"));
        m.addAttribute("banks", db.list("SELECT INSTITUTION_CODE, INSTITUTION_NAME FROM FINANCIAL_INSTITUTION WHERE INSTITUTION_TYPE = '은행' AND USE_YN = 'Y' ORDER BY DISPLAY_ORDER"));
        m.addAttribute("shopAccount", db.one("""
                SELECT f.INSTITUTION_NAME BANK, a.ACCOUNT_NO, a.ACCOUNT_HOLDER FROM BANK_ACCOUNT a JOIN FINANCIAL_INSTITUTION f ON f.INSTITUTION_CODE = a.BANK_CODE
                 WHERE a.ACCOUNT_STATUS = '사용중' ORDER BY a.DISPLAY_ORDER LIMIT 1"""));
        return "store/pay";
    }

    /** 입금을 기다리는 결제 (가상계좌·무통장입금 승인대기) */
    Map<String, Object> pending(String no) {
        return db.one("""
                SELECT d.PAY_METHOD, d.PAY_AMOUNT, d.DEPOSITOR_NAME, d.DEPOSIT_ACCOUNT_NO, IFNULL(vb.INSTITUTION_NAME, sb.INSTITUTION_NAME) BANK,
                       IFNULL(d.DEPOSIT_ACCOUNT_NO, a.ACCOUNT_NO) ACCOUNT_NO, IF(d.PAY_METHOD = '무통장입금', a.ACCOUNT_HOLDER, 'PORTFOLIO(토스페이먼츠)') HOLDER,
                       DATE_FORMAT(o.PAYMENT_DUE_AT, '%Y-%m-%d %H:%i') DUE
                  FROM ORDERS o JOIN PAYMENT p ON p.ORDER_NO = o.ORDER_NO JOIN PAYMENT_DETAIL d ON d.PAYMENT_ID = p.PAYMENT_ID
                  LEFT JOIN FINANCIAL_INSTITUTION vb ON vb.INSTITUTION_CODE = d.DEPOSIT_BANK_CODE
                  LEFT JOIN BANK_ACCOUNT a ON a.BANK_ACCOUNT_ID = d.BANK_ACCOUNT_ID LEFT JOIN FINANCIAL_INSTITUTION sb ON sb.INSTITUTION_CODE = a.BANK_CODE
                 WHERE o.ORDER_NO = ? AND d.APPROVAL_STATUS = '승인대기' ORDER BY d.PAYMENT_DETAIL_ID DESC LIMIT 1""", no);
    }

    @PostMapping("/pay/{no}")
    public String pay(@PathVariable String no, @RequestParam(defaultValue = "카드") String method, @RequestParam(defaultValue = "") String card,
                      @RequestParam(defaultValue = "신용") String cardType, @RequestParam(defaultValue = "0") int installment,
                      @RequestParam(defaultValue = "") String easy, @RequestParam(defaultValue = "") String carrier, @RequestParam(defaultValue = "") String mphone,
                      @RequestParam(defaultValue = "") String bank, @RequestParam(defaultValue = "") String depositor,
                      @RequestParam(defaultValue = "") String receiptType, @RequestParam(defaultValue = "") String receiptNo,
                      HttpSession s, HttpServletRequest req, RedirectAttributes ra) {
        Who w = payer(s, req, no);
        if (w == null) return needLogin(no);
        try {
            boolean done = orders.pay(w, no, new PayInput(method, card, cardType, installment, easy, carrier, mphone, bank, depositor, receiptType, receiptNo));
            if (!done) return "redirect:/pay/" + no;   // 입금 대기 안내 화면
            ra.addFlashAttribute("msg", "결제가 끝났어요. 주문이 접수됐어요");
            return "redirect:" + detail(w, no);
        } catch (RuntimeException e) {
            ra.addFlashAttribute("err", Db.friendly(e));
            return "redirect:/pay/" + no + "?method=" + URLEncoder.encode(method, StandardCharsets.UTF_8);
        }
    }

    /** 가상계좌 입금 (데모: 은행 입금 알림 대신 버튼) */
    @PostMapping("/pay/{no}/deposit")
    public String deposit(@PathVariable String no, HttpSession s, HttpServletRequest req, RedirectAttributes ra) {
        Who w = payer(s, req, no);
        if (w == null) return needLogin(no);
        try {
            orders.vbankDeposit(w, no);
            ra.addFlashAttribute("msg", "입금이 확인됐어요. 주문이 접수됐어요");
            return "redirect:" + detail(w, no);
        } catch (RuntimeException e) {
            ra.addFlashAttribute("err", Db.friendly(e));
            return "redirect:/pay/" + no;
        }
    }

    @PostMapping("/pay/{no}/reset")
    public String reset(@PathVariable String no, HttpSession s, HttpServletRequest req, RedirectAttributes ra) {
        Who w = payer(s, req, no);
        if (w == null) return needLogin(no);
        try {
            orders.resetPending(w, no);
            ra.addFlashAttribute("msg", "입금 대기를 접었어요. 다른 결제수단을 골라 주세요");
        } catch (RuntimeException e) {
            ra.addFlashAttribute("err", Db.friendly(e));
        }
        return "redirect:/pay/" + no;
    }

    // ── 마이페이지 ─────────────────────────────────────

    @GetMapping("/my/orders")
    public String myOrders(HttpSession s, Model m) {
        m.addAttribute("orders", db.list("""
                SELECT o.ORDER_NO, DATE_FORMAT(o.ORDERED_AT, '%Y-%m-%d %H:%i') ORDERED, o.ORDER_STATUS, o.FINAL_AMOUNT,
                       (SELECT CONCAT(MIN(d.PRODUCT_NAME), IF(COUNT(*) > 1, CONCAT(' 외 ', COUNT(*) - 1, '건'), '')) FROM ORDER_DETAIL d WHERE d.ORDER_NO = o.ORDER_NO) ITEMS
                  FROM ORDERS o WHERE o.MEMBER_ID = ? ORDER BY o.ORDERED_AT DESC, o.ORDER_NO DESC""", Auth.member(s).id()));
        return "store/my_orders";
    }

    @GetMapping("/my/orders/{no}")
    public String myOrder(@PathVariable String no, HttpSession s, Model m) {
        if (!OrderView.load(db, no, Auth.member(s).id(), m)) return "redirect:/my/orders";
        m.addAttribute("claims", claims.claims(no));
        m.addAttribute("claimable", claims.claimable(no));
        m.addAttribute("exOptions", claims.exchangeOptions(no));
        m.addAttribute("reasons", shop.order.ClaimService.REASONS);
        m.addAttribute("base", "/my/orders");
        m.addAttribute("claimBase", "/my/claims");
        m.addAttribute("claimDays", shop.order.ClaimService.DAYS);
        return "store/my_order";
    }

    @PostMapping("/my/orders/{no}/cancel")
    public String cancel(@PathVariable String no, @RequestParam(defaultValue = "고객 변심") String reason, HttpSession s, HttpServletRequest req, RedirectAttributes ra) {
        return act(ra, no, "주문을 취소했어요", () -> orders.cancel(who(s, req), no, reason));
    }

    @PostMapping("/my/orders/{no}/confirm")
    public String confirm(@PathVariable String no, HttpSession s, HttpServletRequest req, RedirectAttributes ra) {
        return act(ra, no, "구매확정했어요", () -> orders.confirm(who(s, req), no));
    }

    private static String act(RedirectAttributes ra, String no, String ok, Runnable r) {
        try {
            r.run();
            ra.addFlashAttribute("msg", ok);
        } catch (RuntimeException e) {
            ra.addFlashAttribute("err", Db.friendly(e));
        }
        return "redirect:/my/orders/" + no;
    }
}

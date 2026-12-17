package shop.web;

import org.springframework.stereotype.Controller;
import org.springframework.ui.Model;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.servlet.mvc.support.RedirectAttributes;

import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpSession;
import shop.Db;
import shop.ShopException;
import shop.auth.Auth;
import shop.auth.Security;
import shop.order.OrderService;
import shop.order.OrderService.Who;
import shop.order.ShippingService;

/**
 * 관리자: 현황, 주문 검색·상세, 발송 처리, 주문 취소.
 * 권한은 관리자메뉴권한(ADMIN_MENU): 주문 처리 = 취소, 배송 처리 = 발송. 조회 권한만 있으면 버튼이 안 보이고 막힘
 */
@Controller
public class AdminController {
    private final Db db;
    private final Auth auth;
    private final OrderService orders;
    private final ShippingService shipping;
    private final shop.order.ClaimService claims;

    public AdminController(Db db, Auth auth, OrderService orders, ShippingService shipping, shop.order.ClaimService claims) {
        this.claims = claims;
        this.db = db;
        this.auth = auth;
        this.orders = orders;
        this.shipping = shipping;
    }

    @GetMapping("/admin/login")
    public String loginForm() {
        return "admin/login";
    }

    @PostMapping("/admin/login")
    public String login(@RequestParam String adminId, @RequestParam String password, HttpServletRequest req, RedirectAttributes ra) {
        String id = adminId.trim(), ip = req.getRemoteAddr();
        String blocked = auth.adminBlocked(id, ip);
        if (blocked != null) {
            ra.addFlashAttribute("err", blocked);
            return "redirect:/admin/login";
        }
        Auth.Admin a = auth.loginAdmin(id, password);
        auth.adminResult(id, ip, a != null);
        if (a == null) {
            ra.addFlashAttribute("err", "아이디 또는 비밀번호가 맞지 않거나, 재직 중인 관리자가 아니에요");
            return "redirect:/admin/login";
        }
        Security.renew(req);
        req.getSession().setAttribute(Auth.ADMIN, a);
        return "redirect:/admin";
    }

    @PostMapping("/admin/logout")
    public String logout(HttpServletRequest req) {
        req.getSession().removeAttribute(Auth.ADMIN);
        Security.renew(req);
        return "redirect:/admin/login";
    }

    @GetMapping("/admin")
    public String dashboard(Model m) {
        m.addAttribute("byStatus", db.list("""
                SELECT s.ST, COUNT(o.ORDER_NO) CNT FROM (SELECT '주문접수' ST, 1 K UNION ALL SELECT '상품준비중', 2 UNION ALL SELECT '배송중', 3
                       UNION ALL SELECT '배송완료', 4 UNION ALL SELECT '구매확정', 5 UNION ALL SELECT '주문취소', 6) s
                  LEFT JOIN ORDERS o ON o.ORDER_STATUS = s.ST GROUP BY s.ST, s.K ORDER BY s.K"""));
        m.addAttribute("today", db.one("""
                SELECT COUNT(*) ORDERS, IFNULL(SUM(CASE WHEN p.PAY_STATUS = '결제완료' THEN o.FINAL_AMOUNT END), 0) PAID
                  FROM ORDERS o LEFT JOIN PAYMENT p ON p.ORDER_NO = o.ORDER_NO WHERE o.ORDERED_AT >= CURDATE()"""));
        m.addAttribute("lowStock", db.list("""
                SELECT p.PRODUCT_ID, p.PRODUCT_NAME, o.COLOR_NAME, o.SIZE_NAME, o.STOCK_QTY, o.SAFETY_STOCK, o.OPTION_STATUS
                  FROM PRODUCT_OPTION o JOIN PRODUCT p ON p.PRODUCT_ID = o.PRODUCT_ID
                 WHERE o.STOCK_QTY <= o.SAFETY_STOCK AND o.OPTION_STATUS <> '숨김' ORDER BY o.STOCK_QTY, p.PRODUCT_ID"""));
        m.addAttribute("toShip", db.num("""
                SELECT COUNT(*) FROM ORDERS o WHERE o.ORDER_STATUS = '상품준비중'
                   AND NOT EXISTS (SELECT 1 FROM SHIPMENT s JOIN DISPATCH d ON d.SHIPMENT_ID = s.SHIPMENT_ID WHERE s.ORDER_NO = o.ORDER_NO AND d.SHIPMENT_STATUS <> '배송취소')"""));
        return "admin/dashboard";
    }

    @GetMapping("/admin/orders")
    public String orders(@RequestParam(defaultValue = "") String status, @RequestParam(defaultValue = "") String q,
                         @RequestParam(defaultValue = "") String from, @RequestParam(defaultValue = "") String to, Model m) {
        String like = q.isBlank() ? null : "%" + q.trim() + "%";
        m.addAttribute("orders", db.list("""
                SELECT o.ORDER_NO, DATE_FORMAT(o.ORDERED_AT, '%m-%d %H:%i') ORDERED, o.ORDERER_NAME, o.MEMBER_ID, o.GUEST_ID, o.ORDER_STATUS, o.FINAL_AMOUNT,
                       p.PAY_STATUS,
                       (SELECT CONCAT(MIN(d.PRODUCT_NAME), IF(COUNT(*) > 1, CONCAT(' 외 ', COUNT(*) - 1), '')) FROM ORDER_DETAIL d WHERE d.ORDER_NO = o.ORDER_NO) ITEMS,
                       (SELECT COUNT(*) FROM CLAIM c WHERE c.ORDER_NO = o.ORDER_NO AND c.CLAIM_STATUS NOT IN ('완료', '거절', '철회')) CLAIMS
                  FROM ORDERS o LEFT JOIN PAYMENT p ON p.ORDER_NO = o.ORDER_NO
                 WHERE (? = '' OR o.ORDER_STATUS = ?)
                   AND (? IS NULL OR o.ORDER_NO LIKE ? OR o.ORDERER_NAME LIKE ? OR o.RECEIVER_NAME LIKE ?)
                   AND (? = '' OR o.ORDERED_AT >= ?) AND (? = '' OR o.ORDERED_AT < DATE(?) + INTERVAL 1 DAY)
                 ORDER BY o.ORDERED_AT DESC, o.ORDER_NO DESC LIMIT 300""",
                status, status, like, like, like, like, from, from.isEmpty() ? null : from, to, to.isEmpty() ? null : to));
        m.addAttribute("status", status);
        m.addAttribute("q", q);
        m.addAttribute("from", from);
        m.addAttribute("to", to);
        return "admin/orders";
    }

    @GetMapping("/admin/orders/{no}")
    public String order(@PathVariable String no, Model m) {
        if (!OrderView.load(db, no, null, m)) return "redirect:/admin/orders";
        m.addAttribute("claims", claims.claims(no));
        m.addAttribute("waitingBank", db.num("""
                SELECT COUNT(*) FROM PAYMENT p JOIN PAYMENT_DETAIL d ON d.PAYMENT_ID = p.PAYMENT_ID
                 WHERE p.ORDER_NO = ? AND d.PAY_METHOD = '무통장입금' AND d.APPROVAL_STATUS = '승인대기'""", no) > 0);
        m.addAttribute("carriers", db.list("SELECT CARRIER_CODE, CARRIER_NAME FROM CARRIER WHERE USE_YN = 'Y' ORDER BY CARRIER_CODE"));
        return "admin/order";
    }

    @PostMapping("/admin/orders/{no}/dispatch")
    public String dispatch(@PathVariable String no, @RequestParam String carrier, @RequestParam String tracking, HttpSession s, HttpServletRequest req, RedirectAttributes ra) {
        return act(s, req, ra, no, "배송", "발송 등록했어요 (배송대기)", w -> shipping.register(w, no, carrier, tracking.trim()));
    }

    @PostMapping("/admin/orders/{no}/dispatch/{id}/next")
    public String next(@PathVariable String no, @PathVariable long id, HttpSession s, HttpServletRequest req, RedirectAttributes ra) {
        return act(s, req, ra, no, "배송", "발송 상태를 다음 단계로 바꿨어요", w -> shipping.advance(w, id));
    }

    @PostMapping("/admin/orders/{no}/cancel")
    public String cancel(@PathVariable String no, @RequestParam String reason, HttpSession s, HttpServletRequest req, RedirectAttributes ra) {
        return act(s, req, ra, no, "주문", "주문을 취소했어요 (결제했으면 환불·재고 복원까지)", w -> {
            if (reason.isBlank()) throw new ShopException("취소 사유를 적어 주세요");
            orders.cancel(w, no, reason.trim());
        });
    }

    /** 무통장입금: 통장에 들어온 돈을 확인하고 그 결제에 연결 → 결제완료 */
    @PostMapping("/admin/orders/{no}/deposit")
    public String deposit(@PathVariable String no, HttpSession s, HttpServletRequest req, RedirectAttributes ra) {
        return act(s, req, ra, no, "주문", "입금을 확인했어요. 결제완료 → 상품준비중", w -> orders.confirmDeposit(w, no));
    }

    private String act(HttpSession s, HttpServletRequest req, RedirectAttributes ra, String no, String menu, String ok,
                       java.util.function.Consumer<Who> work) {
        Auth.Admin a = Auth.admin(s);
        try {
            if (!a.can(menu)) throw new ShopException(menu + " 처리 권한이 없어요 (관리자메뉴권한)");
            work.accept(new Who(null, a.id(), req.getRemoteAddr()));
            ra.addFlashAttribute("msg", ok);
        } catch (RuntimeException e) {
            ra.addFlashAttribute("err", Db.friendly(e));
        }
        return "redirect:/admin/orders/" + no;
    }
}

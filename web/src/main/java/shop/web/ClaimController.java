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
import shop.auth.Auth;
import shop.order.ClaimService;
import shop.order.OrderService.Who;

/** 교환·반품: 고객 신청·철회, 관리자 승인(회수)·거절·회수 도착·검수 완료 */
@Controller
public class ClaimController {
    private final Db db;
    private final ClaimService claims;

    public ClaimController(Db db, ClaimService claims) {
        this.db = db;
        this.claims = claims;
    }

    // ── 고객 ─────────────────────────────────────

    @GetMapping("/my/claims")
    public String myClaims(HttpSession s, Model m) {
        m.addAttribute("list", db.list("""
                SELECT c.CLAIM_ID, c.ORDER_NO, c.CLAIM_TYPE, c.CLAIM_STATUS, c.CLAIM_QTY, c.REASON_TYPE, c.REFUND_AMOUNT, c.REJECT_REASON,
                       DATE_FORMAT(c.REQUESTED_AT, '%Y-%m-%d') REQUESTED, d.PRODUCT_NAME, d.OPTION_NAME, d.IMAGE_URL
                  FROM CLAIM c JOIN ORDERS o ON o.ORDER_NO = c.ORDER_NO JOIN ORDER_DETAIL d ON d.ORDER_NO = c.ORDER_NO AND d.ORDER_CODE = c.ORDER_CODE
                 WHERE o.MEMBER_ID = ? ORDER BY c.CLAIM_ID DESC""", Auth.member(s).id()));
        m.addAttribute("claimable", db.list("""
                SELECT o.ORDER_NO, DATE_FORMAT(o.STATUS_CHANGED_AT, '%Y-%m-%d') DELIVERED, DATE_FORMAT(o.STATUS_CHANGED_AT + INTERVAL ? DAY, '%m-%d') UNTIL,
                       (SELECT CONCAT((SELECT d1.PRODUCT_NAME FROM ORDER_DETAIL d1 WHERE d1.ORDER_NO = o.ORDER_NO ORDER BY d1.ORDER_CODE LIMIT 1),
                                      IF(COUNT(*) > 1, CONCAT(' 외 ', COUNT(*) - 1, '건'), '')) FROM ORDER_DETAIL d WHERE d.ORDER_NO = o.ORDER_NO) ITEMS
                  FROM ORDERS o WHERE o.MEMBER_ID = ? AND o.ORDER_STATUS = '배송완료' AND o.STATUS_CHANGED_AT >= NOW() - INTERVAL ? DAY
                 ORDER BY o.STATUS_CHANGED_AT DESC""", ClaimService.DAYS, Auth.member(s).id(), ClaimService.DAYS));
        m.addAttribute("tab", "claims");
        return "store/my_claims";
    }

    @PostMapping("/my/orders/{no}/claim")
    public String request(@PathVariable String no, @RequestParam int orderCode, @RequestParam(defaultValue = "") String type,
                          @RequestParam(defaultValue = "1") int qty, @RequestParam(defaultValue = "") String reason,
                          @RequestParam(defaultValue = "") String detail, @RequestParam(required = false) Integer exchangeOption,
                          HttpSession s, HttpServletRequest req, RedirectAttributes ra) {
        try {
            long id = claims.request(new Who(Auth.member(s).id(), null, req.getRemoteAddr()), no, orderCode, type, qty, reason, detail, exchangeOption);
            ra.addFlashAttribute("msg", type + " 신청을 접수했어요 (신청 번호 " + id + "). 승인되면 택배 기사님이 방문해 회수해요");
        } catch (RuntimeException e) {
            ra.addFlashAttribute("err", Db.friendly(e));
        }
        return "redirect:/my/orders/" + no;
    }

    @PostMapping("/my/claims/{id}/withdraw")
    public String withdraw(@PathVariable long id, HttpSession s, HttpServletRequest req, RedirectAttributes ra) {
        String no = orderOf(id);
        try {
            claims.withdraw(new Who(Auth.member(s).id(), null, req.getRemoteAddr()), id);
            ra.addFlashAttribute("msg", "신청을 철회했어요");
        } catch (RuntimeException e) {
            ra.addFlashAttribute("err", Db.friendly(e));
        }
        return no == null ? "redirect:/my/claims" : "redirect:/my/orders/" + no;
    }

    private String orderOf(long claimId) {
        var r = db.one("SELECT ORDER_NO FROM CLAIM WHERE CLAIM_ID = ?", claimId);
        return r == null ? null : (String) r.get("ORDER_NO");
    }
}

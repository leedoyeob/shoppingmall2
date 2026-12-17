package shop.web;

import java.net.URLEncoder;
import java.nio.charset.StandardCharsets;
import java.util.List;
import java.util.Map;
import java.util.UUID;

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
import shop.auth.PhoneCode;
import shop.order.ClaimService;
import shop.order.OrderService;
import shop.order.OrderService.Benefit;
import shop.order.OrderService.Line;
import shop.order.OrderService.Receiver;
import shop.order.OrderService.Who;

/**
 * 비회원 주문·조회 (관리자 화면 백엔드의 GuestOrderController와 같은 규칙).
 * 주문: 휴대폰 인증 → 주문서 → 결제(/pay/{no}, 방금 주문한 브라우저는 30분 조회 권한).
 * 조회: 주문번호 + 주문할 때 인증한 휴대폰 → 인증번호 → 그 주문을 30분 동안 보고 취소·구매확정·교환반품 신청.
 */
@Controller
public class GuestController {
    private static final String MISMATCH = "주문번호나 휴대폰 번호가 맞지 않아요. 주문할 때 인증한 번호를 넣어 주세요";
    private final Db db;
    private final OrderService orders;
    private final ClaimService claims;
    private final PhoneCode phones;

    public GuestController(Db db, OrderService orders, ClaimService claims, PhoneCode phones) {
        this.db = db;
        this.orders = orders;
        this.claims = claims;
        this.phones = phones;
    }

    private static void sent(RedirectAttributes ra, String code) {
        ra.addFlashAttribute("msg", "인증번호를 보냈어요. 3분 안에 넣어 주세요" + (code != null ? " (데모: 인증번호 " + code + ")" : ""));
    }

    // ── 비회원 주문 ─────────────────────────────────────

    @GetMapping("/guest/order")
    public String form(@RequestParam(defaultValue = "0") int direct, HttpSession s, Model m, RedirectAttributes ra) {
        if (Auth.member(s) != null) return "redirect:/order/form?direct=" + direct;
        List<Line> lines = OrderController.lines(s, direct == 1);
        if (lines == null || lines.isEmpty()) return "redirect:/cart";
        try {
            m.addAttribute("q", orders.quote(null, lines, null, Benefit.NONE));
        } catch (RuntimeException e) {
            ra.addFlashAttribute("err", Db.friendly(e));
            return "redirect:/cart";
        }
        m.addAttribute("direct", direct);
        m.addAttribute("verified", phones.verified(s, PhoneCode.GUEST_ORDER, null));
        m.addAttribute("pending", phones.pending(s, PhoneCode.GUEST_ORDER));
        m.addAttribute("requestKey", UUID.randomUUID().toString());
        m.addAttribute("methods", OrderService.METHODS);
        return "store/guest_order";
    }

    @PostMapping("/guest/order/phone/send")
    public String sendOrderCode(@RequestParam(defaultValue = "0") int direct, @RequestParam(defaultValue = "") String name,
                                @RequestParam(defaultValue = "") String phone, HttpSession s, RedirectAttributes ra) {
        try {
            if (name.isBlank() || name.trim().length() > 50) throw new ShopException("주문하시는 분 이름을 적어 주세요");
            sent(ra, phones.send(s, PhoneCode.GUEST_ORDER, phone, name.trim()));
        } catch (RuntimeException e) {
            ra.addFlashAttribute("err", Db.friendly(e));
        }
        return "redirect:/guest/order?direct=" + direct;
    }

    @PostMapping("/guest/order/phone/verify")
    public String verifyOrderCode(@RequestParam(defaultValue = "0") int direct, @RequestParam(defaultValue = "") String code, HttpSession s, RedirectAttributes ra) {
        PhoneCode.Attempt p = phones.pending(s, PhoneCode.GUEST_ORDER);
        try {
            if (p == null) throw new ShopException("인증번호를 먼저 받아 주세요");
            phones.verify(s, PhoneCode.GUEST_ORDER, p.phone(), p.ref(), code);
            ra.addFlashAttribute("msg", "휴대폰 인증을 마쳤어요. 배송지와 결제 수단을 골라 주세요");
        } catch (RuntimeException e) {
            ra.addFlashAttribute("err", Db.friendly(e));
        }
        return "redirect:/guest/order?direct=" + direct;
    }

    @PostMapping("/guest/order/phone/reset")
    public String resetOrderCode(@RequestParam(defaultValue = "0") int direct, HttpSession s) {
        phones.clear(s, PhoneCode.GUEST_ORDER);
        return "redirect:/guest/order?direct=" + direct;
    }

    @PostMapping("/guest/order")
    public String place(@RequestParam int direct, @RequestParam String requestKey, @RequestParam(defaultValue = "") String email,
                        @RequestParam(defaultValue = "") String name, @RequestParam(defaultValue = "") String phone,
                        @RequestParam(defaultValue = "") String zipcode, @RequestParam(defaultValue = "") String road, @RequestParam(defaultValue = "") String detail,
                        @RequestParam(defaultValue = "") String message, @RequestParam(defaultValue = "") String agree, @RequestParam(defaultValue = "") String agree2,
                        @RequestParam(defaultValue = "카드") String method, HttpSession s, HttpServletRequest req, RedirectAttributes ra) {
        String back = "redirect:/guest/order?direct=" + direct;
        PhoneCode.Attempt v = phones.verified(s, PhoneCode.GUEST_ORDER, null);
        if (v == null) { ra.addFlashAttribute("err", "휴대폰 인증을 해 주세요 (인증 뒤 30분 안에 주문)"); return back; }
        List<Line> lines = OrderController.lines(s, direct == 1);
        if (lines == null || lines.isEmpty()) return "redirect:/cart";
        if (!"Y".equals(agree) || !"Y".equals(agree2)) { ra.addFlashAttribute("err", "필수 동의 항목에 체크해 주세요"); return back; }
        if (name.isBlank() || !phone.matches("01\\d-?\\d{3,4}-?\\d{4}") || !zipcode.matches("\\d{5}") || road.isBlank()) {
            ra.addFlashAttribute("err", "받는 분·휴대전화(010-0000-0000)·우편번호(숫자 5자리)·주소를 확인해 주세요");
            return back;
        }
        String channel = String.valueOf(req.getHeader("User-Agent")).contains("Mobile") ? "모바일웹" : "PC웹";
        try {
            Object[] r = orders.placeGuest(req.getRemoteAddr(), v, v.ref(), email, lines,
                    new Receiver(name.trim(), phone.trim(), zipcode, road.trim(), blank(detail), blank(message)), direct == 1 ? "바로구매" : "장바구니", channel, requestKey);
            String no = (String) r[0];
            GuestAccess.grant(s, no, (Long) r[1]);
            if (direct == 1) s.removeAttribute("buyNow"); else StoreController.cart(s).clear();
            phones.clear(s, PhoneCode.GUEST_ORDER);
            ra.addFlashAttribute("msg", "주문번호 " + no + " — 주문 조회 때 필요하니 꼭 적어 두세요");
            return "redirect:/pay/" + no + "?method=" + URLEncoder.encode(method, StandardCharsets.UTF_8);
        } catch (RuntimeException e) {
            ra.addFlashAttribute("err", Db.friendly(e));
            return back;
        }
    }

    private static String blank(String v) {
        return v == null || v.isBlank() ? null : v.trim();
    }

    // ── 비회원 주문 조회 ─────────────────────────────────────

    @GetMapping("/guest/orders")
    public String lookup(HttpSession s, Model m) {
        m.addAttribute("pending", phones.pending(s, PhoneCode.GUEST_LOOKUP));
        return "store/guest_lookup";
    }

    /** 주문번호 + 주문할 때 인증한 번호가 맞을 때만 보냄. 어느 쪽이 틀렸는지는 말하지 않음 */
    @PostMapping("/guest/orders/send")
    public String sendLookup(@RequestParam(defaultValue = "") String orderNo, @RequestParam(defaultValue = "") String phone, HttpSession s, RedirectAttributes ra) {
        try {
            String p = PhoneCode.normalize(phone);
            Map<String, Object> g = db.one("""
                    SELECT o.ORDER_NO, g.GUEST_PHONE, g.GUEST_STATUS FROM ORDERS o JOIN GUEST g ON g.GUEST_ID = o.GUEST_ID WHERE o.ORDER_NO = ?""", orderNo.trim());
            if (g == null || !"주문진행".equals(g.get("GUEST_STATUS")) || !p.equals(g.get("GUEST_PHONE"))) throw new ShopException(MISMATCH);
            sent(ra, phones.send(s, PhoneCode.GUEST_LOOKUP, p, orderNo.trim()));
        } catch (RuntimeException e) {
            ra.addFlashAttribute("err", Db.friendly(e));
        }
        return "redirect:/guest/orders";
    }

    /** 맞으면 조회 권한 + 비회원휴대전화인증이력(주문조회·성공). 5번 틀리거나 만료되면 실패 1행 */
    @PostMapping("/guest/orders/verify")
    public String verifyLookup(@RequestParam(defaultValue = "") String code, HttpSession s, HttpServletRequest req, RedirectAttributes ra) {
        PhoneCode.Attempt p = phones.pending(s, PhoneCode.GUEST_LOOKUP);
        if (p == null) { ra.addFlashAttribute("err", "인증번호를 먼저 받아 주세요"); return "redirect:/guest/orders"; }
        Map<String, Object> g = db.one("SELECT o.GUEST_ID FROM ORDERS o JOIN GUEST g ON g.GUEST_ID = o.GUEST_ID WHERE o.ORDER_NO = ? AND g.GUEST_STATUS = '주문진행'", p.ref());
        if (g == null) { ra.addFlashAttribute("err", MISMATCH); return "redirect:/guest/orders"; }
        long guestId = ((Number) g.get("GUEST_ID")).longValue();
        try {
            PhoneCode.Attempt ok = phones.verify(s, PhoneCode.GUEST_LOOKUP, p.phone(), p.ref(), code);
            logAuth(guestId, true, ok, req.getRemoteAddr());
            phones.clear(s, PhoneCode.GUEST_LOOKUP);
            GuestAccess.grant(s, p.ref(), guestId);
            return "redirect:/guest/orders/" + p.ref();
        } catch (RuntimeException e) {
            PhoneCode.Attempt now = phones.pending(s, PhoneCode.GUEST_LOOKUP);
            if (now != null && now.verifiedAt() == null && (now.tries() >= 5 || java.time.LocalDateTime.now().isAfter(now.expiresAt()))) {
                logAuth(guestId, false, now, req.getRemoteAddr());   // 이 인증은 실패로 끝남
                phones.clear(s, PhoneCode.GUEST_LOOKUP);
            }
            ra.addFlashAttribute("err", Db.friendly(e));
            return "redirect:/guest/orders";
        }
    }

    private void logAuth(long guestId, boolean ok, PhoneCode.Attempt a, String ip) {
        db.txRun(null, ip, () -> db.update("""
                INSERT INTO GUEST_PHONE_AUTH (GUEST_ID, AUTH_PURPOSE, AUTH_METHOD, SUCCESS_YN, REQUESTED_AT, VERIFIED_AT, EXPIRES_AT, ATTEMPT_COUNT, PROVIDER_TX_ID, ACCESS_IP, CREATED_BY)
                VALUES (?, '주문조회', 'SMS_OTP', ?, ?, ?, ?, ?, ?, ?, 'GUEST')""",
                guestId, ok ? "Y" : "N", a.sentAt(), ok ? a.verifiedAt() : null, a.expiresAt(), a.tries(), a.txId(), ip));
    }

    @PostMapping("/guest/orders/restart")
    public String restartLookup(HttpSession s) {
        phones.clear(s, PhoneCode.GUEST_LOOKUP);
        return "redirect:/guest/orders";
    }

    @PostMapping("/guest/orders/end")
    public String end(HttpSession s, RedirectAttributes ra) {
        GuestAccess.end(s);
        ra.addFlashAttribute("msg", "비회원 주문 조회를 마쳤어요");
        return "redirect:/";
    }

    private Who guest(HttpSession s, HttpServletRequest req, String no) {
        Long g = GuestAccess.guestId(s, no);
        return g == null ? null : Who.guest(g, req.getRemoteAddr());
    }

    @GetMapping("/guest/orders/{no}")
    public String order(@PathVariable String no, HttpSession s, HttpServletRequest req, Model m, RedirectAttributes ra) {
        if (guest(s, req, no) == null) {
            ra.addFlashAttribute("err", "주문 조회 인증이 끝났어요. 주문번호와 휴대폰 번호로 다시 조회해 주세요");
            return "redirect:/guest/orders";
        }
        if (!OrderView.load(db, no, null, m)) return "redirect:/guest/orders";
        m.addAttribute("claims", claims.claims(no));
        m.addAttribute("claimable", claims.claimable(no));
        m.addAttribute("exOptions", claims.exchangeOptions(no));
        m.addAttribute("reasons", ClaimService.REASONS);
        m.addAttribute("claimDays", ClaimService.DAYS);
        m.addAttribute("base", "/guest/orders");
        m.addAttribute("claimBase", "/guest/orders/" + no + "/claims");
        m.addAttribute("guestView", true);
        return "store/my_order";
    }

    private String act(HttpSession s, HttpServletRequest req, RedirectAttributes ra, String no, String ok, java.util.function.Consumer<Who> work) {
        Who w = guest(s, req, no);
        if (w == null) {
            ra.addFlashAttribute("err", "주문 조회 인증이 끝났어요. 다시 조회해 주세요");
            return "redirect:/guest/orders";
        }
        try {
            work.accept(w);
            ra.addFlashAttribute("msg", ok);
        } catch (RuntimeException e) {
            ra.addFlashAttribute("err", Db.friendly(e));
        }
        return "redirect:/guest/orders/" + no;
    }

    @PostMapping("/guest/orders/{no}/cancel")
    public String cancel(@PathVariable String no, @RequestParam(defaultValue = "고객 변심") String reason, HttpSession s, HttpServletRequest req, RedirectAttributes ra) {
        return act(s, req, ra, no, "주문을 취소했어요", w -> orders.cancel(w, no, reason));
    }

    @PostMapping("/guest/orders/{no}/confirm")
    public String confirm(@PathVariable String no, HttpSession s, HttpServletRequest req, RedirectAttributes ra) {
        return act(s, req, ra, no, "구매확정했어요", w -> orders.confirm(w, no));
    }

    @PostMapping("/guest/orders/{no}/claim")
    public String claim(@PathVariable String no, @RequestParam int orderCode, @RequestParam(defaultValue = "") String type,
                        @RequestParam(defaultValue = "1") int qty, @RequestParam(defaultValue = "") String reason,
                        @RequestParam(defaultValue = "") String detail, @RequestParam(required = false) Integer exchangeOption,
                        HttpSession s, HttpServletRequest req, RedirectAttributes ra) {
        return act(s, req, ra, no, type + " 신청을 접수했어요. 승인되면 택배 기사님이 방문해 회수해요",
                w -> claims.request(w, no, orderCode, type, qty, reason, detail, exchangeOption));
    }

    @PostMapping("/guest/orders/{no}/claims/{id}/withdraw")
    public String withdraw(@PathVariable String no, @PathVariable long id, HttpSession s, HttpServletRequest req, RedirectAttributes ra) {
        return act(s, req, ra, no, "신청을 철회했어요", w -> claims.withdraw(w, id));
    }
}

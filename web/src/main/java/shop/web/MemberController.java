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
import shop.auth.Security;
import shop.member.MemberService;

/** 회원가입·약관과 마이페이지(정보 수정, 비밀번호, 배송지, 쿠폰함, 적립금, 탈퇴) */
@Controller
public class MemberController {
    private final Db db;
    private final Auth auth;
    private final MemberService members;

    public MemberController(Db db, Auth auth, MemberService members) {
        this.db = db;
        this.auth = auth;
        this.members = members;
    }

    // ── 가입·약관 ─────────────────────────────────────

    @GetMapping("/join")
    public String joinForm(HttpSession s, Model m) {
        if (Auth.member(s) != null) return "redirect:/my";
        terms(m);
        m.addAttribute("joinPoint", MemberService.JOIN_POINT);
        m.addAttribute("welcome", db.list("SELECT COUPON_NAME FROM COUPON WHERE AUTO_ISSUE_YN = 'Y' AND AUTO_ISSUE_CONDITION = '가입축하' AND COUPON_STATUS = '발급중'"));
        return "store/join";
    }

    @PostMapping("/join")
    public String join(@RequestParam(defaultValue = "") String loginId, @RequestParam(defaultValue = "") String password,
                       @RequestParam(defaultValue = "") String password2, @RequestParam(defaultValue = "") String name,
                       @RequestParam(defaultValue = "") String phone, @RequestParam(defaultValue = "") String email,
                       @RequestParam(defaultValue = "") String birth, @RequestParam(defaultValue = "") String gender,
                       @RequestParam(defaultValue = "false") boolean agreeTerms, @RequestParam(defaultValue = "false") boolean agreePrivacy,
                       @RequestParam(defaultValue = "false") boolean agreeMarketing, @RequestParam(defaultValue = "false") boolean over14,
                       HttpServletRequest req, RedirectAttributes ra) {
        try {
            long id = members.join(new MemberService.Join(loginId, password, password2, name, phone, email, birth, gender,
                    agreeTerms, agreePrivacy, agreeMarketing, over14), req.getRemoteAddr());
            Security.renew(req);
            req.getSession().setAttribute(Auth.MEMBER, auth.member(id));
            ra.addFlashAttribute("msg", "가입을 환영해요! 가입축하 쿠폰과 적립금 " + String.format("%,d", MemberService.JOIN_POINT) + "원을 넣어 드렸어요");
            return "redirect:/my";
        } catch (RuntimeException e) {
            ra.addFlashAttribute("err", Db.friendly(e));
            ra.addFlashAttribute("form", java.util.Map.of("loginId", loginId, "name", name, "phone", phone, "email", email, "birth", birth, "gender", gender));
            return "redirect:/join";
        }
    }

    @GetMapping("/terms")
    public String terms(Model m) {
        m.addAttribute("terms", db.list("""
                SELECT TERMS_ID, TERMS_TYPE, TERMS_VERSION, REQUIRED_YN, TERMS_CONTENT, DATE_FORMAT(EFFECTIVE_DATE, '%Y-%m-%d') EFFECTIVE
                  FROM TERMS WHERE TERMS_STATUS = '시행중' AND TERMS_TYPE IN ('이용약관', '개인정보', '쇼핑정보 수신')
                 ORDER BY FIELD(TERMS_TYPE, '이용약관', '개인정보', '쇼핑정보 수신')"""));
        return "store/terms";
    }

    // ── 마이페이지 ─────────────────────────────────────

    @GetMapping("/my")
    public String my(HttpSession s, Model m) {
        long id = Auth.member(s).id();
        m.addAttribute("p", members.profile(id));
        m.addAttribute("counts", db.one("""
                SELECT SUM(ORDER_STATUS = '주문접수') WAIT, SUM(ORDER_STATUS = '상품준비중') READY, SUM(ORDER_STATUS = '배송중') SHIP,
                       SUM(ORDER_STATUS = '배송완료') DONE, SUM(ORDER_STATUS = '구매확정') CONFIRMED,
                       (SELECT COUNT(*) FROM MEMBER_COUPON WHERE MEMBER_ID = ? AND HOLD_STATUS = '사용가능' AND EXPIRES_AT > NOW()) COUPONS,
                       (SELECT COUNT(*) FROM CLAIM c JOIN ORDERS x ON x.ORDER_NO = c.ORDER_NO WHERE x.MEMBER_ID = ? AND c.CLAIM_STATUS IN ('접수', '승인', '회수중')) CLAIMS
                  FROM ORDERS WHERE MEMBER_ID = ?""", id, id, id));
        m.addAttribute("expiring", members.expiringSoon(id));
        m.addAttribute("recent", db.list("""
                SELECT o.ORDER_NO, DATE_FORMAT(o.ORDERED_AT, '%Y-%m-%d') ORDERED, o.ORDER_STATUS, o.FINAL_AMOUNT,
                       (SELECT d.IMAGE_URL FROM ORDER_DETAIL d WHERE d.ORDER_NO = o.ORDER_NO ORDER BY d.ORDER_CODE LIMIT 1) IMG,
                       (SELECT CONCAT((SELECT d1.PRODUCT_NAME FROM ORDER_DETAIL d1 WHERE d1.ORDER_NO = o.ORDER_NO ORDER BY d1.ORDER_CODE LIMIT 1),
                                      IF(COUNT(*) > 1, CONCAT(' 외 ', COUNT(*) - 1, '건'), '')) FROM ORDER_DETAIL d WHERE d.ORDER_NO = o.ORDER_NO) ITEMS
                  FROM ORDERS o WHERE o.MEMBER_ID = ? ORDER BY o.ORDERED_AT DESC, o.ORDER_NO DESC LIMIT 5""", id));
        m.addAttribute("tab", "home");
        return "store/my";
    }

    @GetMapping("/my/profile")
    public String profile(HttpSession s, Model m) {
        m.addAttribute("p", members.profile(Auth.member(s).id()));
        m.addAttribute("tab", "profile");
        return "store/my_profile";
    }

    @PostMapping("/my/profile")
    public String saveProfile(@RequestParam(defaultValue = "") String name, @RequestParam(defaultValue = "") String phone,
                              @RequestParam(defaultValue = "") String email, @RequestParam(defaultValue = "") String nickname,
                              @RequestParam(required = false) Integer height, @RequestParam(required = false) Integer weight,
                              HttpSession s, HttpServletRequest req, RedirectAttributes ra) {
        long id = Auth.member(s).id();
        return run(ra, "/my/profile", "회원정보를 저장했어요", () -> {
            members.updateProfile(id, new MemberService.Profile(name, phone, email, nickname, height, weight), req.getRemoteAddr());
            s.setAttribute(Auth.MEMBER, auth.member(id));       // 머리글 이름도 새로
        });
    }

    @PostMapping("/my/password")
    public String password(@RequestParam(defaultValue = "") String current, @RequestParam(defaultValue = "") String next,
                           @RequestParam(defaultValue = "") String next2, HttpSession s, HttpServletRequest req, RedirectAttributes ra) {
        long id = Auth.member(s).id();
        return run(ra, "/my/profile", "비밀번호를 바꿨어요", () -> {
            members.changePassword(id, current, next, next2, req.getRemoteAddr());
            Security.renew(req);                                 // 비밀번호를 바꾸면 세션 번호도 새로
            req.getSession().setAttribute(Auth.MEMBER, auth.member(id));
        });
    }

    @PostMapping("/my/marketing")
    public String marketing(@RequestParam(defaultValue = "false") boolean on, HttpSession s, HttpServletRequest req, RedirectAttributes ra) {
        return run(ra, "/my/profile", on ? "쇼핑정보 수신에 동의했어요" : "쇼핑정보 수신 동의를 철회했어요",
                () -> members.marketing(Auth.member(s).id(), on, req.getRemoteAddr()));
    }

    @GetMapping("/my/addresses")
    public String addresses(HttpSession s, Model m) {
        m.addAttribute("list", members.addresses(Auth.member(s).id()));
        m.addAttribute("tab", "addresses");
        return "store/my_addresses";
    }

    @PostMapping("/my/addresses")
    public String addAddress(@RequestParam(defaultValue = "") String alias, @RequestParam(defaultValue = "") String name,
                             @RequestParam(defaultValue = "") String phone, @RequestParam(defaultValue = "") String zipcode,
                             @RequestParam(defaultValue = "") String road, @RequestParam(defaultValue = "") String detail,
                             @RequestParam(defaultValue = "false") boolean makeDefault, HttpSession s, HttpServletRequest req, RedirectAttributes ra) {
        return run(ra, "/my/addresses", "배송지를 저장했어요", () -> members.addAddress(Auth.member(s).id(),
                new MemberService.Address(alias, name, phone, zipcode, road, detail, makeDefault), req.getRemoteAddr()));
    }

    @PostMapping("/my/addresses/{id}/default")
    public String defaultAddress(@PathVariable long id, HttpSession s, HttpServletRequest req, RedirectAttributes ra) {
        return run(ra, "/my/addresses", "기본 배송지로 정했어요", () -> members.defaultAddress(Auth.member(s).id(), id, req.getRemoteAddr()));
    }

    @PostMapping("/my/addresses/{id}/delete")
    public String deleteAddress(@PathVariable long id, HttpSession s, HttpServletRequest req, RedirectAttributes ra) {
        return run(ra, "/my/addresses", "배송지를 지웠어요", () -> members.deleteAddress(Auth.member(s).id(), id, req.getRemoteAddr()));
    }

    @GetMapping("/my/coupons")
    public String coupons(HttpSession s, Model m) {
        m.addAttribute("list", members.coupons(Auth.member(s).id()));
        m.addAttribute("tab", "coupons");
        return "store/my_coupons";
    }

    @GetMapping("/my/points")
    public String points(HttpSession s, Model m) {
        long id = Auth.member(s).id();
        m.addAttribute("p", members.profile(id));
        m.addAttribute("list", members.points(id));
        m.addAttribute("expiring", members.expiringSoon(id));
        m.addAttribute("pending", db.num("""
                SELECT IFNULL(SUM(d.ITEM_POINT), 0) FROM ORDERS o JOIN ORDER_DETAIL d ON d.ORDER_NO = o.ORDER_NO
                 WHERE o.MEMBER_ID = ? AND o.ORDER_STATUS IN ('상품준비중', '배송중', '배송완료') AND d.QUANTITY > d.CANCELED_QTY""", id));
        m.addAttribute("tab", "points");
        return "store/my_points";
    }

    @GetMapping("/my/withdraw")
    public String withdrawForm(HttpSession s, Model m) {
        m.addAttribute("p", members.profile(Auth.member(s).id()));
        m.addAttribute("couponCount", db.num("SELECT COUNT(*) FROM MEMBER_COUPON WHERE MEMBER_ID = ? AND HOLD_STATUS = '사용가능'", Auth.member(s).id()));
        m.addAttribute("tab", "withdraw");
        return "store/my_withdraw";
    }

    @PostMapping("/my/withdraw")
    public String withdraw(@RequestParam(defaultValue = "") String password, @RequestParam(defaultValue = "") String reason,
                           @RequestParam(defaultValue = "false") boolean confirm, HttpSession s, HttpServletRequest req, RedirectAttributes ra) {
        try {
            if (!confirm) throw new shop.ShopException("안내를 읽고 확인에 체크해 주세요");
            members.withdraw(Auth.member(s).id(), password, reason, req.getRemoteAddr());
        } catch (RuntimeException e) {
            ra.addFlashAttribute("err", Db.friendly(e));
            return "redirect:/my/withdraw";
        }
        req.getSession().invalidate();
        req.getSession(true);
        ra.addFlashAttribute("msg", "탈퇴했어요. 그동안 이용해 주셔서 고마워요");
        return "redirect:/";
    }

    private static String run(RedirectAttributes ra, String back, String ok, Runnable r) {
        try {
            r.run();
            ra.addFlashAttribute("msg", ok);
        } catch (RuntimeException e) {
            ra.addFlashAttribute("err", Db.friendly(e));
        }
        return "redirect:" + back;
    }
}

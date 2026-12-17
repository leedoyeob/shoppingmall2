package shop.web;

import java.io.Serializable;
import java.time.LocalDateTime;
import java.util.Map;

import org.springframework.stereotype.Controller;
import org.springframework.ui.Model;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.servlet.mvc.support.RedirectAttributes;

import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpSession;
import shop.Db;
import shop.ShopException;
import shop.auth.Auth;
import shop.auth.PhoneCode;
import shop.auth.Security;

/**
 * 휴면 해제 (관리자 화면 백엔드 DormantService와 같은 규칙).
 * 아이디·비밀번호(또는 연결된 소셜 계정)가 맞은 휴면 회원만 (세션 표시 10분) → 가입한 휴대폰으로 인증번호 → 맞으면 한 트랜잭션:
 * 본인인증이력(휴면해제·성공) → 회원 정상 + 휴면해제일시 (DB 트리거가 인증이력을 확인하고 회원이력을 남김) → 로그인이력(성공).
 * 번호가 회원 번호와 다르면 실패 이력만 남기고 막음 (비밀번호만 아는 남이 다른 번호로 풀지 못하게). 번호를 바꿨으면 고객센터.
 */
@Controller
public class DormantController {
    static final String KEY = "dormantPending";
    static final int PENDING_MINUTES = 10;
    private final Db db;
    private final Auth auth;
    private final PhoneCode phones;

    public DormantController(Db db, Auth auth, PhoneCode phones) {
        this.db = db;
        this.auth = auth;
        this.phones = phones;
    }

    record Pending(long memberId, String loginId, String next, String method, LocalDateTime at) implements Serializable {}

    static void markPending(HttpSession s, long memberId, String loginId, String next) {
        markPending(s, memberId, loginId, next, "자체로그인");
    }

    static void markPending(HttpSession s, long memberId, String loginId, String next, String method) {
        s.setAttribute(KEY, new Pending(memberId, loginId, next, method, LocalDateTime.now()));
    }

    private static Pending pending(HttpSession s) {
        if (!(s.getAttribute(KEY) instanceof Pending p)) return null;
        if (LocalDateTime.now().isAfter(p.at().plusMinutes(PENDING_MINUTES))) {
            s.removeAttribute(KEY);
            return null;
        }
        return p;
    }

    private static String expired(RedirectAttributes ra) {
        ra.addFlashAttribute("err", "시간이 지났어요. 아이디·비밀번호로 다시 로그인해 주세요");
        return "redirect:/login";
    }

    @GetMapping("/dormant")
    public String page(HttpSession s, Model m, RedirectAttributes ra) {
        Pending p = pending(s);
        if (p == null) return expired(ra);
        m.addAttribute("loginId", p.loginId());
        PhoneCode.Attempt a = phones.pending(s, PhoneCode.DORMANT);
        m.addAttribute("sent", a != null && String.valueOf(p.memberId()).equals(a.ref()) ? a : null);
        return "store/dormant";
    }

    @PostMapping("/dormant/send")
    public String send(@RequestParam(defaultValue = "") String phone, HttpSession s, RedirectAttributes ra) {
        Pending p = pending(s);
        if (p == null) return expired(ra);
        try {
            String code = phones.send(s, PhoneCode.DORMANT, phone, String.valueOf(p.memberId()));
            ra.addFlashAttribute("msg", "인증번호를 보냈어요. 3분 안에 넣어 주세요" + (code != null ? " (데모: 인증번호 " + code + ")" : ""));
        } catch (RuntimeException e) {
            ra.addFlashAttribute("err", Db.friendly(e));
        }
        return "redirect:/dormant";
    }

    @PostMapping("/dormant/restart")
    public String restart(HttpSession s) {
        phones.clear(s, PhoneCode.DORMANT);
        return "redirect:/dormant";
    }

    @PostMapping("/dormant/release")
    public String release(@RequestParam(defaultValue = "") String code, HttpSession s, HttpServletRequest req, RedirectAttributes ra) {
        Pending p = pending(s);
        if (p == null) return expired(ra);
        PhoneCode.Attempt sent = phones.pending(s, PhoneCode.DORMANT);
        String ip = req.getRemoteAddr(), ua = req.getHeader("User-Agent");
        try {
            if (sent == null) throw new ShopException("인증번호를 먼저 받아 주세요");
            PhoneCode.Attempt a = phones.verify(s, PhoneCode.DORMANT, sent.phone(), String.valueOf(p.memberId()), code);
            phones.clear(s, PhoneCode.DORMANT);
            String fail = db.tx(null, ip, () -> {
                Map<String, Object> m = db.one("SELECT MEMBER_PHONE, MEMBER_STATUS FROM MEMBER WHERE MEMBER_ID = ? FOR UPDATE", p.memberId());
                if (m == null || !"휴면".equals(m.get("MEMBER_STATUS"))) return "휴면 계정이 아니에요. 다시 로그인해 주세요";
                if (!a.phone().equals(m.get("MEMBER_PHONE"))) {
                    authHistory(p.memberId(), "N");
                    return "가입할 때 등록한 휴대폰 번호가 아니에요. 번호를 바꾸셨다면 고객센터(1588-0000)로 문의해 주세요";
                }
                authHistory(p.memberId(), "Y");
                if (db.update("""
                        UPDATE MEMBER SET MEMBER_STATUS = '정상', DORMANT_RELEASED_AT = NOW(), DORMANT_NOTICE_AT = NULL, LOGIN_FAIL_COUNT = 0, LOCKED_AT = NULL,
                               UPDATED_BY = 'SELF' WHERE MEMBER_ID = ? AND MEMBER_STATUS = '휴면'""", p.memberId()) != 1)
                    throw new IllegalStateException("휴면 해제 실패: member " + p.memberId());
                auth.loginHistory(p.memberId(), p.method(), null, ip, ua);
                return null;
            });
            if (fail != null) {
                if (fail.startsWith("휴면 계정이 아니에요")) s.removeAttribute(KEY);
                ra.addFlashAttribute("err", fail);
                return fail.startsWith("휴면 계정이 아니에요") ? "redirect:/login" : "redirect:/dormant";
            }
        } catch (RuntimeException e) {
            ra.addFlashAttribute("err", Db.friendly(e));
            return "redirect:/dormant";
        }
        s.removeAttribute(KEY);
        Security.renew(req);
        req.getSession().setAttribute(Auth.MEMBER, auth.member(p.memberId()));
        ra.addFlashAttribute("msg", "휴면을 풀었어요. 다시 오신 걸 환영해요");
        return "redirect:" + Security.safeNext(p.next());
    }

    private void authHistory(long memberId, String ok) {
        db.update("INSERT INTO AUTH_HISTORY (MEMBER_ID, AUTH_METHOD, AUTH_PURPOSE, AUTH_SUCCESS_YN, AUTH_AT) VALUES (?, '휴대폰', '휴면해제', ?, NOW())", memberId, ok);
    }
}

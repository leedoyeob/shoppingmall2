package shop.web;

import org.springframework.stereotype.Controller;
import org.springframework.ui.Model;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.servlet.mvc.support.RedirectAttributes;

import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpSession;
import shop.Db;
import shop.auth.PhoneCode;
import shop.member.AccountService;

/** 아이디 찾기 · 비밀번호 재설정 (/find-account?tab=id|pw). 단계: 정보 넣기 → 인증번호 → 결과 */
@Controller
public class AccountController {
    private final AccountService accounts;
    private final PhoneCode phones;

    public AccountController(AccountService accounts, PhoneCode phones) {
        this.accounts = accounts;
        this.phones = phones;
    }

    @GetMapping("/find-account")
    public String page(@RequestParam(defaultValue = "id") String tab, HttpSession s, Model m) {
        String t = "pw".equals(tab) ? "pw" : "id";
        m.addAttribute("tab", t);
        m.addAttribute("idStep", phones.pending(s, PhoneCode.FIND_ID));
        m.addAttribute("pwStep", phones.pending(s, PhoneCode.RESET_PASSWORD));
        m.addAttribute("resetFor", accounts.resetting(s));
        return "store/find_account";
    }

    private static String back(String tab) {
        return "redirect:/find-account?tab=" + tab;
    }

    private static void sent(RedirectAttributes ra, String code) {
        ra.addFlashAttribute("msg", "인증번호를 보냈어요. 3분 안에 넣어 주세요" + (code != null ? " (데모: 인증번호 " + code + ")" : ""));
    }

    @PostMapping("/find-account/id/send")
    public String sendId(@RequestParam(defaultValue = "") String name, @RequestParam(defaultValue = "") String phone, HttpSession s, RedirectAttributes ra) {
        try {
            sent(ra, accounts.sendFindId(s, name, phone));
        } catch (RuntimeException e) {
            ra.addFlashAttribute("err", Db.friendly(e));
        }
        return back("id");
    }

    @PostMapping("/find-account/id/verify")
    public String verifyId(@RequestParam(defaultValue = "") String code, HttpSession s, RedirectAttributes ra) {
        PhoneCode.Attempt p = phones.pending(s, PhoneCode.FIND_ID);
        try {
            if (p == null) throw new shop.ShopException("인증번호를 먼저 받아 주세요");
            ra.addFlashAttribute("found", accounts.findId(s, p.ref(), p.phone(), code));
            ra.addFlashAttribute("foundName", p.ref());
        } catch (RuntimeException e) {
            ra.addFlashAttribute("err", Db.friendly(e));
        }
        return back("id");
    }

    @PostMapping("/find-account/pw/send")
    public String sendPw(@RequestParam(defaultValue = "") String loginId, @RequestParam(defaultValue = "") String phone, HttpSession s, RedirectAttributes ra) {
        try {
            sent(ra, accounts.sendReset(s, loginId, phone));
        } catch (RuntimeException e) {
            ra.addFlashAttribute("err", Db.friendly(e));
        }
        return back("pw");
    }

    @PostMapping("/find-account/pw/verify")
    public String verifyPw(@RequestParam(defaultValue = "") String code, HttpSession s, HttpServletRequest req, RedirectAttributes ra) {
        PhoneCode.Attempt p = phones.pending(s, PhoneCode.RESET_PASSWORD);
        try {
            if (p == null) throw new shop.ShopException("인증번호를 먼저 받아 주세요");
            accounts.verifyReset(s, p.ref(), p.phone(), code, req.getRemoteAddr());
            ra.addFlashAttribute("msg", "확인됐어요. 새 비밀번호를 정해 주세요 (" + AccountService.RESET_MINUTES + "분 안에)");
        } catch (RuntimeException e) {
            ra.addFlashAttribute("err", Db.friendly(e));
        }
        return back("pw");
    }

    @PostMapping("/find-account/pw/reset")
    public String reset(@RequestParam(defaultValue = "") String password, @RequestParam(defaultValue = "") String password2,
                        HttpSession s, HttpServletRequest req, RedirectAttributes ra) {
        try {
            accounts.resetPassword(s, password, password2, req.getRemoteAddr());
            ra.addFlashAttribute("msg", "비밀번호를 바꿨어요. 새 비밀번호로 로그인해 주세요 (잠긴 계정도 풀렸어요)");
            return "redirect:/login";
        } catch (RuntimeException e) {
            ra.addFlashAttribute("err", Db.friendly(e));
            return back("pw");
        }
    }

    /** 처음부터 다시 */
    @PostMapping("/find-account/restart")
    public String restart(@RequestParam(defaultValue = "id") String tab, HttpSession s) {
        phones.clear(s, "pw".equals(tab) ? PhoneCode.RESET_PASSWORD : PhoneCode.FIND_ID);
        if ("pw".equals(tab)) s.removeAttribute("resetToken");
        return back("pw".equals(tab) ? "pw" : "id");
    }
}

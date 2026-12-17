package shop.web;

import org.springframework.web.bind.annotation.ControllerAdvice;
import org.springframework.web.bind.annotation.ModelAttribute;
import org.springframework.ui.Model;

import jakarta.servlet.http.HttpSession;
import shop.auth.Auth;
import shop.auth.Security;

/** 모든 화면 머리에 쓰는 값: 로그인한 회원·관리자, 장바구니 개수 */
@ControllerAdvice
public class CommonModel {
    @org.springframework.beans.factory.annotation.Value("${shop.demo:false}")
    private boolean demo;
    @org.springframework.beans.factory.annotation.Value("${shop.demo-reset:}")
    private String demoReset;

    @ModelAttribute
    public void common(HttpSession s, Model m) {
        m.addAttribute("demo", demo);
        m.addAttribute("demoReset", demoReset);
        m.addAttribute("me", Auth.member(s));
        m.addAttribute("csrf", Security.token(s));
        m.addAttribute("adm", Auth.admin(s));
        m.addAttribute("cartCount", StoreController.cart(s).stream().mapToInt(l -> l.qty()).sum());
        m.addAttribute("nav", StoreController.MENU.keySet());
    }
}

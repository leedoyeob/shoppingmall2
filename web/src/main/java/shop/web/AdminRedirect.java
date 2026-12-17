package shop.web;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Controller;
import org.springframework.web.bind.annotation.GetMapping;

/** 관리자 화면은 React(frontend /admin + backend)로 옮김 (2026-12-17). 예전 /admin 주소로 오면 그쪽으로 보냄 */
@Controller
public class AdminRedirect {
    private final String adminUrl;

    public AdminRedirect(@Value("${shop.admin-url}") String adminUrl) {
        this.adminUrl = adminUrl;
    }

    @GetMapping({"/admin", "/admin/**"})
    public String go() {
        return "redirect:" + adminUrl;
    }
}

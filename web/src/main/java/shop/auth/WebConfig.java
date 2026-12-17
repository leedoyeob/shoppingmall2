package shop.auth;

import java.net.URLEncoder;
import java.nio.charset.StandardCharsets;

import org.springframework.context.annotation.Configuration;
import org.springframework.web.servlet.HandlerInterceptor;
import org.springframework.web.servlet.config.annotation.InterceptorRegistry;
import org.springframework.web.servlet.config.annotation.WebMvcConfigurer;

import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;

/** 로그인이 필요한 주소: 회원 = 주문·결제·마이페이지, 관리자 = /admin (로그인 화면 빼고) */
@Configuration
public class WebConfig implements WebMvcConfigurer {
    @Override
    public void addInterceptors(InterceptorRegistry r) {
        r.addInterceptor(new HandlerInterceptor() {
            @Override
            public boolean preHandle(HttpServletRequest req, HttpServletResponse res, Object h) throws Exception {
                if (Auth.member(req.getSession()) != null) return true;
                String back = req.getRequestURI() + (req.getQueryString() == null ? "" : "?" + req.getQueryString());
                res.sendRedirect("/login?next=" + URLEncoder.encode("GET".equals(req.getMethod()) ? back : "/cart", StandardCharsets.UTF_8));
                return false;
            }
        }).addPathPatterns("/order/**", "/pay/**", "/my/**");

        r.addInterceptor(new HandlerInterceptor() {
            @Override
            public boolean preHandle(HttpServletRequest req, HttpServletResponse res, Object h) throws Exception {
                if (Auth.admin(req.getSession()) != null) return true;
                res.sendRedirect("/admin/login");
                return false;
            }
        }).addPathPatterns("/admin/**").excludePathPatterns("/admin/login");
    }
}

package shop.web;

import java.nio.file.Path;
import java.time.Duration;
import java.util.List;
import java.util.Map;

import org.springframework.core.io.FileSystemResource;
import org.springframework.http.CacheControl;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.stereotype.Controller;
import org.springframework.ui.Model;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.multipart.MultipartFile;
import org.springframework.web.servlet.mvc.support.RedirectAttributes;

import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpSession;
import shop.Db;
import shop.auth.Auth;
import shop.auth.Security;
import shop.member.CommunityService;
import shop.member.CommunityService.ReviewIn;
import shop.member.ReviewPhotos;

/** 후기·찜·문의 화면 (마이페이지 /my/** 는 WebConfig가 로그인 확인) */
@Controller
public class CommunityController {
    private final CommunityService svc;
    private final ReviewPhotos photos;
    private final StoreController store;

    public CommunityController(CommunityService svc, ReviewPhotos photos, StoreController store) {
        this.svc = svc;
        this.photos = photos;
        this.store = store;
    }

    private static String login(String back) {
        return "redirect:/login?next=" + java.net.URLEncoder.encode(Security.safeNext(back), java.nio.charset.StandardCharsets.UTF_8);
    }

    // ── 찜 ─────────────────────────────────────

    /** 상품 상세·찜 목록의 하트 버튼. back = 돌아갈 화면 */
    @PostMapping("/wish/{productId}")
    public String wish(@PathVariable long productId, @RequestParam(defaultValue = "") String back, HttpSession s, HttpServletRequest req, RedirectAttributes ra) {
        String to = back.isEmpty() ? "/products/" + productId : back;
        Auth.Member me = Auth.member(s);
        if (me == null) return login("/products/" + productId);
        try {
            ra.addFlashAttribute("msg", svc.toggleWish(me.id(), req.getRemoteAddr(), productId) ? "찜했어요. 마이페이지 찜 목록에서 볼 수 있어요" : "찜을 뺐어요");
        } catch (RuntimeException e) {
            ra.addFlashAttribute("err", Db.friendly(e));
        }
        return "redirect:" + Security.safeNext(to);
    }

    @GetMapping("/my/wishes")
    public String wishes(HttpSession s, Model m) {
        m.addAttribute("items", store.wishCards(Auth.member(s).id()));
        m.addAttribute("tab", "wishes");
        return "store/my_wishes";
    }

    // ── 후기 ─────────────────────────────────────

    @GetMapping("/my/reviews")
    public String reviews(HttpSession s, Model m) {
        long id = Auth.member(s).id();
        m.addAttribute("writable", svc.writable(id));
        m.addAttribute("written", svc.myReviews(id));
        m.addAttribute("tab", "reviews");
        return "store/my_reviews";
    }

    @GetMapping("/my/reviews/write")
    public String writeForm(@RequestParam String order, @RequestParam int code, HttpSession s, Model m, RedirectAttributes ra) {
        try {
            m.addAttribute("line", svc.line(Auth.member(s).id(), order, code));
        } catch (RuntimeException e) {
            ra.addFlashAttribute("err", Db.friendly(e));
            return "redirect:/my/reviews";
        }
        Map<String, Object> blank = new java.util.HashMap<>();   // 새 후기: 칸은 있고 값은 비어 있게 (화면이 r.REVIEW_ID 등을 읽음)
        for (String k : List.of("REVIEW_ID", "RATING", "CONTENT", "SIZE_FEEDBACK", "HEIGHT", "WEIGHT", "PHOTOS")) blank.put(k, null);
        m.addAttribute("r", blank);
        m.addAttribute("sizes", CommunityService.SIZES);
        m.addAttribute("tab", "reviews");
        return "store/my_review_form";
    }

    @GetMapping("/my/reviews/{id}/edit")
    public String editForm(@PathVariable long id, HttpSession s, Model m, RedirectAttributes ra) {
        try {
            Map<String, Object> r = svc.myReview(Auth.member(s).id(), id);
            m.addAttribute("r", r);
            m.addAttribute("line", r);
        } catch (RuntimeException e) {
            ra.addFlashAttribute("err", Db.friendly(e));
            return "redirect:/my/reviews";
        }
        m.addAttribute("sizes", CommunityService.SIZES);
        m.addAttribute("tab", "reviews");
        return "store/my_review_form";
    }

    /** 사진이 있는 폼이라 CSRF 토큰은 주소(?_csrf=)로 받음 (Security 필터는 multipart 본문을 못 읽음) */
    @PostMapping("/my/reviews")
    public String write(@RequestParam String order, @RequestParam int code, @RequestParam(defaultValue = "0") int rating,
                        @RequestParam(defaultValue = "") String content, @RequestParam(defaultValue = "") String size,
                        @RequestParam(required = false) Integer height, @RequestParam(required = false) Integer weight,
                        @RequestParam(name = "photo", required = false) List<MultipartFile> files,
                        HttpSession s, HttpServletRequest req, RedirectAttributes ra) {
        try {
            svc.writeReview(Auth.member(s).id(), req.getRemoteAddr(), order, code, new ReviewIn(rating, content, size, height, weight), files);
            ra.addFlashAttribute("msg", "후기를 올렸어요. 고마워요!");
            return "redirect:/my/reviews";
        } catch (RuntimeException e) {
            ra.addFlashAttribute("err", Db.friendly(e));
            ra.addFlashAttribute("form", Map.of("rating", rating, "content", content, "size", size));
            return "redirect:/my/reviews/write?order=" + order + "&code=" + code;
        }
    }

    @PostMapping("/my/reviews/{id}")
    public String update(@PathVariable long id, @RequestParam(defaultValue = "0") int rating, @RequestParam(defaultValue = "") String content,
                         @RequestParam(defaultValue = "") String size, @RequestParam(required = false) Integer height,
                         @RequestParam(required = false) Integer weight, @RequestParam(name = "keep", required = false) List<String> keep,
                         @RequestParam(name = "photo", required = false) List<MultipartFile> files,
                         HttpSession s, HttpServletRequest req, RedirectAttributes ra) {
        try {
            svc.updateReview(Auth.member(s).id(), req.getRemoteAddr(), id, new ReviewIn(rating, content, size, height, weight), keep, files);
            ra.addFlashAttribute("msg", "후기를 고쳤어요");
            return "redirect:/my/reviews";
        } catch (RuntimeException e) {
            ra.addFlashAttribute("err", Db.friendly(e));
            return "redirect:/my/reviews/" + id + "/edit";
        }
    }

    @PostMapping("/my/reviews/{id}/delete")
    public String delete(@PathVariable long id, HttpSession s, HttpServletRequest req, RedirectAttributes ra) {
        try {
            svc.deleteReview(Auth.member(s).id(), req.getRemoteAddr(), id);
            ra.addFlashAttribute("msg", "후기를 지웠어요");
        } catch (RuntimeException e) {
            ra.addFlashAttribute("err", Db.friendly(e));
        }
        return "redirect:/my/reviews";
    }

    /** 후기 사진 (관리자 화면 백엔드와 같은 주소·같은 폴더) */
    @GetMapping("/api/files/reviews/{name}")
    public ResponseEntity<FileSystemResource> photo(@PathVariable String name) {
        Path p = photos.file(name);
        if (p == null) return ResponseEntity.notFound().build();
        MediaType type = name.endsWith(".png") ? MediaType.IMAGE_PNG : name.endsWith(".webp") ? MediaType.parseMediaType("image/webp") : MediaType.IMAGE_JPEG;
        return ResponseEntity.ok().contentType(type).cacheControl(CacheControl.maxAge(Duration.ofDays(30))).body(new FileSystemResource(p));
    }

    // ── 문의 ─────────────────────────────────────

    @GetMapping("/my/inquiries")
    public String inquiries(@RequestParam(defaultValue = "") String order, HttpSession s, Model m) {
        long id = Auth.member(s).id();
        m.addAttribute("list", svc.myInquiries(id));
        m.addAttribute("orders", svc.recentOrders(id));
        m.addAttribute("types", CommunityService.INQ_TYPES.subList(1, CommunityService.INQ_TYPES.size()));
        m.addAttribute("order", order);
        m.addAttribute("tab", "inquiries");
        return "store/my_inquiries";
    }

    @PostMapping("/my/inquiries")
    public String ask(@RequestParam(defaultValue = "") String type, @RequestParam(defaultValue = "") String orderNo,
                      @RequestParam(defaultValue = "") String content, HttpSession s, HttpServletRequest req, RedirectAttributes ra) {
        Auth.Member me = Auth.member(s);
        try {
            svc.writeInquiry(me.id(), me.loginId(), req.getRemoteAddr(), type, orderNo, null, true, content);
            ra.addFlashAttribute("msg", "문의를 남겼어요. 답변이 달리면 여기서 볼 수 있어요");
        } catch (RuntimeException e) {
            ra.addFlashAttribute("err", Db.friendly(e));
            ra.addFlashAttribute("form", Map.of("type", type, "orderNo", orderNo, "content", content));
        }
        return "redirect:/my/inquiries";
    }

    @PostMapping("/my/inquiries/{id}")
    public String editInquiry(@PathVariable long id, @RequestParam(defaultValue = "") String content, @RequestParam(defaultValue = "false") boolean secret,
                              HttpSession s, HttpServletRequest req, RedirectAttributes ra) {
        Auth.Member me = Auth.member(s);
        try {
            svc.updateInquiry(me.id(), me.loginId(), req.getRemoteAddr(), id, secret, content);
            ra.addFlashAttribute("msg", "문의를 고쳤어요");
        } catch (RuntimeException e) {
            ra.addFlashAttribute("err", Db.friendly(e));
        }
        return "redirect:/my/inquiries";
    }

    @PostMapping("/my/inquiries/{id}/delete")
    public String deleteInquiry(@PathVariable long id, HttpSession s, HttpServletRequest req, RedirectAttributes ra) {
        try {
            svc.deleteInquiry(Auth.member(s).id(), req.getRemoteAddr(), id);
            ra.addFlashAttribute("msg", "문의를 지웠어요");
        } catch (RuntimeException e) {
            ra.addFlashAttribute("err", Db.friendly(e));
        }
        return "redirect:/my/inquiries";
    }

    /** 상품 상세의 Q&A 쓰기 */
    @PostMapping("/products/{productId}/qna")
    public String productQna(@PathVariable long productId, @RequestParam(defaultValue = "") String content, @RequestParam(defaultValue = "false") boolean secret,
                             HttpSession s, HttpServletRequest req, RedirectAttributes ra) {
        Auth.Member me = Auth.member(s);
        if (me == null) return login("/products/" + productId + "#qna");
        try {
            svc.writeInquiry(me.id(), me.loginId(), req.getRemoteAddr(), "상품문의", null, productId, secret, content);
            ra.addFlashAttribute("qmsg", "문의를 남겼어요. 답변이 달리면 마이페이지 문의에서도 볼 수 있어요");
        } catch (RuntimeException e) {
            ra.addFlashAttribute("qerr", Db.friendly(e));
            ra.addFlashAttribute("qform", content);
        }
        return "redirect:/products/" + productId + "#qna";
    }
}

package com.shop.admin;

import com.shop.common.AppException;
import com.shop.common.ClientInfo;
import com.shop.common.NotFoundException;
import com.shop.review.ReviewMapper;
import jakarta.servlet.http.HttpServletRequest;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

import java.util.List;

/**
 * 관리자 후기 관리 (메뉴 '상품'): 목록·숨김/보임·답변 달기/고치기/지우기. 고객 글은 고치지 않음.
 * 처리마다 관리자기록(수정, 대상 후기) 1행. 답변관리자는 DB가 재직 중인 사람 관리자만 받음 (-20510).
 */
@RestController
@RequestMapping("/api/admin/reviews")
@RequiredArgsConstructor
public class AdminReviewController {

    private static final int PAGE_SIZE = 20;
    private static final String MENU = "상품";

    private final ReviewMapper reviews;
    private final AdminMapper admins;
    private final AdminActor actor;

    public record Page(List<ReviewMapper.AdminReview> rows, int total, int page, int size) {
    }

    @GetMapping
    public Page list(@AuthenticationPrincipal LoginAdmin a, @RequestParam(defaultValue = "") String status,
                     @RequestParam(defaultValue = "") String reply, @RequestParam(required = false) Integer rating,
                     @RequestParam(defaultValue = "") String q, @RequestParam(defaultValue = "1") int page, HttpServletRequest http) {
        a.requireView(MENU);
        var f = new ReviewMapper.AdminFilter(status.equals("노출") || status.equals("숨김") ? status : null,
                reply.equals("none") || reply.equals("done") ? reply : null,
                rating != null && rating >= 1 && rating <= 5 ? rating : null, q.isBlank() ? null : q.trim());
        int p = Math.max(1, page);
        List<ReviewMapper.AdminReview> rows = reviews.findForAdmin(f, (p - 1) * PAGE_SIZE, PAGE_SIZE);
        admins.insertLog(a.adminId(), "조회", MENU, "후기목록", status.isBlank() ? "전체" : status, rows.size(), ClientInfo.ip(http));
        return new Page(rows, reviews.countForAdmin(f), p, PAGE_SIZE);
    }

    public record StatusBody(String status) {
    }

    @PostMapping("/{id}/status")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void status(@AuthenticationPrincipal LoginAdmin a, @PathVariable long id, @RequestBody StatusBody b, HttpServletRequest http) {
        a.requireDo(MENU);
        if (b == null || !("노출".equals(b.status()) || "숨김".equals(b.status()))) {
            throw new AppException(HttpStatus.BAD_REQUEST, "VALIDATION", "보임상태는 노출·숨김 중 하나입니다.");
        }
        String ip = ClientInfo.ip(http);
        actor.run(a.adminId(), ip, () -> {
            if (reviews.setStatus(id, b.status(), a.adminId()) != 1) throw new NotFoundException("후기를 찾을 수 없습니다.");
            admins.insertLog(a.adminId(), "수정", MENU, "후기", id + ":" + b.status(), 1, ip);
        });
    }

    public record ReplyBody(String reply) {
    }

    /** 답변 달기·고치기. 빈 글이면 답변 지우기 */
    @PutMapping("/{id}/reply")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void reply(@AuthenticationPrincipal LoginAdmin a, @PathVariable long id, @RequestBody ReplyBody b, HttpServletRequest http) {
        a.requireDo(MENU);
        String text = b == null || b.reply() == null || b.reply().isBlank() ? null : b.reply().strip();
        if (text != null && text.length() > 1000) throw new AppException(HttpStatus.BAD_REQUEST, "VALIDATION", "답변은 1,000자까지입니다.");
        String ip = ClientInfo.ip(http);
        actor.run(a.adminId(), ip, () -> {
            if (reviews.setReply(id, text, a.adminId()) != 1) throw new NotFoundException("후기를 찾을 수 없습니다.");
            admins.insertLog(a.adminId(), "수정", MENU, "후기", id + (text == null ? ":답변삭제" : ":답변"), 1, ip);
        });
    }
}

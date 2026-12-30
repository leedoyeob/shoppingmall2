package com.shop.admin;

import com.shop.common.AppException;
import com.shop.common.ClientInfo;
import com.shop.common.NotFoundException;
import com.shop.common.Paging;
import com.shop.inquiry.InquiryMapper;
import jakarta.servlet.http.HttpServletRequest;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

import java.util.ArrayList;
import java.util.List;

/**
 * 관리자 문의 응대. 권한: 상품문의 = 메뉴 '상품', 주문·배송·취소교환반품 = 메뉴 '주문' (볼 수 있는 종류만 목록에 나옴).
 * 담당하기(대기 → 진행중) · 답변 등록(→ 완료, 고치면 완료일시는 처음 그대로). 답변관리자는 DB가 재직 중인 사람만 받음.
 * 처리마다 관리자기록 1행, 목록 조회도 기록.
 */
@RestController
@RequestMapping("/api/admin/inquiries")
@RequiredArgsConstructor
public class AdminInquiryController {

    private static final int PAGE_SIZE = 20;
    static final List<String> ORDER_TYPES = List.of("주문", "배송", "취소교환반품");   // AdminBadgeController도 씀

    private final InquiryMapper inquiries;
    private final AdminMapper admins;
    private final AdminActor actor;

    private static String menuOf(String type) {
        return "상품문의".equals(type) ? "상품" : "주문";
    }

    private static List<String> visibleTypes(LoginAdmin a) {
        List<String> t = new ArrayList<>();
        if (a.canView("주문")) t.addAll(ORDER_TYPES);
        if (a.canView("상품")) t.add("상품문의");
        if (t.isEmpty()) throw new AppException(HttpStatus.FORBIDDEN, "ADMIN_MENU", "'주문'이나 '상품' 메뉴를 볼 권한이 있어야 문의를 볼 수 있습니다.");
        return t;
    }

    public record Page(List<InquiryMapper.AdminRow> rows, int total, int page, int size, InquiryMapper.Counts counts, List<String> types) {
    }

    @GetMapping
    public Page list(@AuthenticationPrincipal LoginAdmin a, @RequestParam(defaultValue = "") String status,
                     @RequestParam(defaultValue = "") String type, @RequestParam(defaultValue = "") String q,
                     @RequestParam(defaultValue = "1") int page, HttpServletRequest http) {
        List<String> types = visibleTypes(a);
        var f = new InquiryMapper.AdminFilter(types, List.of("대기", "진행중", "완료", "답변전").contains(status) ? status : null,
                types.contains(type) ? type : null, q.isBlank() ? null : q.trim());
        int p = Paging.no(page);
        List<InquiryMapper.AdminRow> rows = inquiries.findForAdmin(f, (p - 1) * PAGE_SIZE, PAGE_SIZE);
        admins.insertLog(a.adminId(), "조회", types.contains("주문") ? "주문" : "상품", "문의목록", status.isBlank() ? "전체" : status, rows.size(), ClientInfo.ip(http));
        return new Page(rows, inquiries.countForAdmin(f), p, PAGE_SIZE, inquiries.counts(types), types);
    }

    /** 이 문의를 처리할 권한 확인 + 행 */
    private InquiryMapper.AdminRow load(LoginAdmin a, long id) {
        InquiryMapper.AdminRow r = inquiries.findAdminOne(id);
        if (r == null || !visibleTypes(a).contains(r.consultType())) throw new NotFoundException("문의를 찾을 수 없습니다.");
        a.requireDo(menuOf(r.consultType()));
        return r;
    }

    @PostMapping("/{id}/take")
    public InquiryMapper.AdminRow take(@AuthenticationPrincipal LoginAdmin a, @PathVariable long id, HttpServletRequest http) {
        InquiryMapper.AdminRow r = load(a, id);
        String ip = ClientInfo.ip(http);
        actor.run(a.adminId(), ip, () -> {
            if (inquiries.take(id, a.adminId()) != 1) {
                throw new AppException(HttpStatus.CONFLICT, "INQUIRY_TAKEN", "이미 다른 관리자가 맡았거나 답변한 문의입니다.");
            }
            admins.insertLog(a.adminId(), "수정", menuOf(r.consultType()), "문의", id + ":진행중", 1, ip);
        });
        return inquiries.findAdminOne(id);
    }

    public record AnswerBody(String answer) {
    }

    @PutMapping("/{id}/answer")
    public InquiryMapper.AdminRow answer(@AuthenticationPrincipal LoginAdmin a, @PathVariable long id, @RequestBody AnswerBody b,
                                         HttpServletRequest http) {
        InquiryMapper.AdminRow r = load(a, id);
        String text = b == null || b.answer() == null ? "" : b.answer().strip();
        if (text.length() < 2) throw new AppException(HttpStatus.BAD_REQUEST, "VALIDATION", "답변을 써 주세요.");
        if (text.length() > 2000) throw new AppException(HttpStatus.BAD_REQUEST, "VALIDATION", "답변은 2,000자까지입니다.");
        if ("진행중".equals(r.consultStatus()) && !a.adminId().equals(r.adminId())) {
            throw new AppException(HttpStatus.CONFLICT, "INQUIRY_TAKEN", r.adminName() + " 님이 맡은 문의입니다.");
        }
        String ip = ClientInfo.ip(http);
        actor.run(a.adminId(), ip, () -> {
            inquiries.answer(id, a.adminId(), text);
            admins.insertLog(a.adminId(), "수정", menuOf(r.consultType()), "문의", id + ("완료".equals(r.consultStatus()) ? ":답변수정" : ":답변"), 1, ip);
        });
        return inquiries.findAdminOne(id);
    }
}

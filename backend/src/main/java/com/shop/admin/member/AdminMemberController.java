package com.shop.admin.member;

import com.shop.admin.AdminMapper;
import com.shop.admin.LoginAdmin;
import com.shop.admin.StepUp;
import com.shop.common.ClientInfo;
import com.shop.common.NotFoundException;
import com.shop.common.Page;
import com.shop.common.Paging;
import jakarta.servlet.http.HttpServletRequest;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

import java.time.LocalDate;
import java.util.List;

/**
 * 관리자 회원·쿠폰 (메뉴 '회원'). 목록은 휴대폰·이메일을 가리고, 상세(개인정보 전부)는 볼 때마다 관리자기록(조회, 회원ID)을 남김.
 * 처리: 잠금 풀기 · 정지/해제(이유 필수) · 적립금 지급 · 쿠폰 만들기·발급·발급중지/다시/종료.
 */
@RestController
@RequestMapping("/api/admin")
@RequiredArgsConstructor
public class AdminMemberController {

    private static final String MENU = "회원";
    private static final int PAGE_SIZE = 20;

    private final AdminMemberMapper mapper;
    private final AdminMemberService service;
    private final AdminMapper admins;

    // ── 회원 ──

    @GetMapping("/members")
    public Page<AdminMemberMapper.MemberRow> members(@AuthenticationPrincipal LoginAdmin a, @RequestParam(defaultValue = "") String q,
                                                     @RequestParam(defaultValue = "") String status, @RequestParam(required = false) Long gradeId,
                                                     @RequestParam(defaultValue = "1") int page, HttpServletRequest http) {
        a.requireView(MENU);
        var f = new AdminMemberMapper.Filter(q.isBlank() ? null : q.trim(),
                List.of("정상", "휴면", "정지", "탈퇴", "잠김").contains(status) ? status : null, gradeId);
        int p = Paging.no(page);
        var rows = mapper.findMembers(f, (p - 1) * PAGE_SIZE, PAGE_SIZE);
        admins.insertLog(a.adminId(), "조회", MENU, "회원목록", q.isBlank() ? (status.isBlank() ? "전체" : status) : "찾기", rows.size(), ClientInfo.ip(http));
        return new Page<>(rows, mapper.countMembers(f), p, PAGE_SIZE);
    }

    @GetMapping("/grades")
    public List<AdminMemberMapper.Grade> grades(@AuthenticationPrincipal LoginAdmin a) {
        a.requireView(MENU);
        return mapper.grades();
    }

    public record Detail(AdminMemberMapper.MemberDetail member, List<AdminMemberMapper.OrderLine> orders,
                         List<AdminMemberMapper.CouponLine> coupons, List<AdminMemberMapper.PointLine> points,
                         List<AdminMemberMapper.HistoryLine> history, List<AdminMemberMapper.LoginLine> logins) {
    }

    @GetMapping("/members/{id}")
    public Detail member(@AuthenticationPrincipal LoginAdmin a, @PathVariable long id, HttpServletRequest http) {
        a.requireView(MENU);
        var m = mapper.findMember(id);
        if (m == null) throw new NotFoundException("회원을 찾을 수 없습니다.");
        admins.insertLog(a.adminId(), "조회", MENU, "회원ID", String.valueOf(id), 1, ClientInfo.ip(http));
        return new Detail(m, mapper.recentOrders(id, 10), mapper.memberCoupons(id, 20), mapper.points(id, 20), mapper.history(id, 20),
                mapper.logins(id, 10));
    }

    @PostMapping("/members/{id}/unlock")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void unlock(@AuthenticationPrincipal LoginAdmin a, @PathVariable long id, HttpServletRequest http) {
        a.requireDo(MENU);
        service.unlock(a.adminId(), ClientInfo.ip(http), id);
    }

    public record SuspendBody(String reason, LocalDate until) {
    }

    @StepUp
    @PostMapping("/members/{id}/suspend")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void suspend(@AuthenticationPrincipal LoginAdmin a, @PathVariable long id, @RequestBody SuspendBody b, HttpServletRequest http) {
        a.requireDo(MENU);
        service.suspend(a.adminId(), ClientInfo.ip(http), id, b == null ? null : b.reason(), b == null ? null : b.until());
    }

    @PostMapping("/members/{id}/resume")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void resume(@AuthenticationPrincipal LoginAdmin a, @PathVariable long id, @RequestBody SuspendBody b, HttpServletRequest http) {
        a.requireDo(MENU);
        service.resume(a.adminId(), ClientInfo.ip(http), id, b == null ? null : b.reason());
    }

    public record PointBody(Long amount, String reason) {
    }

    public record PointResult(long balance) {
    }

    @StepUp
    @PostMapping("/members/{id}/points")
    public PointResult grantPoint(@AuthenticationPrincipal LoginAdmin a, @PathVariable long id, @RequestBody PointBody b, HttpServletRequest http) {
        a.requireDo(MENU);
        return new PointResult(service.grantPoint(a.adminId(), ClientInfo.ip(http), id, b == null || b.amount() == null ? 0 : b.amount(),
                b == null ? null : b.reason()));
    }

    // ── 쿠폰 ──

    @GetMapping("/coupons")
    public Page<AdminMemberMapper.CouponRow> coupons(@AuthenticationPrincipal LoginAdmin a, @RequestParam(defaultValue = "") String status,
                                                     @RequestParam(defaultValue = "false") boolean hideOff,
                                                     @RequestParam(defaultValue = "1") int page) {
        a.requireView(MENU);
        String s = List.of("준비중", "발급중", "발급중지", "종료").contains(status) ? status : null;
        int p = Paging.no(page);
        return new Page<>(mapper.findCoupons(s, hideOff, (p - 1) * PAGE_SIZE, PAGE_SIZE), mapper.countCoupons(s, hideOff), p, PAGE_SIZE);
    }

    @PostMapping("/coupons")
    @ResponseStatus(HttpStatus.CREATED)
    public AdminMemberMapper.CouponRow createCoupon(@AuthenticationPrincipal LoginAdmin a, @RequestBody AdminMemberService.CouponForm f,
                                                    HttpServletRequest http) {
        a.requireDo(MENU);
        return service.createCoupon(a.adminId(), ClientInfo.ip(http), f);
    }

    public record StatusBody(String status) {
    }

    @PostMapping("/coupons/{id}/status")
    public AdminMemberMapper.CouponRow couponStatus(@AuthenticationPrincipal LoginAdmin a, @PathVariable long id, @RequestBody StatusBody b,
                                                    HttpServletRequest http) {
        a.requireDo(MENU);
        return service.setCouponStatus(a.adminId(), ClientInfo.ip(http), id, b == null ? null : b.status());
    }

    @PostMapping("/coupons/{id}/issue")
    public AdminMemberService.IssueResult issue(@AuthenticationPrincipal LoginAdmin a, @PathVariable long id,
                                                @RequestBody AdminMemberService.IssueBody b, HttpServletRequest http) {
        a.requireDo(MENU);
        return service.issue(a.adminId(), ClientInfo.ip(http), id, b);
    }
}

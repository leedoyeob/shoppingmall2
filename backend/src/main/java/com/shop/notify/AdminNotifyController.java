package com.shop.notify;

import com.shop.admin.AdminMapper;
import com.shop.admin.LoginAdmin;
import com.shop.common.AppException;
import com.shop.common.ClientInfo;
import com.shop.common.NotFoundException;
import jakarta.servlet.http.HttpServletRequest;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.*;

import java.util.List;

/** 관리자 알림 (메뉴 '알림'): 발송 내역·상태별 숫자·재입고 대기·틀 목록, 실패 알림 다시 보내기 */
@RestController
@RequestMapping("/api/admin/notifications")
@RequiredArgsConstructor
public class AdminNotifyController {

    private static final String MENU = "알림";
    private static final int PAGE_SIZE = 30;
    private static final List<String> STATUSES = List.of("요청", "확인필요", "접수", "성공", "실패");

    private final NotifyMapper mapper;
    private final NotifyService service;
    private final AdminMapper admins;

    public record Page(List<NotifyMapper.AdminRow> rows, int total, int page, int size) {
    }

    @GetMapping
    public Page list(@AuthenticationPrincipal LoginAdmin a, @RequestParam(defaultValue = "") String status,
                     @RequestParam(defaultValue = "") String event, @RequestParam(defaultValue = "") String q,
                     @RequestParam(defaultValue = "1") int page) {
        a.requireView(MENU);
        var f = new NotifyMapper.Filter(STATUSES.contains(status) ? status : null, event.isBlank() ? null : event, q.isBlank() ? null : q.trim());
        int p = Math.max(1, page);
        return new Page(mapper.findForAdmin(f, (p - 1) * PAGE_SIZE, PAGE_SIZE), mapper.countForAdmin(f), p, PAGE_SIZE);
    }

    public record Summary(List<NotifyMapper.StatusCount> counts, List<NotifyMapper.RestockWaiting> restock) {
    }

    @GetMapping("/summary")
    public Summary summary(@AuthenticationPrincipal LoginAdmin a) {
        a.requireView(MENU);
        return new Summary(mapper.statusCounts(), mapper.restockWaiting(30));
    }

    @GetMapping("/templates")
    public List<NotifyMapper.TemplateRow> templates(@AuthenticationPrincipal LoginAdmin a) {
        a.requireView(MENU);
        return mapper.templates();
    }

    public record Resent(String requestKey) {
    }

    /** 실패한 알림을 지금 번호로 다시 보냄 (영구 실패도 관리자는 됨, 재시도 3번까지). 실제 발송은 다음 알림 차례(10초 안) */
    @PostMapping("/{id}/resend")
    @Transactional
    public Resent resend(@AuthenticationPrincipal LoginAdmin a, @PathVariable long id, HttpServletRequest http) {
        a.requireDo(MENU);
        NotifyMapper.Failed f = mapper.findFailed(id);
        if (f == null) throw new NotFoundException("알림을 찾을 수 없습니다.");
        if (f.failKind() == null) throw conflict("NOTI_NOT_FAILED", "실패한 알림만 다시 보낼 수 있습니다.");
        if (f.retried()) throw conflict("NOTI_RETRIED", "이미 다시 보낸 알림입니다. 가장 최근 것을 보세요.");
        if (f.retryNo() >= NotifyService.MAX_RETRY) throw conflict("NOTI_RETRY_MAX", "다시 보내기는 " + NotifyService.MAX_RETRY + "번까지입니다.");
        String phone = service.currentPhone(f);
        if (phone == null || "(파기)".equals(phone)) throw conflict("NOTI_NO_PHONE", "보낼 번호가 없습니다.");
        String key = service.retry(f, a.adminId(), phone);
        if (key == null) throw conflict("NOTI_RETRIED", "이미 다시 보낸 알림입니다.");
        admins.insertLog(a.adminId(), "등록", MENU, "알림발송ID", String.valueOf(id), 1, ClientInfo.ip(http));
        return new Resent(key);
    }

    private static AppException conflict(String code, String msg) {
        return new AppException(HttpStatus.CONFLICT, code, msg);
    }
}

package com.shop.order;

import lombok.RequiredArgsConstructor;
import org.springframework.context.annotation.Profile;
import org.springframework.web.bind.annotation.*;

import java.util.Map;

/** 개발(local)에서만: 10분마다 도는 자동 처리를 바로 한 번 돌림 (시험용) */
@RestController
@Profile("local")
@RequestMapping("/api/dev/jobs")
@RequiredArgsConstructor
public class DevJobController {

    private final ConfirmService confirms;
    private final com.shop.notify.NotifyService notify;
    private final com.shop.member.MemberJobs memberJobs;
    private final com.shop.member.ExpiryJobs expiryJobs;
    private final com.shop.admin.setting.SettingJobs settingJobs;
    private final com.shop.admin.setting.TermsService terms;
    private final com.shop.admin.audit.AuditSealer sealer;

    /** 관리자기록 봉인 + 처음부터 끝까지 확인을 바로 한 번 */
    @PostMapping("/audit")
    public com.shop.admin.audit.AuditSealer.Report auditNow() {
        sealer.sealNew();
        return sealer.verify();
    }

    /** 매일 밤 회원 작업(휴면 전환·개인정보 파기) 바로 한 번 */
    @PostMapping("/member")
    public com.shop.member.MemberJobs.Run memberNow() {
        return memberJobs.runOnce();
    }

    /** 기한 정리(쿠폰 만료·쿠폰 발급 종료·정지 해제) 바로 한 번 */
    @PostMapping("/expiry")
    public com.shop.member.ExpiryJobs.Run expiryNow() {
        return expiryJobs.runOnce();
    }

    /** 알림 한 차례 바로 (재시도 기다림 없이) */
    @PostMapping("/notify")
    public com.shop.notify.NotifyService.Run notifyNow() {
        return notify.runOnce(true);
    }

    /** days를 주면 받은 날부터 그 일수로 (기본: 설정의 반품 기간) */
    @PostMapping("/auto-confirm")
    public Map<String, Integer> autoConfirm(@RequestParam(required = false) Integer days) {
        return Map.of("confirmed", days == null ? confirms.autoConfirm() : confirms.autoConfirm(days));
    }

    /** 시행일이 된 약관 시행 + 지난 계좌 인증 만료 (1분·10분마다 하는 것을 바로) */
    @PostMapping("/settings")
    public Map<String, Integer> settingsNow() {
        return Map.of("terms", terms.activateDue(), "verifies", settingJobs.expireVerifiesNow());
    }
}

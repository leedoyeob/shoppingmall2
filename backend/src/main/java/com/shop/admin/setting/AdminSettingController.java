package com.shop.admin.setting;

import com.shop.admin.LoginAdmin;
import com.shop.common.ClientInfo;
import jakarta.servlet.http.HttpServletRequest;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

import java.time.LocalDate;
import java.util.Map;

/** 운영 설정: 회원 등급(메뉴 회원) · 약관(메뉴 회원) · 배송비 정책(메뉴 배송) */
@RestController
@RequestMapping("/api/admin/settings")
@RequiredArgsConstructor
public class AdminSettingController {

    private final GradeService grades;
    private final TermsService terms;
    private final ShippingPolicyService shipping;

    // ── 회원 등급

    @GetMapping("/grades")
    public GradeService.View grades(@AuthenticationPrincipal LoginAdmin a) {
        return grades.list(a);
    }

    @PostMapping("/grades")
    @ResponseStatus(HttpStatus.CREATED)
    public Map<String, Long> addGrade(@AuthenticationPrincipal LoginAdmin a, @RequestBody SettingMapper.GradeForm f, HttpServletRequest http) {
        f.setGradeId(null);
        return Map.of("gradeId", grades.save(a, f, ClientInfo.ip(http)));
    }

    @PutMapping("/grades/{id}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void saveGrade(@AuthenticationPrincipal LoginAdmin a, @PathVariable long id, @RequestBody SettingMapper.GradeForm f, HttpServletRequest http) {
        f.setGradeId(id);
        grades.save(a, f, ClientInfo.ip(http));
    }

    @PostMapping("/grades/apply")
    public Map<String, Integer> applyGrades(@AuthenticationPrincipal LoginAdmin a, HttpServletRequest http) {
        return Map.of("changed", grades.applyNow(a, ClientInfo.ip(http)));
    }

    // ── 약관

    @GetMapping("/terms")
    public TermsService.View terms(@AuthenticationPrincipal LoginAdmin a) {
        return terms.list(a);
    }

    @GetMapping("/terms/{id}")
    public SettingMapper.TermsFull termsDetail(@AuthenticationPrincipal LoginAdmin a, @PathVariable long id) {
        return terms.detail(a, id);
    }

    public record TermsBody(String termsType, String content, LocalDate effectiveDate) {
    }

    @PostMapping("/terms")
    @ResponseStatus(HttpStatus.CREATED)
    public Map<String, Long> addTerms(@AuthenticationPrincipal LoginAdmin a, @RequestBody TermsBody b, HttpServletRequest http) {
        return Map.of("termsId", terms.create(a, b.termsType(), b.content(), b.effectiveDate(), ClientInfo.ip(http)));
    }

    @PutMapping("/terms/{id}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void saveTerms(@AuthenticationPrincipal LoginAdmin a, @PathVariable long id, @RequestBody TermsBody b, HttpServletRequest http) {
        terms.update(a, id, b.content(), b.effectiveDate(), ClientInfo.ip(http));
    }

    public record PublishBody(LocalDate effectiveDate) {
    }

    @PostMapping("/terms/{id}/publish")
    public Map<String, String> publish(@AuthenticationPrincipal LoginAdmin a, @PathVariable long id, @RequestBody(required = false) PublishBody b, HttpServletRequest http) {
        return Map.of("status", terms.publish(a, id, b == null ? null : b.effectiveDate(), ClientInfo.ip(http)));
    }

    @PostMapping("/terms/{id}/unpublish")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void unpublish(@AuthenticationPrincipal LoginAdmin a, @PathVariable long id, HttpServletRequest http) {
        terms.unpublish(a, id, ClientInfo.ip(http));
    }

    @DeleteMapping("/terms/{id}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void deleteTerms(@AuthenticationPrincipal LoginAdmin a, @PathVariable long id, HttpServletRequest http) {
        terms.delete(a, id, ClientInfo.ip(http));
    }

    // ── 배송비 정책

    @GetMapping("/shipping")
    public ShippingPolicyService.View shipping(@AuthenticationPrincipal LoginAdmin a) {
        return shipping.view(a);
    }

    @PostMapping("/shipping/base")
    @ResponseStatus(HttpStatus.CREATED)
    public Map<String, Long> base(@AuthenticationPrincipal LoginAdmin a, @RequestBody SettingMapper.PolicyForm f, HttpServletRequest http) {
        return Map.of("shippingPolicyId", shipping.saveBase(a, f, ClientInfo.ip(http)));
    }

    @PostMapping("/shipping/areas")
    @ResponseStatus(HttpStatus.CREATED)
    public Map<String, Long> area(@AuthenticationPrincipal LoginAdmin a, @RequestBody SettingMapper.PolicyForm f, HttpServletRequest http) {
        return Map.of("shippingPolicyId", shipping.saveArea(a, f, ClientInfo.ip(http)));
    }

    @DeleteMapping("/shipping/{id}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void deleteScheduled(@AuthenticationPrincipal LoginAdmin a, @PathVariable long id, HttpServletRequest http) {
        shipping.deleteScheduled(a, id, ClientInfo.ip(http));
    }
}

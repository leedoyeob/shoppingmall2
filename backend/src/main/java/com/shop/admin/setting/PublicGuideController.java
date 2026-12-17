package com.shop.admin.setting;

import lombok.RequiredArgsConstructor;
import org.springframework.web.bind.annotation.*;

import java.math.BigDecimal;
import java.util.List;

/** 고객 안내 (로그인 없이): 약관 전문·버전 · 회원 등급 혜택 · 제주·도서산간 추가 배송비 (2026-12-17) */
@RestController
@RequestMapping("/api")
@RequiredArgsConstructor
public class PublicGuideController {

    private final TermsService terms;
    private final ShippingPolicyService shipping;
    private final SettingMapper mapper;

    /** 이용약관·개인정보·쇼핑정보 수신·주문고지. version을 주면 그 버전 (지난 버전 보기), 시행 예정 버전이 있으면 같이 */
    @GetMapping("/terms/{type}")
    public TermsService.Public terms(@PathVariable String type, @RequestParam(required = false) Integer version) {
        return terms.publicView(type, version);
    }

    public record GradeInfo(String gradeName, int gradeLevel, int evalMonths, long upgradeAmount, BigDecimal pointRate,
                            BigDecimal discountRate, boolean freeShipping) {
    }

    @GetMapping("/grades")
    public List<GradeInfo> grades() {
        return mapper.grades(true).stream()
                .map(g -> new GradeInfo(g.gradeName(), g.gradeLevel(), g.evalMonths(), g.upgradeAmount(), g.pointRate(), g.discountRate(), "Y".equals(g.freeShippingYn())))
                .toList();
    }

    public record Area(String policyType, String areaName, String zipcodeFrom, String zipcodeTo, long extraFee, long extraReturnFee) {
    }

    @GetMapping("/shipping-policy/areas")
    public List<Area> areas() {
        return shipping.publicAreas().stream()
                .map(p -> new Area(p.policyType(), p.areaName(), p.zipcodeFrom(), p.zipcodeTo(), p.extraFee(), p.extraReturnFee())).toList();
    }

    @GetMapping("/shipping-policy/fee")
    public SettingMapper.RemoteFee fee(@RequestParam String zipcode) {
        return shipping.fee(zipcode);
    }
}

package com.shop.inquiry;

import com.shop.auth.LoginMember;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

import java.util.List;

/**
 * 문의. 쓰기·고치기·지우기·내 목록은 회원만 (/api/inquiries, /api/mypage/inquiries),
 * 상품 Q&A 목록은 누구나 (GET /api/products/** 공개) — 로그인한 회원이면 자기 비밀글은 보임.
 */
@RestController
@RequestMapping("/api")
@RequiredArgsConstructor
public class InquiryController {

    private final InquiryService service;

    @GetMapping("/mypage/inquiries")
    public List<InquiryMapper.Mine> mine(@AuthenticationPrincipal LoginMember m) {
        return service.mine(m.memberId());
    }

    @PostMapping("/inquiries")
    @ResponseStatus(HttpStatus.CREATED)
    public InquiryMapper.Mine write(@AuthenticationPrincipal LoginMember m, @RequestBody InquiryService.Input in) {
        return service.write(m.memberId(), m.by(), in);
    }

    @PutMapping("/inquiries/{id}")
    public InquiryMapper.Mine update(@AuthenticationPrincipal LoginMember m, @PathVariable long id, @RequestBody InquiryService.Input in) {
        return service.update(m.memberId(), m.by(), id, in);
    }

    @DeleteMapping("/inquiries/{id}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void delete(@AuthenticationPrincipal LoginMember m, @PathVariable long id) {
        service.delete(m.memberId(), id);
    }

    /** 관리자 세션이면 m = null (다른 종류의 로그인) → 비밀글은 가림 */
    @GetMapping("/products/{productId}/qna")
    public InquiryService.ProductQna qna(@AuthenticationPrincipal LoginMember m, @PathVariable long productId,
                                         @RequestParam(defaultValue = "0") int page) {
        return service.forProduct(productId, m == null ? null : m.memberId(), page);
    }
}

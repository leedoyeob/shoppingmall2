package com.shop.inquiry;

import com.shop.order.GuestAccess;
import jakarta.servlet.http.HttpServletRequest;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.*;

import java.util.List;

/**
 * 비회원 1:1 문의 (2026-12-12). 주문번호 + 휴대폰으로 주문 조회 인증한 세션만, 그 주문에 대해서만.
 * 답변은 같은 화면(비회원 주문 조회)에서 봄. 관리자 쪽은 회원 문의와 같은 목록 (작성자 '비회원').
 */
@RestController
@RequestMapping("/api/guest/orders/{orderNo}/inquiries")
@RequiredArgsConstructor
public class GuestInquiryController {

    private final InquiryService service;
    private final GuestAccess access;

    private long guest(HttpServletRequest req, String orderNo) {
        return access.require(req.getSession(), orderNo).guestId();
    }

    @GetMapping
    public List<InquiryMapper.Mine> list(@PathVariable String orderNo, HttpServletRequest req) {
        return service.guestList(guest(req, orderNo), orderNo);
    }

    @PostMapping
    @ResponseStatus(HttpStatus.CREATED)
    public InquiryMapper.Mine write(@PathVariable String orderNo, @RequestBody InquiryService.Input in, HttpServletRequest req) {
        return service.guestWrite(guest(req, orderNo), orderNo, in);
    }

    @DeleteMapping("/{id}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void delete(@PathVariable String orderNo, @PathVariable long id, HttpServletRequest req) {
        service.guestDelete(guest(req, orderNo), orderNo, id);
    }
}

package com.shop.mypage;

import com.shop.auth.LoginMember;
import lombok.RequiredArgsConstructor;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

import java.util.List;

/** 마이페이지 (회원만) */
@RestController
@RequestMapping("/api/mypage")
@RequiredArgsConstructor
public class MypageController {

    private final MypageService service;

    @GetMapping("/addresses")
    public List<MypageMapper.Address> addresses(@AuthenticationPrincipal LoginMember m) {
        return service.addresses(m.memberId());
    }

    @PostMapping("/addresses")
    public List<MypageMapper.Address> add(@AuthenticationPrincipal LoginMember m, @RequestBody MypageService.AddressInput in) {
        return service.addAddress(m.memberId(), in);
    }

    @PutMapping("/addresses/{addressId}")
    public List<MypageMapper.Address> update(@AuthenticationPrincipal LoginMember m, @PathVariable long addressId,
                                             @RequestBody MypageService.AddressInput in) {
        return service.updateAddress(m.memberId(), addressId, in);
    }

    @DeleteMapping("/addresses/{addressId}")
    public List<MypageMapper.Address> delete(@AuthenticationPrincipal LoginMember m, @PathVariable long addressId) {
        return service.deleteAddress(m.memberId(), addressId);
    }

    @PostMapping("/addresses/{addressId}/default")
    public List<MypageMapper.Address> setDefault(@AuthenticationPrincipal LoginMember m, @PathVariable long addressId) {
        return service.setDefault(m.memberId(), addressId);
    }

    @GetMapping("/points")
    public MypageService.Points points(@AuthenticationPrincipal LoginMember m) {
        return service.points(m.memberId());
    }
}

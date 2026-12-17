package com.shop.product;

import com.shop.auth.LoginMember;
import com.shop.common.AppException;
import lombok.RequiredArgsConstructor;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

import java.util.List;

/** 찜 (회원만). 상품 상세의 찜 버튼과 마이페이지 찜 목록 */
@RestController
@RequestMapping("/api/wishes")
@RequiredArgsConstructor
public class WishController {

    /** 회원 한 명이 찜할 수 있는 상품 수 */
    static final int MAX_WISHES = 200;

    private final ProductMapper products;

    @GetMapping
    public List<ProductSummary> list(@AuthenticationPrincipal LoginMember m) {
        return products.findWishes(m.memberId());
    }

    @GetMapping("/ids")
    public List<Long> ids(@AuthenticationPrincipal LoginMember m) {
        return products.findWishIds(m.memberId());
    }

    public record WishState(long productId, boolean wished) {
    }

    @PutMapping("/{productId}")
    public WishState add(@AuthenticationPrincipal LoginMember m, @PathVariable long productId) {
        if (products.findWishIds(m.memberId()).contains(productId)) return new WishState(productId, true);
        if (products.countWishes(m.memberId()) >= MAX_WISHES) {
            throw new AppException(HttpStatus.CONFLICT, "WISH_FULL", "찜은 " + MAX_WISHES + "개까지입니다. 안 쓰는 찜을 지워 주세요.");
        }
        try {
            if (products.insertWish(m.memberId(), productId, "member:" + m.memberId()) == 0) {
                throw new AppException(HttpStatus.NOT_FOUND, "PRODUCT_NOT_FOUND", "판매하지 않는 상품입니다.");
            }
        } catch (DuplicateKeyException e) {
            // 두 번 눌러 동시에 들어옴: 이미 찜한 상태
        }
        return new WishState(productId, true);
    }

    @DeleteMapping("/{productId}")
    public WishState remove(@AuthenticationPrincipal LoginMember m, @PathVariable long productId) {
        products.deleteWish(m.memberId(), productId);
        return new WishState(productId, false);
    }
}

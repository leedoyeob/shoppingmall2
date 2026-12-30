package com.shop.cart;

import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import jakarta.validation.Valid;
import jakarta.validation.constraints.NotEmpty;
import jakarta.validation.constraints.NotNull;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.*;

import java.util.List;
import java.util.Map;

/** 장바구니 API (회원·비회원 모두). 비회원은 쿠키 GUEST_CART로 구분 */
@RestController
@RequestMapping("/api/cart")
@RequiredArgsConstructor
public class CartController {

    private final CartService service;
    private final CartOwnerResolver owners;

    public record AddRequest(@NotEmpty(message = "담을 상품을 골라 주세요.") List<CartService.@NotNull(message = "빈 항목이 있습니다.") @Valid AddLine> items) {
    }

    public record ChangeRequest(Integer quantity, Boolean selected) {
    }

    public record SelectAllRequest(@NotNull Boolean selected) {
    }

    @GetMapping
    public CartService.View view(HttpServletRequest req, HttpServletResponse res) {
        return service.view(owners.resolve(req, res, false));
    }

    @GetMapping("/count")
    public Map<String, Integer> count(HttpServletRequest req, HttpServletResponse res) {
        return Map.of("count", service.count(owners.resolve(req, res, false)));
    }

    @PostMapping("/items")
    @ResponseStatus(HttpStatus.CREATED)
    public CartService.View add(@Valid @RequestBody AddRequest body, HttpServletRequest req, HttpServletResponse res) {
        CartOwner owner = owners.resolve(req, res, true);
        service.add(owner, body.items(), channel(req));
        return service.view(owner);
    }

    @PatchMapping("/items/{cartId}")
    public CartService.View change(@PathVariable long cartId, @RequestBody ChangeRequest body,
                                   HttpServletRequest req, HttpServletResponse res) {
        CartOwner owner = owners.resolve(req, res, false);
        if (owner != null) {
            if (body.quantity() != null) service.changeQuantity(owner, cartId, body.quantity());
            if (body.selected() != null) service.select(owner, cartId, body.selected());
        }
        return service.view(owner);
    }

    @PutMapping("/selection")
    public CartService.View selectAll(@Valid @RequestBody SelectAllRequest body, HttpServletRequest req, HttpServletResponse res) {
        CartOwner owner = owners.resolve(req, res, false);
        if (owner != null) service.select(owner, null, body.selected());
        return service.view(owner);
    }

    /** DELETE /api/cart/items?ids=1,2,3 */
    @DeleteMapping("/items")
    public CartService.View remove(@RequestParam List<Long> ids, HttpServletRequest req, HttpServletResponse res) {
        CartOwner owner = owners.resolve(req, res, false);
        if (owner != null) service.remove(owner, ids);
        return service.view(owner);
    }

    /** 담은 채널 (CART_ADD_HISTORY.ADD_CHANNEL: PC웹 / 모바일웹 / 앱) */
    private static String channel(HttpServletRequest req) {
        String ua = req.getHeader("User-Agent");
        return ua != null && ua.contains("Mobi") ? "모바일웹" : "PC웹";
    }
}

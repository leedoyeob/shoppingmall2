package com.shop.cart;

/** 장바구니 주인: 회원ID 또는 비회원 브라우저 값 (둘 중 하나만, DB CK_CARTADD_WHO와 같은 규칙) */
public record CartOwner(Long memberId, String guestKey) {
    public static CartOwner member(long memberId) {
        return new CartOwner(memberId, null);
    }

    public static CartOwner guest(String guestKey) {
        return new CartOwner(null, guestKey);
    }

    public boolean isMember() {
        return memberId != null;
    }
}

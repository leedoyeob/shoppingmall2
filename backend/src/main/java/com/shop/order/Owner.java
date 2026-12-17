package com.shop.order;

/**
 * 주문 주인: 회원 또는 비회원 (주문마다 새 비회원ID). DB CK_ORDERS_OWNER와 같은 규칙 — 둘 중 하나만.
 * 회원은 로그인 세션, 비회원은 주문 조회 휴대폰 인증 뒤 세션에 남긴 비회원ID (GuestAccess).
 */
public record Owner(Long memberId, Long guestId) {

    public static Owner member(long memberId) {
        return new Owner(memberId, null);
    }

    public static Owner guest(long guestId) {
        return new Owner(null, guestId);
    }

    public boolean isGuest() {
        return guestId != null;
    }

    /** 이 주문(회원ID, 비회원ID)의 주인인지 */
    public boolean owns(Long orderMemberId, Long orderGuestId) {
        return memberId != null ? memberId.equals(orderMemberId) && orderGuestId == null
                : guestId != null && guestId.equals(orderGuestId) && orderMemberId == null;
    }

    /** 행의 만든사람·고친사람 값 (회원은 member:번호, 비회원은 GUEST — 설계의 시스템 컬럼 값) */
    public String by() {
        return memberId != null ? "member:" + memberId : "GUEST";
    }
}

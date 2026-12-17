package com.shop.member;

/** 로그인한 회원 정보 (화면 위쪽·내 정보) */
public record MemberProfile(Long memberId, String loginId, String memberName, String memberPhone, String memberEmail,
                            String phoneVerifiedYn, String gradeName, Long totalPoint) {
}

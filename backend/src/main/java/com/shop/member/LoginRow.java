package com.shop.member;

import java.time.LocalDateTime;

/** 로그인 판단에 필요한 회원 칸 */
public record LoginRow(Long memberId, String memberName, String passwordHash, String memberStatus,
                       Integer loginFailCount, LocalDateTime lockedAt, LocalDateTime now, String loginId,
                       LocalDateTime passwordChangedAt) {
}

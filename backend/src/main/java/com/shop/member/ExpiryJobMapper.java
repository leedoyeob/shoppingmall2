package com.shop.member;

import org.apache.ibatis.annotations.Mapper;

/** 기한이 지난 것 정리 (ExpiryJobs). 이력은 DB 트리거가 남김 */
@Mapper
public interface ExpiryJobMapper {

    /** 사용가능인데 만료일시가 지난 회원 쿠폰 → 만료 (쿠폰이력 '만료'는 TRG_MCOUPON_STATUS_AU) */
    int expireMemberCoupons();

    /** 발급중인데 발급끝일시가 지난 쿠폰 → 종료 (이미 받은 쿠폰은 각자 만료일까지 그대로 씀) */
    int endCouponIssue();

    /** 정지 끝일시가 지난 회원 → 정상 (회원기록 '상태변경' 정지→정상, 이유 '정지 기간 끝'은 TRG_MEMBER_STATUS_A) */
    int releaseSuspensions();
}

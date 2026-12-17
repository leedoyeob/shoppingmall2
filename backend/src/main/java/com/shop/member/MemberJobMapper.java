package com.shop.member;

import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Param;

import java.util.List;

/** 매일 밤 회원 작업: 휴면 전환 · 개인정보 파기 (MemberJobs) */
@Mapper
public interface MemberJobMapper {

    /** 휴면으로 바뀔 회원 수 (정상 + 마지막 로그인(없으면 가입)에서 6개월) */
    int countDormantTargets();

    /** PR_MEMBER_DORMANT(NOW()): 한 문장으로 바꾸고 회원이력은 트리거가 남김 */
    void callDormant();

    /** 파기예정일이 지났는데 아직 안 지운 탈퇴 회원 */
    List<Long> memberPurgeTargets(@Param("limit") int limit);

    int purgeMember(@Param("memberId") long memberId);

    void insertPurgeHistory(@Param("memberId") long memberId);

    int purgeGuests();

    /** 끝난 주문(구매확정·주문취소) 중 끝난 날부터 years년 지난 것 */
    List<String> orderPurgeTargets(@Param("years") int years, @Param("limit") int limit);

    int purgeOrder(@Param("orderNo") String orderNo);

    int purgeOrderNotifications(@Param("orderNo") String orderNo);

    void purgeCourier(@Param("days") int days);

    void purgeNotifications(@Param("months") int months);

    // ── 적립금 소멸 (만료일이 지난 적립·복원 건의 남은 금액)

    List<Long> expiredPointMembers(@Param("limit") int limit);

    long lockTotalPoint(@Param("memberId") long memberId);

    record PointSource(long pointHistoryId, long remain) {
    }

    List<PointSource> expiredSources(@Param("memberId") long memberId);

    @lombok.Data
    class ExpireRow {
        private Long pointHistoryId;
        private long memberId;
        private long amount;
        private long balanceAfter;
    }

    void insertPointExpire(ExpireRow row);

    void insertPointUseDetail(@Param("useId") long useId, @Param("sourceId") long sourceId, @Param("amount") long amount);
}

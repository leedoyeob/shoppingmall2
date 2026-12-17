package com.shop.auth.social;

import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Param;

import java.time.LocalDateTime;
import java.util.List;

/** 소셜계정 (SOCIAL_ACCOUNT). 해제한 행은 되살리지 않음 (DB -20320) → 다시 연결하면 새 행 */
@Mapper
public interface SocialMapper {

    record Linked(long socialAccountId, long memberId, String memberStatus, String memberName, String loginId, LocalDateTime passwordChangedAt) {
    }

    Linked findLinked(@Param("provider") String provider, @Param("providerUserId") String providerUserId);

    record Link(String provider, String socialEmail, String socialNickname, LocalDateTime linkedAt, LocalDateTime lastSocialLoginAt) {
    }

    List<Link> findLinks(@Param("memberId") long memberId);

    boolean hasPassword(@Param("memberId") long memberId);

    int insert(@Param("memberId") long memberId, @Param("provider") String provider, @Param("u") SocialUser u, @Param("by") String by);

    int touchLogin(@Param("id") long socialAccountId);

    /** 연결중인 그 업체 연결을 해제 (회원당 업체 하나) */
    int unlink(@Param("memberId") long memberId, @Param("provider") String provider, @Param("by") String by);

    int unlinkAll(@Param("memberId") long memberId);

    int insertLoginHistory(@Param("memberId") long memberId, @Param("method") String method, @Param("success") String success,
                           @Param("failReason") String failReason, @Param("ip") String ip, @Param("userAgent") String userAgent);

    /** 회원 행 잠금 (연결·해제를 한 회원 안에서 줄 세움) */
    Long lockMember(@Param("memberId") long memberId);
}

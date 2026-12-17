package com.shop.mypage;

import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Param;

import java.time.LocalDateTime;
import java.util.List;

/** 쇼핑정보(광고) 수신 동의 — 채널(SMS·이메일)마다 약관동의이력에 새 행 (고치지 않음, 철회도 새 행) */
@Mapper
public interface ConsentMapper {

    /** 지금 시행 중인 쇼핑정보 수신 약관 (없으면 null) */
    Long currentTermsId();

    record ChannelState(String channel, String agreeStatus, LocalDateTime at) {
    }

    /** 채널마다 가장 최근 기록 (기록이 없는 채널은 빠짐) */
    List<ChannelState> latest(@Param("memberId") long memberId);

    void insert(@Param("memberId") long memberId, @Param("termsId") long termsId, @Param("channel") String channel,
                @Param("status") String status, @Param("ip") String ip);
}

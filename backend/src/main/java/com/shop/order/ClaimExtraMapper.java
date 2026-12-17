package com.shop.order;

import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Param;

/** 반품·교환 신청의 사진(신청.첨부사진1~3)과 회수지(회수 상자.회수지*) */
@Mapper
public interface ClaimExtraMapper {

    int setPhotos(@Param("claimId") long claimId, @Param("p1") String p1, @Param("p2") String p2, @Param("p3") String p3);

    /** 사진 주소로 그 신청의 주문 주인 (사진 보여 주기 권한) */
    record PhotoOwner(String orderNo, Long memberId, Long guestId) {
    }

    PhotoOwner findPhotoOwner(@Param("url") String url);

    /** 이 신청의 마지막 회수 상자 (잠금) */
    record PickupBox(long dispatchId, String shipmentStatus, String pickupName) {
    }

    PickupBox lockLastPickupBox(@Param("claimId") long claimId);

    int setPickup(@Param("dispatchId") long dispatchId, @Param("name") String name, @Param("phone") String phone,
                  @Param("zipcode") String zipcode, @Param("roadAddress") String roadAddress, @Param("addressDetail") String addressDetail,
                  @Param("memo") String memo, @Param("by") String by);

    /** 새 회수 상자에 앞 상자(실패·취소)의 바꾼 회수지를 이어 씀 */
    int copyPickup(@Param("toId") long toId, @Param("fromId") long fromId);

    /** 신청한 사람 정보 (회수지 바꾸기 확인용) */
    record ClaimOwner(String orderNo, int orderCode, String claimType, String claimStatus, String faultParty, long remoteReturnFee,
                      Long memberId, Long guestId) {
    }

    ClaimOwner lockClaimOwner(@Param("claimId") long claimId);
}

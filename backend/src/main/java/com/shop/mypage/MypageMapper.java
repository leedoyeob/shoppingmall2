package com.shop.mypage;

import lombok.Builder;
import lombok.Getter;
import lombok.Setter;
import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Param;

import java.time.LocalDate;
import java.time.LocalDateTime;
import java.util.List;

/** 마이페이지 (배송지·적립금). SQL: mapper/mypage/MypageMapper.xml */
@Mapper
public interface MypageMapper {

    // ── 배송지

    /** 회원 행을 잠가 배송지 수·기본 배송지 바꾸기를 한 줄로 세움 */
    Long lockMember(@Param("memberId") long memberId);

    List<Address> findAddresses(@Param("memberId") long memberId);

    record Address(long addressId, boolean isDefault, String alias, String receiverName, String receiverPhone, String receiverTel,
                   String zipcode, String baseAddress, String detailAddress, LocalDateTime updatedAt) {
    }

    int countAddresses(@Param("memberId") long memberId);

    void insertAddress(AddressRow a);

    int updateAddress(AddressRow a);

    @Getter
    @Builder
    class AddressRow {
        @Setter
        private Long addressId;
        private long memberId;
        private String alias;
        private String receiverName;
        private String receiverPhone;
        private String receiverTel;
        private String zipcode;
        private String baseAddress;
        private String detailAddress;
        private String by;
    }

    int deleteAddress(@Param("memberId") long memberId, @Param("addressId") long addressId);

    /** 기본 배송지 내려놓기 (회원당 하나 UX_ADDR_DEFAULT라 새 기본을 정하기 전에 먼저) */
    int clearDefault(@Param("memberId") long memberId, @Param("by") String by);

    int setDefault(@Param("memberId") long memberId, @Param("addressId") long addressId, @Param("by") String by);

    /** 기본이 없으면 가장 최근에 고친 배송지를 기본으로 */
    int defaultNewest(@Param("memberId") long memberId, @Param("by") String by);

    // ── 적립금

    /** balance: 쓸 수 있는 적립금 (회원.총적립금, DB가 적립금내역마다 맞춤) / pending: 구매확정하면 받을 적립금 (결제한 진행 중 주문의 남은 수량 몫) */
    PointSummary findPointSummary(@Param("memberId") long memberId, @Param("soonDays") int soonDays);

    record PointSummary(long balance, long pending, long expiringSoon, LocalDate nextExpireDate) {
    }

    List<PointRow> findPointHistory(@Param("memberId") long memberId, @Param("limit") int limit);

    /** remain: 적립·복원 건에서 아직 쓰지 않은 금액 (사용·소멸 상세로 뺀 나머지) */
    record PointRow(long pointHistoryId, LocalDateTime occurredAt, String pointType, long pointAmount, long balanceAfter, String reason,
                    String orderNo, LocalDate expireDate, Long remain) {
    }
}

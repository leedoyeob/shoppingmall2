package com.shop.order;

import lombok.Builder;
import lombok.Getter;
import lombok.Setter;
import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Param;

import java.time.LocalDateTime;

/** 비회원 주문·조회. SQL: mapper/order/GuestMapper.xml */
@Mapper
public interface GuestMapper {

    /** 비회원 1행 (주문 한 건마다 새로). guestId는 자동 번호로 돌려받음 */
    void insertGuest(NewGuest g);

    @Getter
    @Builder
    class NewGuest {
        @Setter
        private Long guestId;
        private String name;
        private String phone;
        private String email;
        private LocalDateTime verifiedAt;
        private String txId;
        private int privacyYears;
    }

    /** 비회원휴대전화인증이력 1행 (고치거나 지우지 않음 -20317). purpose: 주문전 / 주문조회 / 취소신청 */
    void insertAuth(@Param("guestId") long guestId, @Param("purpose") String purpose, @Param("success") boolean success,
                    @Param("requestedAt") LocalDateTime requestedAt, @Param("verifiedAt") LocalDateTime verifiedAt,
                    @Param("expiresAt") LocalDateTime expiresAt, @Param("tries") int tries,
                    @Param("txId") String txId, @Param("ip") String ip);

    /** 같은 주문서를 다시 보냈는지 (주문중복방지키 + 같은 휴대폰) */
    String findOrderNoByRequestKey(@Param("requestKey") String requestKey, @Param("phone") String phone);

    /** 주문 조회: 비회원 주문이고 아직 개인정보를 지우지 않았으면 그 비회원 */
    LookupRow findForLookup(@Param("orderNo") String orderNo);

    record LookupRow(String orderNo, long guestId, String guestPhone, String guestStatus) {
    }
}

package com.shop.member;

import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Param;

import java.time.LocalDateTime;
import java.util.List;

@Mapper
public interface MemberMapper {

    /** 가입 화면에 보일 약관: 지금 시행 중인 이용약관·개인정보·쇼핑정보 수신 (주문고지는 주문서용) */
    List<SignupTerms> findSignupTerms();

    /** 새 회원의 등급: 사용 중인 등급 중 가장 낮은 단계 */
    Long findStartGradeId();

    boolean existsLoginId(String loginId);

    void insertMember(NewMember m);

    void insertAuthHistory(@Param("memberId") long memberId, @Param("purpose") String purpose,
                           @Param("success") String success, @Param("authAt") LocalDateTime authAt);

    /** channel: 쇼핑정보 수신이면 SMS·이메일마다 한 행 (광고 알림은 채널별 동의를 봄), 나머지 약관은 null */
    void insertTermsAgreement(@Param("memberId") long memberId, @Param("termsId") long termsId,
                              @Param("status") String status, @Param("channel") String channel, @Param("ip") String ip);

    // ── 로그인
    /** 로그인할 회원 행을 잠그고 읽음 (실패 횟수를 동시에 세도 틀리지 않게) */
    LoginRow lockForLogin(String loginId);

    void updateLoginFail(@Param("memberId") long memberId, @Param("failCount") int failCount, @Param("lock") boolean lock);

    void resetLoginFail(long memberId);

    void insertLoginHistory(@Param("memberId") long memberId, @Param("success") String success,
                            @Param("failReason") String failReason, @Param("ip") String ip, @Param("userAgent") String userAgent);

    MemberProfile findProfile(long memberId);

    // ── 휴면 해제 · 세션 확인
    record DormantRow(long memberId, String loginId, String memberName, String memberPhone, String memberStatus,
                      LocalDateTime passwordChangedAt) {
    }

    DormantRow lockDormant(long memberId);

    /** 본인인증이력 (시각은 DB 시계: 휴면일시와 비교하는 규칙이 있어서) */
    void insertAuthNow(@Param("memberId") long memberId, @Param("purpose") String purpose, @Param("success") String success);

    int releaseDormant(long memberId);

    record SessionState(String memberStatus, LocalDateTime passwordChangedAt) {
    }

    /** 로그인한 세션이 아직 유효한지 볼 값 (MemberSessionGuard, 요청마다) */
    SessionState sessionState(long memberId);

    /**
     * 가입 축하 쿠폰 자동 발급 (쿠폰: 자동발급 Y, 조건 가입축하, 발급중, 발급 기간·전체 한도 안).
     * 만료일 = 받은 날 + 사용일수, 또는 고정기간의 끝. 발급 규칙·회원당 한도·발급 수·이력은 DB 트리거가 확인·기록
     */
    List<SignupCoupon> findSignupCoupons();

    /** 쿠폰 한 장 발급. 쿠폰 표를 읽으며 넣으면 MySQL이 막아서 (발급 수를 올리는 트리거, 1442) 값을 미리 읽어 넣음 */
    int insertSignupCoupon(@org.apache.ibatis.annotations.Param("memberId") long memberId,
                           @org.apache.ibatis.annotations.Param("c") SignupCoupon c);

    record SignupCoupon(long couponId, java.time.LocalDateTime expiresAt) {
    }
}

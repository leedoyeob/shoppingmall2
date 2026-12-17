package com.shop.account;

import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Param;

import java.time.LocalDate;
import java.time.LocalDateTime;
import java.util.List;

/** 계정 찾기 · 내 정보 · 탈퇴 */
@Mapper
public interface AccountMapper {

    // ── 아이디·비밀번호 찾기 ──

    /** 이름·휴대폰이 같은, 아이디로 로그인하는 회원 (탈퇴 빼고) */
    List<FoundId> findLoginIds(@Param("name") String name, @Param("phone") String phone);

    record FoundId(String loginId, LocalDateTime joinedAt, String memberStatus) {
    }

    /** 아이디로 회원 (탈퇴 빼고, 아이디가 없거나 다르면 null) */
    ResetTarget findByLoginId(String loginId);

    record ResetTarget(long memberId, String memberPhone) {
    }

    void insertAuthHistory(@Param("memberId") long memberId, @Param("purpose") String purpose,
                           @Param("success") String success, @Param("authAt") LocalDateTime authAt);

    void saveResetToken(@Param("memberId") long memberId, @Param("hash") String hash, @Param("minutes") int minutes);

    /** 쓸 수 있는 재설정값의 회원 (만료·사용·탈퇴면 null), 행을 잠금 */
    TokenOwner lockByResetToken(String hash);

    record TokenOwner(long memberId, String passwordHash) {
    }

    /** 재설정값으로 비밀번호를 바꿈: 실패 횟수·잠금도 풂, 재설정값은 쓴 것으로 */
    int resetPassword(@Param("memberId") long memberId, @Param("hash") String passwordHash);

    // ── 내 정보 ──

    Profile findProfile(long memberId);

    record Profile(String loginId, String memberName, String memberPhone, String memberEmail, LocalDate birthDate,
                   String gender, String nickname, Integer height, Integer weight, Integer shoeSize,
                   String joinPath, LocalDateTime joinedAt, LocalDateTime passwordChangedAt) {
    }

    boolean existsNickname(@Param("nickname") String nickname, @Param("memberId") long memberId);

    void updateProfile(@Param("memberId") long memberId, @Param("p") ProfileForm p);

    void updatePhone(@Param("memberId") long memberId, @Param("phone") String phone, @Param("verifiedAt") LocalDateTime verifiedAt);

    /** 회원 행을 잠그고 비밀번호·상태를 읽음 */
    Locked lockMember(long memberId);

    record Locked(long memberId, String memberStatus, String passwordHash, long totalPoint) {
    }

    void updatePassword(@Param("memberId") long memberId, @Param("hash") String passwordHash);

    void insertHistory(@Param("memberId") long memberId, @Param("item") String item,
                       @Param("before") String before, @Param("after") String after, @Param("ip") String ip);

    // ── 탈퇴 ──

    /** 끝나지 않은 주문 (주문접수~배송완료) */
    List<String> findOpenOrders(long memberId);

    /** 처리 중인 취소·교환·반품 신청 (접수·승인·회수중) */
    List<String> findOpenClaims(long memberId);

    long findTotalPoint(long memberId);

    int countUsableCoupons(long memberId);

    /** 탈퇴하면 사라지는 적립금: 소멸 1건 */
    void insertPointExpire(ExpireRow row);

    @lombok.Getter
    @lombok.Setter
    @lombok.Builder
    class ExpireRow {
        private Long pointHistoryId;
        private long memberId;
        private long amount;
    }

    List<PointSource> findPointSources(long memberId);

    record PointSource(long pointHistoryId, long remain) {
    }

    void insertPointUseDetail(@Param("useId") long useId, @Param("sourceId") long sourceId, @Param("amount") long amount);

    int revokeCoupons(long memberId);

    int deleteBankAccounts(long memberId);

    int deleteAddresses(long memberId);

    int deleteCart(long memberId);

    int cancelRestockAlerts(long memberId);

    int deleteInterests(long memberId);

    int withdraw(@Param("memberId") long memberId, @Param("reason") String reason, @Param("keepDays") int keepDays);
}

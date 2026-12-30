package com.shop.admin.member;

import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Param;

import java.time.LocalDate;
import java.time.LocalDateTime;
import java.util.List;

/**
 * 관리자 회원·쿠폰 (메뉴 '회원'). 회원 상태가 바뀌면 DB가 회원이력(상태변경, 처리자 @admin_id)을 남기고,
 * 쿠폰 발급은 DB가 발급 조건·회원당 한도·발급수량·쿠폰이력을 맡음 (TRG_MCOUPON_ISSUE).
 * 칸 순서 = 레코드 순서 (MyBatis 생성자 자동 연결).
 */
@Mapper
public interface AdminMemberMapper {

    // ── 회원 ──

    record Filter(String q, String status, Long gradeId) {
    }

    /** 목록은 휴대폰·이메일을 가려서 */
    record MemberRow(long memberId, String loginId, String memberName, String phoneMasked, String emailMasked, String gradeName,
                     String memberStatus, LocalDateTime joinedAt, LocalDateTime lastLoginAt, long totalPoint, boolean locked,
                     long orderCount, long paidAmount) {
    }

    List<MemberRow> findMembers(@Param("f") Filter f, @Param("offset") int offset, @Param("limit") int limit);

    int countMembers(@Param("f") Filter f);

    record Grade(long gradeId, String gradeName, int gradeLevel, double pointRate, double discountRate, String freeShippingYn,
                 long upgradeAmount, int evalMonths, long memberCount) {
    }

    List<Grade> grades();

    /** 상세: 개인정보 전부 (조회 기록을 남기고 보여 줌) */
    record MemberDetail(long memberId, String loginId, String memberName, String nickname, String memberPhone, String memberEmail,
                        LocalDate birthDate, String gender, String gradeName, String memberStatus, String joinPath,
                        LocalDateTime joinedAt, LocalDateTime lastLoginAt, long totalPoint, int loginFailCount, LocalDateTime lockedAt,
                        LocalDateTime suspendStartAt, LocalDateTime suspendEndAt, String suspendReason, LocalDateTime withdrawnAt,
                        long orderCount, long paidAmount, long confirmedAmount) {
    }

    MemberDetail findMember(@Param("memberId") long memberId);

    record OrderLine(String orderNo, LocalDateTime orderedAt, String orderStatus, long finalAmount, String firstProductName, int lineCount) {
    }

    List<OrderLine> recentOrders(@Param("memberId") long memberId, @Param("limit") int limit);

    record CouponLine(long memberCouponId, String couponName, String holdStatus, String issuePath, LocalDateTime issuedAt,
                      LocalDateTime expiresAt, LocalDateTime usedAt) {
    }

    List<CouponLine> memberCoupons(@Param("memberId") long memberId, @Param("limit") int limit);

    record PointLine(long pointHistoryId, String pointType, long pointAmount, long balanceAfter, String reason, String orderNo,
                     LocalDateTime occurredAt, LocalDateTime expireDate) {
    }

    List<PointLine> points(@Param("memberId") long memberId, @Param("limit") int limit);

    record HistoryLine(String historyType, String targetItem, String beforeValue, String afterValue, String actor, String adminId,
                       String reason, LocalDateTime occurredAt) {
    }

    List<HistoryLine> history(@Param("memberId") long memberId, @Param("limit") int limit);

    record LoginLine(LocalDateTime loginAt, String loginSuccessYn, String failReason, String accessIp) {
    }

    List<LoginLine> logins(@Param("memberId") long memberId, @Param("limit") int limit);

    /** 상태·잠금을 바꾸기 전에 잠금 */
    String lockStatus(@Param("memberId") long memberId);

    int unlock(@Param("memberId") long memberId, @Param("by") String by);

    int suspend(@Param("memberId") long memberId, @Param("until") LocalDateTime until, @Param("reason") String reason, @Param("by") String by);

    int resume(@Param("memberId") long memberId, @Param("by") String by);

    /** 관리자기록 + 이유 (회원이력은 고칠 수 없어 이유는 여기에) */
    int insertLogWithReason(@Param("adminId") String adminId, @Param("type") String type, @Param("targetType") String targetType,
                            @Param("targetKey") String targetKey, @Param("rowCount") int rowCount, @Param("oldValue") String oldValue,
                            @Param("newValue") String newValue, @Param("reason") String reason, @Param("ip") String ip);

    long lockPointBalance(@Param("memberId") long memberId);

    int insertPointGrant(@Param("memberId") long memberId, @Param("amount") long amount, @Param("balanceAfter") long balanceAfter,
                         @Param("reason") String reason, @Param("expireDate") LocalDate expireDate, @Param("by") String by);

    // ── 쿠폰 ──

    record CouponRow(long couponId, String couponName, String couponStatus, String autoIssueYn, String manualIssueYn,
                     String autoIssueCondition, String targetType, String targetName, String discountType, long discountValue,
                     long minOrderAmount, Long maxDiscountAmount, String stackableYn, String validityType, LocalDateTime validFrom,
                     LocalDateTime validTo, Integer validDaysAfterIssue, LocalDateTime issueStartAt, LocalDateTime issueEndAt,
                     int perMemberLimit, Integer totalIssueLimit, int issuedCount, long usableCount, long usedCount, LocalDateTime createdAt) {
    }

    List<CouponRow> findCoupons(@Param("status") String status, @Param("hideOff") boolean hideOff, @Param("offset") int offset, @Param("limit") int limit);

    int countCoupons(@Param("status") String status, @Param("hideOff") boolean hideOff);

    CouponRow findCoupon(@Param("couponId") long couponId);

    record NewCoupon(String couponName, String targetType, Long targetCategoryId, Long targetProductId, String stackableYn,
                     String discountType, long discountValue, long minOrderAmount, Long maxDiscountAmount, String validityType,
                     LocalDateTime validFrom, LocalDateTime validTo, Integer validDaysAfterIssue, LocalDateTime issueEndAt,
                     int perMemberLimit, Integer totalIssueLimit) {
    }

    int insertCoupon(@Param("c") NewCoupon c, @Param("by") String by);

    long lastId();

    int setCouponStatus(@Param("couponId") long couponId, @Param("from") String from, @Param("to") String to, @Param("by") String by);

    /** 발급 대상: 정상 회원만. loginIds가 있으면 그 아이디들, gradeId가 있으면 그 등급 전체 */
    record Target(long memberId, String loginId) {
    }

    List<Target> targetsByLoginIds(@Param("loginIds") List<String> loginIds);

    List<Target> targetsByGrade(@Param("gradeId") long gradeId, @Param("limit") int limit);

    int heldCount(@Param("couponId") long couponId, @Param("memberId") long memberId);

    /** 만료일시: 고정기간 = 사용끝일시, 발급후일수 = 지금 + N일 (DB가 정책보다 늦지 않은지 다시 봄) */
    LocalDateTime expiresAtNow(@Param("couponId") long couponId);

    int issue(@Param("couponId") long couponId, @Param("memberId") long memberId, @Param("adminId") String adminId,
              @Param("requestKey") String requestKey, @Param("expiresAt") LocalDateTime expiresAt);

    boolean categoryExists(@Param("categoryId") long categoryId);

    boolean productExists(@Param("productId") long productId);
}

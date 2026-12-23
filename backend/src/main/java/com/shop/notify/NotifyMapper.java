package com.shop.notify;

import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Param;

import java.time.LocalDateTime;
import java.util.List;

/** 알림 (NOTIFICATION·NOTIFICATION_TEMPLATE) + 재입고 알림 신청 (INTEREST 재입고알림) */
@Mapper
public interface NotifyMapper {

    record Template(String templateCode, String eventType, String channel, String messageKind, String title, String body) {
    }

    /** 사용 중인 틀 (이벤트마다 채널 하나씩: UX_NTPL_ACTIVE) */
    List<Template> activeTemplates();

    /**
     * 아직 알림을 안 만든 일 하나. 키 꼬리 = 발송요청키에서 "이벤트|채널|" 뒤.
     * 문구 값 v1~v4는 이벤트마다 뜻이 다름 (NotifyService.VARS)
     */
    record Event(String eventType, String keyTail, String orderNo, Long memberId, Long guestId, String phoneEnc, String phone,
                 Long dispatchId, Long claimId, Long interestId, String v1, String v2, String v3, String v4) {
    }

    List<Event> paidOrders(@Param("prefix") String prefix, @Param("since") LocalDateTime since);

    List<Event> shippedBoxes(@Param("prefix") String prefix, @Param("since") LocalDateTime since);

    List<Event> deliveredBoxes(@Param("prefix") String prefix, @Param("since") LocalDateTime since);

    List<Event> canceledOrders(@Param("prefix") String prefix, @Param("since") LocalDateTime since);

    List<Event> refunds(@Param("prefix") String prefix, @Param("since") LocalDateTime since);

    List<Event> approvedClaims(@Param("prefix") String prefix, @Param("since") LocalDateTime since);

    /** 기다리는 재입고 알림 중 이제 살 수 있게 된 것 (정상 회원만) */
    List<Event> restocked(@Param("limit") int limit);

    // ── 회원 알림 (2026-12-12): 쿠폰발급(광고성: 받는 채널 수신 동의 회원만) · 적립금소멸예정 · 휴면예정 (이메일)

    /** 쿠폰발급: v1 쿠폰명. memberCouponId는 Event.claimId 자리 대신 따로 (couponEvents가 돌려줌) */
    record CouponEvent(String keyTail, long memberId, long memberCouponId, String phone, String couponName) {
    }

    List<CouponEvent> issuedCoupons(@Param("prefix") String prefix, @Param("since") LocalDateTime since, @Param("channel") String channel);

    /** 적립금소멸예정: v1 만료일 · v2 금액 (days일 안에 사라질 남은 적립금, 회원·가장 빠른 만료일마다 한 번) */
    List<Event> expiringPoints(@Param("prefix") String prefix, @Param("days") int days);

    /** 휴면예정: v1 휴면예정일 (휴면 days일 전, 안내 안 한 회원) */
    List<Event> dormantSoon(@Param("prefix") String prefix, @Param("days") int days);

    int markDormantNoticed(@Param("memberId") long memberId);

    List<Event> newDeviceLogins(@Param("prefix") String prefix, @Param("since") LocalDateTime since);

    /** 관리자낯선곳로그인 (2026-12-23): v1 일시 · v2 접속IP. 받는 사람이 회원이 아니라 관리자라 Event와 따로 */
    record AdminLogin(String keyTail, String adminId, String phone, String at, String ip) {
    }

    List<AdminLogin> newPlaceAdminLogins(@Param("prefix") String prefix, @Param("since") LocalDateTime since);

    /** 이메일 받는 곳: 주문이면 주문자 이메일(암호문), 아니면 정상 회원 이메일 */
    record EmailTarget(String ordererEmailEnc, String memberEmail) {
    }

    EmailTarget emailFor(@Param("orderNo") String orderNo, @Param("memberId") Long memberId);

    /** 광고성 알림을 보내기 직전 그 채널의 최근 수신 동의가 '동의'인지 */
    boolean adConsent(@Param("id") long notificationId);

    record NewNotification(String templateCode, String requestKey, Long retryOfId, int retryNo, Long memberId, Long guestId, String phone,
                           String email, String orderNo, Long dispatchId, Long claimId, Long interestId, Long memberCouponId, String title,
                           String body, String adminId, String receiverAdminId) {
    }

    int insert(@Param("n") NewNotification n);

    /** 재입고 알림을 '보냄'으로 (한 번만: TRG_INTEREST_SENT_END) */
    int markInterestSent(@Param("interestId") long interestId);

    // ── 보내기 (가짜 업체) ──

    record Outgoing(long notificationId, String channel, String messageKind, String phone, String email, String title, String body) {
    }

    List<Outgoing> lockRequested(@Param("limit") int limit);

    int markAccepted(@Param("id") long id, @Param("externalId") String externalId);

    int markFailed(@Param("id") long id, @Param("kind") String kind, @Param("reason") String reason);

    record Accepted(long notificationId, String externalMessageId) {
    }

    List<Accepted> lockAccepted(@Param("limit") int limit);

    int markSucceeded(@Param("id") long id);

    // ── 재시도 ──

    record Failed(long notificationId, String templateCode, String requestKey, int retryNo, Long memberId, Long guestId, String phone,
                  String email, String orderNo, Long dispatchId, Long claimId, Long interestId, Long memberCouponId, String title,
                  String body, String failKind, LocalDateTime completedAt, boolean retried, String ordererPhoneEnc, String memberPhone,
                  String receiverAdminId, String adminPhone) {
    }

    /** 자동 재시도할 일시 실패 (아직 다음 차수가 없고 차수 &lt; maxRetry, 끝난 지 delay초 지남) */
    List<Failed> retryable(@Param("maxRetry") int maxRetry, @Param("delaySeconds") int delaySeconds, @Param("limit") int limit);

    Failed findFailed(@Param("id") long id);

    // ── 고객 ──

    record MyNotification(long notificationId, String eventType, String channel, String sendStatus, String sentBody, LocalDateTime requestedAt,
                          LocalDateTime completedAt, String orderNo) {
    }

    List<MyNotification> mine(@Param("memberId") long memberId, @Param("limit") int limit);

    record RestockRow(long interestId, long productId, int optionSeq, String productName, String colorName, String sizeName, String imageUrl,
                      String alertStatus, boolean buyable, LocalDateTime createdAt, LocalDateTime sentAt) {
    }

    List<RestockRow> myRestocks(@Param("memberId") long memberId);

    List<RestockController.RestockState> waitingOptions(@Param("memberId") long memberId, @Param("productId") long productId);

    record OptionState(String productStatus, String optionStatus, int stockQty) {
    }

    OptionState optionState(@Param("productId") long productId, @Param("optionSeq") int optionSeq);

    int countWaiting(@Param("memberId") long memberId);

    Long findWaiting(@Param("memberId") long memberId, @Param("productId") long productId, @Param("optionSeq") int optionSeq);

    int insertRestock(@Param("memberId") long memberId, @Param("productId") long productId, @Param("optionSeq") int optionSeq);

    int cancelRestock(@Param("memberId") long memberId, @Param("interestId") long interestId);

    // ── 관리자 ──

    record Filter(String status, String eventType, String q) {
    }

    record AdminRow(long notificationId, String templateCode, String eventType, String channel, String sendStatus, int retryNo, Long retryOfId,
                    Long memberId, String loginId, Long guestId, String phoneMasked, String orderNo, String sentBody, LocalDateTime requestedAt,
                    LocalDateTime acceptedAt, LocalDateTime completedAt, String failKind, String failReason, String adminId, boolean retried,
                    String receiverAdminId) {
    }

    List<AdminRow> findForAdmin(@Param("f") Filter f, @Param("offset") int offset, @Param("limit") int limit);

    int countForAdmin(@Param("f") Filter f);

    record StatusCount(String sendStatus, int today, int all) {
    }

    List<StatusCount> statusCounts();

    record RestockWaiting(long productId, int optionSeq, String productName, String colorName, String sizeName, String optionStatus, int stockQty,
                          int waiting, LocalDateTime oldest) {
    }

    List<RestockWaiting> restockWaiting(@Param("limit") int limit);

    record TemplateRow(String templateCode, String eventType, String channel, String messageKind, String title, String body,
                       String kakaoTemplateCode, String useYn, int sent30d, int failed30d) {
    }

    List<TemplateRow> templates();
}

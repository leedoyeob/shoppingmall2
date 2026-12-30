package com.shop.order;

import lombok.Builder;
import lombok.Getter;
import lombok.Setter;
import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Param;

import java.time.LocalDateTime;
import java.util.List;

/**
 * 가상계좌·무통장입금 결제(입금 대기 → 입금 확인), PG 웹훅, 환불 계좌 1원 인증, 계좌로 돌려주는 환불.
 * SQL은 mapper/order/DepositMapper.xml
 */
@Mapper
public interface DepositMapper {

    // ── 입금 결제

    record Bank(String code, String name) {
    }

    List<Bank> banks();

    record ShopAccount(long bankAccountId, String bankCode, String bankName, String accountNo, String holder) {
    }

    /** 주문서에 안내할 쇼핑몰 계좌 (사용중, 표시 순서 첫 번째) */
    ShopAccount findShopAccount();

    @Getter
    @Setter
    @Builder
    class NewDeposit {
        private Long paymentDetailId;
        private long paymentId;
        private String idempotencyKey;
        private String payMethod;        // 가상계좌 · 무통장입금
        private long amount;
        private String ip;
        private String pgProvider;       // 가상계좌만
        private String pgTid;            // 가상계좌만 (발급 거래번호)
        private String depositBankCode;  // 가상계좌만
        private String depositAccountNo; // 가상계좌만
        private Long bankAccountId;      // 무통장만
        private String depositorName;
    }

    int insertDeposit(NewDeposit d);

    int setReceipt(@Param("paymentId") long paymentId, @Param("type") String type, @Param("no") String no);

    /** 입금 대기(승인대기) 시도 수 */
    int countWaiting(@Param("paymentId") long paymentId);

    record Waiting(long paymentDetailId, String payMethod, long amount, Long bankAccountId, String depositorName, String pgTid) {
    }

    Waiting findWaiting(@Param("paymentId") long paymentId);

    /** 입금 대기를 접음 (결제수단 변경) */
    int failWaiting(@Param("paymentId") long paymentId, @Param("reason") String reason);

    record TidDetail(long paymentDetailId, String orderNo, String payMethod, String approvalStatus, long amount) {
    }

    TidDetail findByTid(@Param("provider") String provider, @Param("tid") String tid);

    int approveVbank(@Param("id") long paymentDetailId, @Param("deposited") long deposited);

    int insertBankDeposit(@Param("bankAccountId") long bankAccountId, @Param("detailId") long paymentDetailId,
                          @Param("amount") long amount, @Param("depositorName") String depositorName,
                          @Param("depositedAt") LocalDateTime depositedAt, @Param("memo") String memo, @Param("adminId") String adminId);

    int approveBank(@Param("id") long paymentDetailId, @Param("adminId") String adminId);

    /** 취소된 주문에 남은 입금 대기 → 입금기한만료 */
    int expireWaitingOfCanceled();

    /** 주문 상세 화면: 입금할 곳 (입금 대기일 때만 행이 있음) */
    record DepositInfo(String payMethod, String bankName, String accountNo, String holder, String depositorName, long amount,
                       LocalDateTime dueAt,
                       /** 결제 금액보다 많이 입금돼 관리자가 확인하는 중 (또 입금하거나 다른 수단으로 결제하지 않게) */
                       boolean overpaid) {
    }

    boolean isOverpaid(@Param("paymentId") long paymentId);

    DepositInfo findDepositInfo(@Param("orderNo") String orderNo);

    // ── 관리자: 무통장 입금 확인

    record WaitingRow(String orderNo, LocalDateTime orderedAt, String ordererName, long amount, String depositorName,
                      String bankName, String accountNo, LocalDateTime dueAt, boolean expired) {
    }

    List<WaitingRow> findBankWaitingList();

    /** 관리자 메뉴 숫자: 입금 확인을 기다리는 무통장 · 보낼 계좌 환불 · 처리 실패한 PG 알림 (2026-12-22) */
    record WorkCounts(long deposits, long transfers, long webhooks) {
    }

    WorkCounts workCounts();

    // ── PG 웹훅

    @Getter
    @Setter
    @Builder
    class NewWebhook {
        private Long webhookEventId;
        private String provider;
        private String eventId;
        private String eventType;
        private String payload;
        private String signatureValid;   // Y · N
        private String status;           // 수신 · 무시
        private LocalDateTime processedAt;
    }

    /** 같은 알림번호가 이미 있으면 0행 (INSERT IGNORE가 아니라 NOT EXISTS: 다른 오류는 그대로 올라오게) */
    int insertWebhook(NewWebhook w);

    record Webhook(long webhookEventId, String processStatus, int retryCount) {
    }

    Webhook findWebhook(@Param("provider") String provider, @Param("eventId") String eventId);

    int webhookDone(@Param("id") long id, @Param("detailId") Long detailId, @Param("status") String status);

    int webhookFailed(@Param("id") long id, @Param("detailId") Long detailId, @Param("error") String error);

    record WebhookRow(long webhookEventId, String provider, String eventId, String eventType, String processStatus,
                      int retryCount, String lastError, String orderNo, LocalDateTime createdAt, LocalDateTime processedAt) {
    }

    List<WebhookRow> findWebhooks(@Param("status") String status);

    /** 다시 처리할 실패 알림의 원문 */
    String findWebhookPayload(@Param("id") long webhookEventId);

    // ── 환불 계좌

    /** 계좌로 돌려줘야 하는데 아직 끝나지 않은 환불 (가상계좌·무통장입금 결제의 결제취소 '요청') */
    record PendingRefund(long paymentCancelId, long paymentDetailId, String payMethod, String cancelMethod, long amount,
                         boolean accountReady, LocalDateTime requestedAt, String pgTid) {
    }

    List<PendingRefund> findPendingRefunds(@Param("orderNo") String orderNo);

    record OrderOwner(String orderNo, Long memberId, Long guestId, String ordererName) {
    }

    OrderOwner lockOrderOwner(@Param("orderNo") String orderNo);

    @Getter
    @Setter
    @Builder
    class NewVerify {
        private Long accountVerifyId;
        private Long memberId;
        private Long guestId;
        private String orderNo;
        private long paymentCancelId;
        private String bankCode;
        private String accountNoEnc;
        private String accountHash;
        private String holderName;
        private int validMinutes;
        private String idempotencyKey;
        private String by;
    }

    int insertVerify(NewVerify v);

    int markTransferred(@Param("id") long id, @Param("codeHash") String codeHash, @Param("memo") String memo,
                        @Param("txId") String txId, @Param("holder") String verifiedHolder);

    int markVerifyFailed(@Param("id") long id, @Param("reason") String reason);

    int insertVerifyHistory(@Param("id") long id, @Param("event") String event, @Param("before") String before,
                            @Param("after") String after, @Param("attempt") Integer attempt, @Param("result") String result,
                            @Param("failReason") String failReason, @Param("actor") String actor, @Param("ip") String ip,
                            @Param("providerId") String providerId);

    record OpenVerify(long accountVerifyId, long paymentCancelId, String verifyStatus, String bankCode, String bankName,
                      String accountNoEnc, String accountHash, String inputHolderName, String verifiedHolderName,
                      String codeHash, int failCount, LocalDateTime expiresAt, boolean expired) {
    }

    /** 이 주문의 진행 중 인증 (요청·송금완료). lock = true면 잠금 */
    List<OpenVerify> findOpenVerifies(@Param("orderNo") String orderNo, @Param("lock") boolean lock);

    record ExpiredVerify(long accountVerifyId, String verifyStatus, int failCount) {
    }

    java.util.List<ExpiredVerify> expiredOpenVerifies(@Param("limit") int limit);

    int cancelVerify(@Param("id") long id, @Param("status") String status);

    int addVerifyFail(@Param("id") long id, @Param("reason") String reason, @Param("toFailed") boolean toFailed);

    int verifyDone(@Param("id") long id, @Param("match") String match);

    int insertRefundAccount(@Param("cancelId") long paymentCancelId, @Param("verifyId") long accountVerifyId,
                            @Param("bankCode") String bankCode, @Param("enc") String accountNoEnc, @Param("hash") String accountHash,
                            @Param("holder") String holderName, @Param("by") String by);

    // ── 관리자: 계좌로 직접 보내는 환불 (무통장입금)

    record TransferRow(long paymentCancelId, String orderNo, String ordererName, long amount, LocalDateTime requestedAt,
                       LocalDateTime refundDueDate, boolean accountReady, String bankName, String accountNoEnc, String holderName,
                       String createdBy, String bankCode) {
    }

    List<TransferRow> findTransferQueue();

    TransferRow lockTransfer(@Param("id") long paymentCancelId);

    int transferDone(@Param("id") long paymentCancelId, @Param("adminId") String adminId, @Param("transferNo") String transferNo);

    /** 그 결제취소를 낸 결제의 수단 (계좌로 돌려줄지 PG로 취소할지) */
    String findCancelPayMethod(@Param("id") long paymentCancelId);

    /** 그 결제취소의 주문 (결제 상태 맞추기용) */
    String findCancelOrderNo(@Param("id") long paymentCancelId);
}

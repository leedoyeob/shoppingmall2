package com.shop.order;

import lombok.Builder;
import lombok.Getter;
import lombok.Setter;
import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Param;

import java.util.List;

/**
 * 반품·교환 배송비 따로 결제 (결제상세 결제용도 반품배송비·교환배송비 + 신청ID, DB CK_PD_PURPOSE).
 * 주문 결제 금액·결제상태 계산(주문결제만 셈)에는 들어가지 않음.
 */
@Mapper
public interface ClaimFeeMapper {

    /** fee = 반품배송비 + 도서산간 회수비. paid = 승인된 배송비 결제 중 아직 안 돌려준 금액 */
    record FeeClaim(long claimId, String orderNo, int orderCode, String claimType, String claimStatus, String feeMethod, long fee,
                    Long memberId, Long guestId, long paymentId, long paid, int pending) {
    }

    FeeClaim lockFeeClaim(@Param("claimId") long claimId);

    /** 주문의 신청 중 배송비 결제가 걸린 것 (화면용): 신청ID → 낸 금액 */
    List<FeeClaim> findFeeClaims(@Param("orderNo") String orderNo);

    @Getter
    @Setter
    @Builder
    class NewFeeDetail {
        private Long paymentDetailId;
        private long paymentId;
        private long claimId;
        private String purpose;            // 반품배송비 / 교환배송비
        private String idempotencyKey;
        private long amount;
        private String ip;
        private String pgProvider;
        private String payMethod;          // 카드 / 간편결제
        private String easyPayProvider;
        private String cardCompanyCode;
        private int installmentMonths;
    }

    int insertFeeDetail(NewFeeDetail d);

    /** 같은 요청 번호로 이미 만든 배송비 결제 (다시 눌러도 한 번만) */
    Long findFeeDetailByKey(@Param("claimId") long claimId, @Param("idempotencyKey") String idempotencyKey);

    /** 돌려줄 배송비 결제: 승인됐고 덜 돌려준 것 */
    record PaidFee(long paymentDetailId, String pgTid, long left) {
    }

    List<PaidFee> findPaidFees(@Param("claimId") long claimId);

    /** 배송비 환불 (신청ID 없이 이유를 적음 — DB CK_PC_REASON: 신청 몫 환불이 아님) */
    @Getter
    @Setter
    @Builder
    class NewFeeRefund {
        private Long paymentCancelId;
        private long paymentDetailId;
        private String requestKey;
        private String requestedBy;        // 고객 / 관리자 / 시스템
        private long amount;
        private String reason;
        private String createdBy;
    }

    int insertFeeRefund(NewFeeRefund r);
}

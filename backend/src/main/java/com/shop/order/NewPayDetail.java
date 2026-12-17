package com.shop.order;

import lombok.Builder;
import lombok.Getter;
import lombok.Setter;

/** 결제 시도 한 번 (결제상세). 승인요청으로 넣고 PG 응답에 따라 승인·실패로 바꿈. 다시 시도하면 새 행 */
@Getter
@Setter
@Builder
public class NewPayDetail {
    private Long paymentDetailId;
    private long paymentId;
    private String idempotencyKey;
    private long amount;
    private String ip;
    private String pgProvider;
    private String payMethod;         // 카드 · 간편결제
    private String easyPayProvider;   // 간편결제일 때만
    private String cardCompanyCode;
    private int installmentMonths;
}

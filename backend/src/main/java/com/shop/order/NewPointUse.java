package com.shop.order;

import lombok.Builder;
import lombok.Getter;
import lombok.Setter;

/** 적립금 사용 기록 한 행 (변동금액은 음수로 넣음) */
@Getter
@Setter
@Builder
public class NewPointUse {
    private Long pointHistoryId;
    private long memberId;
    private String orderNo;
    private long amount;
    private long balanceAfter;
}

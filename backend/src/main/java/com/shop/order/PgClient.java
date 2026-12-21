package com.shop.order;

import java.time.LocalDateTime;
import java.util.List;

/**
 * 결제대행사(PG)와 주고받는 부분. 지금은 FakePgClient(포트폴리오용 가짜) 하나.
 * 실제 PG로 바꿀 때 이 인터페이스만 새로 구현하면 됨 (주문·결제완료 처리는 그대로).
 */
public interface PgClient {

    String provider();

    /** 카드 승인. 거절이면 Declined를 던짐 */
    Approval approve(String orderNo, long amount, String cardCompanyCode, int installmentMonths, boolean simulateDecline);

    /** 승인 취소 (전액 또는 일부). 돌려준 취소 거래번호. 실패면 예외 */
    String cancel(String pgTid, long amount, String reason);

    /** 가상계좌 발급 (이 주문 전용 입금 계좌). 입금되면 PG가 웹훅(VBANK_DEPOSIT)으로 알려 줌 */
    VirtualAccount issueVirtualAccount(String orderNo, long amount, String bankCode);

    /**
     * 대사(정산 대조)용: 결제 회사 쪽에 남은 거래 목록 (실제 PG는 정산 파일·거래 조회 API).
     * at이 from 이상 to 미만인 승인·취소. 카드·간편결제 승인과 모든 승인취소 (가상계좌 입금은 웹훅으로 따로 맞춤)
     */
    List<PgTx> transactions(LocalDateTime from, LocalDateTime to);

    /** 이 시각보다 앞선 우리 거래는 목록에 없을 수 있음 (가짜 PG는 켜진 뒤만 기억). 실제 PG는 null (이틀 치 목록에 다 있음) */
    default LocalDateTime ledgerSince() {
        return null;
    }

    /** 결제 회사 쪽 거래 한 줄. type 승인·취소, 취소면 originalTid = 취소한 승인 거래번호 */
    record PgTx(String type, String tid, String originalTid, String approvalNo, String orderNo, long amount, LocalDateTime at) {
    }

    record VirtualAccount(String pgTid, String accountNo) {
    }

    record Approval(String pgTid, String approvalNo, String maskedCardNo, String cardType, String receiptUrl, String resultCode) {
    }

    class Declined extends RuntimeException {
        private final String failType;
        private final String resultCode;
        private final String pgTid;

        public Declined(String failType, String message, String resultCode, String pgTid) {
            super(message);
            this.failType = failType;
            this.resultCode = resultCode;
            this.pgTid = pgTid;
        }

        public String failType() {
            return failType;
        }

        public String resultCode() {
            return resultCode;
        }

        public String pgTid() {
            return pgTid;
        }
    }
}

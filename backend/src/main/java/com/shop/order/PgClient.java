package com.shop.order;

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

package com.shop.order;

/**
 * 은행(펌뱅킹) 연동: 1원 송금으로 계좌 주인 확인. 지금은 FakeBankClient(포트폴리오용 가짜) 하나.
 * 실제 업체로 바꿀 때 이 인터페이스만 새로 구현하면 됨.
 */
public interface BankClient {

    /**
     * 그 계좌로 1원을 보내고 입금자 칸에 memo를 적음. 은행이 알려 준 실제 예금주를 돌려줌
     * (typedHolder = 고객이 적은 예금주. 예금주 조회 API처럼 같이 보냄). 계좌가 없거나 막혀 있으면 NoAccount.
     */
    Transfer sendOneWon(String bankCode, String accountNo, String typedHolder, String memo);

    record Transfer(String txId, String holderName) {
    }

    class NoAccount extends RuntimeException {
        public NoAccount(String message) {
            super(message);
        }
    }
}

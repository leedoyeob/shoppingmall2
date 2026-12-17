package com.shop.order;

import lombok.extern.slf4j.Slf4j;
import org.springframework.stereotype.Component;

import java.util.UUID;

/**
 * 포트폴리오용 가짜 은행. 실제로 돈을 보내지 않음.
 * 시험용 규칙: 계좌번호가 0000으로 끝나면 없는 계좌, 9999로 끝나면 예금주가 다른 사람(김타인). 그 밖에는 적은 예금주 그대로.
 */
@Slf4j
@Component
public class FakeBankClient implements BankClient {

    @Override
    public Transfer sendOneWon(String bankCode, String accountNo, String typedHolder, String memo) {
        if (accountNo.endsWith("0000")) throw new NoAccount("없는 계좌이거나 입금할 수 없는 계좌입니다. (테스트)");
        String holder = accountNo.endsWith("9999") ? "김타인" : typedHolder;
        String tx = "FAKEB-" + UUID.randomUUID().toString().replace("-", "").substring(0, 20);
        log.info("가짜 은행 1원 송금 bank={} account=****{} memo={} tx={}", bankCode, accountNo.substring(accountNo.length() - 4), memo, tx);
        return new Transfer(tx, holder);
    }
}

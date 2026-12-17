package com.shop.admin;

import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Component;
import org.springframework.transaction.support.TransactionTemplate;

import java.util.function.Supplier;

/**
 * 관리자 처리를 한 트랜잭션으로 실행하면서 DB 연결에 처리자(@admin_id)·접속 IP를 붙임.
 * DB 트리거가 이 값으로 고친사람·배송이력 처리자·관리자기록을 남김. 연결은 풀로 돌려쓰므로 끝나면 꼭 지움.
 */
@Component
@RequiredArgsConstructor
public class AdminActor {

    private final TransactionTemplate tx;
    private final AdminMapper admins;

    public <T> T run(String adminId, String ip, Supplier<T> work) {
        return tx.execute(st -> {
            admins.setActor(adminId, ip);
            try {
                return work.get();
            } finally {
                admins.clearActor();
            }
        });
    }

    public void run(String adminId, String ip, Runnable work) {
        run(adminId, ip, () -> {
            work.run();
            return null;
        });
    }
}

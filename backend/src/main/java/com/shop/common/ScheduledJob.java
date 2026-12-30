package com.shop.common;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;

import java.util.function.Supplier;

/** 자동 작업의 공통 부분: 한 단계가 실패해도 기록만 남기고 다음 단계·다음 차례는 계속 */
public abstract class ScheduledJob {

    protected final Logger log = LoggerFactory.getLogger(getClass());

    protected final void step(String name, Runnable work) {
        count(name, () -> {
            work.run();
            return 0;
        });
    }

    /** 처리한 건수. 실패하면 0 */
    protected final int count(String name, Supplier<Integer> work) {
        try {
            Integer n = work.get();
            return n == null ? 0 : n;
        } catch (RuntimeException e) {
            log.error("{} 실패", name, e);
            return 0;
        }
    }
}

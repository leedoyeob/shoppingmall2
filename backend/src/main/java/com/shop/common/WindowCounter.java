package com.shop.common;

import java.time.Duration;
import java.util.concurrent.ConcurrentHashMap;

/**
 * 키별로 "정해진 시간 안에 몇 번" 셈 (메모리, 서버 한 대 기준).
 * 고정 구간 방식: 키의 첫 요청부터 window 동안 셈 → 지나면 0부터 다시.
 * 요청 횟수 제한(RateLimitFilter) · 없는 아이디 로그인 실패 세기(LoginService·AdminAuthService)에 씀.
 * 서버를 여러 대로 늘리면 Redis 같은 공용 저장소로 바꿔야 함 (docs/security.md).
 */
public class WindowCounter {

    private record Slot(long startMillis, int count) {}

    private static final int CLEAN_OVER = 100_000;

    private final ConcurrentHashMap<String, Slot> slots = new ConcurrentHashMap<>();
    private final long windowMillis;

    public WindowCounter(Duration window) {
        this.windowMillis = window.toMillis();
    }

    /** 한 번 더하고 이번 구간의 횟수를 돌려줌 */
    public int hit(String key, long nowMillis) {
        if (slots.size() > CLEAN_OVER) clean(nowMillis);
        return slots.compute(key, (k, s) -> s == null || nowMillis - s.startMillis() >= windowMillis
                ? new Slot(nowMillis, 1) : new Slot(s.startMillis(), s.count() + 1)).count();
    }

    /** 더하지 않고 지금 횟수만 (구간이 지났으면 0) */
    public int peek(String key, long nowMillis) {
        Slot s = slots.get(key);
        return s == null || nowMillis - s.startMillis() >= windowMillis ? 0 : s.count();
    }

    /** 이번 구간이 끝날 때까지 남은 초 (최소 1) */
    public long secondsLeft(String key, long nowMillis) {
        Slot s = slots.get(key);
        if (s == null) return 1;
        return Math.max(1, (s.startMillis() + windowMillis - nowMillis + 999) / 1000);
    }

    public void reset(String key) {
        slots.remove(key);
    }

    private void clean(long nowMillis) {
        slots.entrySet().removeIf(e -> nowMillis - e.getValue().startMillis() >= windowMillis);
    }
}

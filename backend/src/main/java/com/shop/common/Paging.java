package com.shop.common;

/**
 * 목록 쪽 번호. 손님이 주소에 적은 값을 그대로 (쪽-1)*개수로 계산하면 큰 수에서 int가 넘쳐 음수 OFFSET이 되고 SQL 오류(500)가 남
 * → 1~100,000쪽으로 맞춘 뒤 계산 (한 쪽 최대 1,000개여도 넘치지 않음)
 */
public final class Paging {
    private static final int MAX_PAGE = 100_000;

    private Paging() {
    }

    /** 1부터 세는 쪽 번호 */
    public static int no(int page) {
        return Math.clamp(page, 1, MAX_PAGE);
    }

    /** 0부터 세는 쪽 번호 (후기·상품문의) */
    public static int fromZero(int page) {
        return Math.clamp(page, 0, MAX_PAGE);
    }

    /** 1부터 세는 쪽의 시작 위치 */
    public static int offset(int page, int size) {
        return (no(page) - 1) * size;
    }
}

package com.shop.common;

/**
 * 고객에게 알려 줄 재고 (2026-12-24): 정확한 재고 수는 관리자만 봄.
 * 고객에게는 얼마 안 남았을 때(10개 이하)만 수를 알려 줌 — 상품 상세의 '품절 임박'과 같은 기준.
 */
public final class StockNotice {

    static final int SHOW_MAX = 10;

    private StockNotice() {
    }

    /** 화면에 보낼 남은 수량 (많으면 null) */
    public static Integer left(Integer stockQty) {
        return stockQty == null || stockQty > SHOW_MAX ? null : stockQty;
    }

    /** 고른 수량보다 재고가 적을 때의 안내 문장 */
    public static String shortMessage(int stockQty) {
        return left(stockQty) == null ? "고른 수량만큼 재고가 없습니다. 수량을 줄여 주세요." : "재고가 " + stockQty + "개 남았습니다.";
    }
}

package com.shop.product;

import org.junit.jupiter.api.Test;

import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

import static org.junit.jupiter.api.Assertions.assertEquals;

/** 첫 화면: 구역끼리 같은 상품·같은 사진이 겹치지 않게 고르기 */
class HomeServiceTest {

    private static ProductSummary p(long id, String img) {
        return new ProductSummary(id, "상품" + id, null, 1000L, 1000L, 0, "판매중", false, 1, "N", 0, null, img, null, null, false, null);
    }

    private static List<Long> ids(List<ProductSummary> l) {
        return l.stream().map(ProductSummary::productId).toList();
    }

    @Test
    void 쓴_상품과_쓴_사진은_건너뜀() {
        HomeService.Used u = new HomeService.Used();
        u.add(p(1, "a"));
        assertEquals(List.of(3L, 4L), ids(u.pick(List.of(p(1, "a"), p(2, "a"), p(3, "b"), p(4, "c"), p(5, "d")), 2)));
        assertEquals(List.of(5L), ids(u.pick(List.of(p(3, "b"), p(5, "d")), 1)));
    }

    @Test
    void 자르기만_다른_사진도_같은_사진() {
        HomeService.Used u = new HomeService.Used();
        u.add(p(1, "https://img/a?w=800&crop=top"));
        assertEquals(List.of(3L), ids(u.pick(List.of(p(2, "https://img/a?w=800&crop=left"), p(3, "https://img/b?w=800")), 1)));
    }

    @Test
    void 고른_상품이_있으면_그것_없으면_인기_상품() {
        HomeService.Used u = new HomeService.Used();
        Map<String, ProductSummary> to = new LinkedHashMap<>();
        HomeService.feature(to, "a", "heroOuter", List.of(p(1, "a"), p(1025, "b")), u);
        HomeService.feature(to, "b", "heroShoes", List.of(p(1025, "b"), p(2, "c")), u);
        HomeService.feature(to, "c", "heroSale", List.of(), u);
        assertEquals(1025L, to.get("a").productId());
        assertEquals(2L, to.get("b").productId());
        assertEquals(2, to.size());
    }

    @Test
    void 모자라면_사진이_겹쳐도_다른_상품으로_채움() {
        HomeService.Used u = new HomeService.Used();
        u.add(p(1, "a"));
        assertEquals(List.of(3L, 2L), ids(u.pick(List.of(p(1, "a"), p(2, "a"), p(3, "b")), 2)));
    }

    @Test
    void 상품이_적어도_비지_않고_한_구역_안에서는_안_겹침() {
        HomeService.Used u = new HomeService.Used();
        u.add(p(1, null));
        assertEquals(List.of(1L), ids(u.pick(List.of(p(1, null)), 3)));
        assertEquals(List.of(), u.pick(List.of(), 2));
    }
}

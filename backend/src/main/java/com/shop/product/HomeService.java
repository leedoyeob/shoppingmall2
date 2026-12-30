package com.shop.product;

import com.shop.review.ReviewMapper;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Service;

import java.util.ArrayList;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;

/**
 * 첫 화면 자료 (2026-12-30). 같은 상품·같은 사진이 여러 구역에 되풀이되지 않게, 위 구역에서 쓴 것은 아래 구역에서 건너뜀.
 * 베스트만은 실제 판매 순위 그대로 (순위 숫자가 붙으므로 건너뛰지 않음).
 */
@Service
@RequiredArgsConstructor
public class HomeService {

    private static final int ROW = 8;
    private static final int POOL = 48;       // 겹치는 것을 빼고도 한 구역을 채울 만큼
    private static final int REVIEWS = 10;

    private final ProductMapper products;
    private final ReviewMapper reviews;

    /**
     * 큰 화면에 어울리는 사진을 눈으로 고른 상품 (2026-12-30, 상품 이름과 사진이 맞는 것만).
     * 팔지 않게 되면 그 소분류의 인기 상품으로 저절로 바뀜.
     */
    private static final Map<String, Long> PICKED = Map.of(
            "heroOuter", 1025L, "heroShoes", 1173L, "heroSale", 1029L,
            "lookCoat", 1022L, "lookKnit", 1087L, "lookShoes", 1181L);

    /** hero: outer·shoes·sale 배너 / look: 스크롤 룩북 coat·knit·shoes (상품이 없는 칸은 빠짐) / tiles: 대분류ID → 사진 / categoryBest: 대분류 메뉴 순서 */
    public record Home(List<ProductSummary> best, List<ProductSummary> newArrivals, List<ProductSummary> sale,
                       Map<Long, List<ProductSummary>> categoryBest, Map<String, ProductSummary> hero,
                       Map<String, ProductSummary> look, Map<Long, String> tiles, int maxSale, List<ReviewMapper.HomeReview> reviews) {
    }

    public Home home() {
        List<ProductSummary> best = products.findForSale(null, "best", ROW, null);
        List<ProductSummary> newPool = products.findForSale(null, "new", POOL, null);
        List<ProductSummary> salePool = products.findForSale(null, "sale", null, null).stream().filter(p -> p.discountRate() > 0).toList();
        Map<Category, List<ProductSummary>> pools = new LinkedHashMap<>();
        List<Category> categories = products.findCategories();
        for (Category c : categories) {
            if (c.depth() != 1) continue;
            List<ProductSummary> pool = products.findForSale(c.categoryId(), "best", POOL, null);
            if (!pool.isEmpty()) pools.put(c, pool);
        }

        Used used = new Used();
        best.forEach(used::add);

        List<ProductSummary> coats = ofCode(categories, "OUTER-CT");
        List<ProductSummary> dressShoes = ofCode(categories, "SHOES-DR");
        Map<String, ProductSummary> hero = new LinkedHashMap<>();
        Map<String, ProductSummary> look = new LinkedHashMap<>();
        feature(hero, "outer", "heroOuter", ofCode(categories, "OUTER-PD"), used);
        feature(hero, "shoes", "heroShoes", dressShoes, used);
        feature(hero, "sale", "heroSale", salePool, used);
        feature(look, "coat", "lookCoat", coats, used);
        feature(look, "knit", "lookKnit", ofCode(categories, "TOP-KN"), used);
        feature(look, "shoes", "lookShoes", dressShoes, used);

        Map<Long, String> tiles = new LinkedHashMap<>();
        pools.forEach((c, pool) -> {
            String url = used.pick(pool, 1).getFirst().mainImageUrl();
            if (url != null) tiles.put(c.categoryId(), url);
        });
        Map<Long, List<ProductSummary>> categoryBest = new LinkedHashMap<>();
        pools.forEach((c, pool) -> categoryBest.put(c.categoryId(), used.pick(pool, ROW)));

        List<ProductSummary> newArrivals = used.pick(newPool, ROW);
        List<ProductSummary> sale = used.pick(salePool, ROW);
        int maxSale = salePool.stream().mapToInt(ProductSummary::discountRate).max().orElse(0);
        return new Home(best, newArrivals, sale, categoryBest, hero, look, tiles, maxSale, reviews.findForHome(REVIEWS));
    }

    private List<ProductSummary> ofCode(List<Category> categories, String code) {
        return categories.stream().filter(c -> code.equals(c.categoryCode())).findFirst()
                .map(c -> products.findForSale(c.categoryId(), "best", null, null)).orElse(List.of());
    }

    /** 고른 상품이 후보에 있고 살 수 있으면 그것, 아니면 아직 안 보여 준 인기 상품 */
    static void feature(Map<String, ProductSummary> to, String key, String pickedKey, List<ProductSummary> pool, Used used) {
        pool.stream().filter(p -> p.productId().equals(PICKED.get(pickedKey)) && !p.soldOut()).findFirst()
                .or(() -> used.pick(pool, 1).stream().findFirst())
                .ifPresent(p -> {
                    used.add(p);
                    to.put(key, p);
                });
    }

    /** 이미 보여 준 상품·사진 */
    static final class Used {
        private final Set<Long> ids = new HashSet<>();
        private final Set<String> images = new HashSet<>();

        void add(ProductSummary p) {
            ids.add(p.productId());
            if (p.mainImageUrl() != null) images.add(photo(p.mainImageUrl()));
        }

        /** 같은 사진을 자르기·크기만 바꿔 쓴 것도 같은 사진으로 봄 (주소의 ? 뒤를 뗌) */
        private static String photo(String url) {
            int q = url.indexOf('?');
            return q < 0 ? url : url.substring(0, q);
        }

        /** 순서를 지키며 n개: 상품도 사진도 처음인 것 → 모자라면 상품만 처음인 것 → 그래도 모자라면 아무거나 (상품이 적어도 구역이 비지 않게) */
        List<ProductSummary> pick(List<ProductSummary> pool, int n) {
            List<ProductSummary> out = new ArrayList<>();
            for (int pass = 0; pass < 3 && out.size() < n; pass++) {
                for (ProductSummary p : pool) {
                    if (out.size() == n) break;
                    if (out.contains(p)) continue;
                    if (pass < 2 && ids.contains(p.productId())) continue;
                    if (pass == 0 && p.mainImageUrl() != null && images.contains(photo(p.mainImageUrl()))) continue;
                    out.add(p);
                    add(p);
                }
            }
            return out;
        }
    }
}

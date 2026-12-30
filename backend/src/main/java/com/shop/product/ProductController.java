package com.shop.product;

import com.shop.common.NotFoundException;
import lombok.RequiredArgsConstructor;
import org.springframework.web.bind.annotation.*;

import java.util.Arrays;
import java.util.List;
import java.util.Map;
import java.util.Set;

@RestController
@RequestMapping("/api")
@RequiredArgsConstructor
public class ProductController {

    private static final Set<String> SORTS = Set.of("new", "best", "price_asc", "price_desc", "review", "sale");

    private final ProductMapper products;
    private final HomeService home;

    /** 첫 화면: 배너 · 카테고리 사진 · 베스트 · 카테고리별 인기 · 새 상품 · 할인 상품 · 최근 후기 */
    @GetMapping("/home")
    public HomeService.Home home() {
        return home.home();
    }

    /** 배송·반품 안내 (화면 위 띠·아래쪽 고객 안내) */
    @GetMapping("/shipping-policy")
    public ProductDetail.Shipping shippingPolicy() {
        return products.findShipping();
    }

    @GetMapping("/categories")
    public List<Category> categories() {
        return products.findCategories();
    }

    /** 상품 목록·검색: q는 빈칸으로 나눈 낱말 (최대 5개, 낱말마다 30자) */
    @GetMapping("/products")
    public List<ProductSummary> list(@RequestParam(required = false) Long categoryId,
                                     @RequestParam(defaultValue = "new") String sort,
                                     @RequestParam(required = false) String q) {
        List<String> words = q == null ? List.of()
                : Arrays.stream(q.trim().split("\\s+")).filter(w -> !w.isEmpty())
                        .map(w -> w.length() > 30 ? w.substring(0, 30) : w).limit(5).toList();
        return products.findForSale(categoryId, SORTS.contains(sort) ? sort : "new", null, words.isEmpty() ? null : words);
    }

    @GetMapping("/products/{productId}")
    public ProductDetail detail(@PathVariable long productId) {
        ProductDetail.Product p = products.findDetail(productId);
        if (p == null) throw new NotFoundException("판매하지 않는 상품입니다.");
        return new ProductDetail(p, products.findImages(productId), products.findOptions(productId),
                products.findSizeSpecs(productId),
                products.findRelated(productId, "코디상품"), products.findRelated(productId, "비슷한상품"),
                products.findShipping(), products.findPromotions(productId));
    }

    /** 서버·DB가 살아 있는지 (DB 표 수까지) */
    @GetMapping("/health")
    public Map<String, Object> health() {
        return Map.of("status", "ok", "dbTables", products.countTables());
    }
}

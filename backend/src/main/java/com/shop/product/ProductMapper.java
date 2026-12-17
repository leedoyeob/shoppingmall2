package com.shop.product;

import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Param;

import java.util.List;

@Mapper
public interface ProductMapper {

    /**
     * 고객 목록: 판매 상품(비매품 제외) 중 판매중·품절.
     * categoryId가 있으면 그 카테고리와 하위 카테고리. words가 있으면 낱말마다 이름·설명·카테고리에 들어 있는 것만.
     * sort = new / best / price_asc / price_desc / review / sale
     */
    List<ProductSummary> findForSale(@Param("categoryId") Long categoryId, @Param("sort") String sort,
                                     @Param("limit") Integer limit, @Param("words") List<String> words);

    /** 연관 상품 (type = 코디상품 / 비슷한상품) */
    List<ProductSummary> findRelated(@Param("productId") long productId, @Param("type") String type);

    // ── 찜 (관심상품 INTEREST_TYPE = '찜')

    List<ProductSummary> findWishes(@Param("memberId") long memberId);

    List<Long> findWishIds(@Param("memberId") long memberId);

    int countWishes(@Param("memberId") long memberId);

    /** 보이는 상품일 때만 넣음 (0행 = 없는 상품이거나 이미 찜함) */
    int insertWish(@Param("memberId") long memberId, @Param("productId") long productId, @Param("by") String by);

    int deleteWish(@Param("memberId") long memberId, @Param("productId") long productId);

    List<ProductDetail.SizeSpec> findSizeSpecs(long productId);

    List<Category> findCategories();

    ProductDetail.Product findDetail(long productId);

    List<ProductDetail.Promo> findPromotions(@Param("productId") long productId);

    List<ProductDetail.Image> findImages(long productId);

    List<ProductDetail.Option> findOptions(long productId);

    ProductDetail.Shipping findShipping();

    /** DB 연결 확인용: 표 수 */
    int countTables();
}

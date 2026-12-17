package com.shop.product;

/** 카테고리 (사용 중인 것만). parentCategoryId가 null이면 1단계 */
public record Category(Long categoryId, Long parentCategoryId, Integer depth, String categoryCode, String categoryName) {
}

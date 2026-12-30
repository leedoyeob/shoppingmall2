package com.shop.admin.product;

import jakarta.validation.Valid;
import jakarta.validation.constraints.*;

import java.util.List;

/** 상품 등록·고치기 입력. 등록 때만 상품코드·옵션을 받음 (코드는 바꾸지 않음) */
public record ProductForm(
        @Pattern(regexp = "[A-Z]{2}[0-9]{3,6}", message = "상품코드는 영문 대문자 2자 + 숫자 3~6자입니다 (예 TS002).") String productCode,
        @NotNull(message = "카테고리를 골라 주세요.") Long categoryId,
        @NotBlank(message = "판매구분을 골라 주세요.") @Pattern(regexp = "판매|비매품", message = "판매구분은 판매·비매품입니다.") String saleType,
        @NotBlank(message = "상품명을 입력해 주세요.") @Size(max = 200, message = "상품명은 200자까지입니다.") String productName,
        @Size(max = 200, message = "한줄설명은 200자까지입니다.") String summary,
        @NotBlank(message = "성별을 골라 주세요.") @Pattern(regexp = "남성|여성|공용", message = "성별은 남성·여성·공용입니다.") String gender,
        @Pattern(regexp = "|[0-9]{2}(SS|FW)", message = "시즌은 26FW처럼 입력해 주세요.") String seasonCode,
        @Size(max = 4000, message = "상세설명은 4,000자까지입니다.") String productDesc,
        @NotNull(message = "정가를 입력해 주세요.") @PositiveOrZero(message = "정가를 확인해 주세요.") @Max(value = 100_000_000, message = "정가를 확인해 주세요.") Long originalPrice,
        @NotNull(message = "판매가를 입력해 주세요.") @PositiveOrZero(message = "판매가를 확인해 주세요.") Long salePrice,
        @Size(max = 200, message = "가격을 바꾼 이유는 200자까지입니다.") String priceReason,
        boolean freeShipping,
        @NotBlank(message = "소재를 입력해 주세요.") @Size(max = 200) String material,
        @NotBlank(message = "제조국을 입력해 주세요.") @Size(max = 50) String madeIn,
        @NotBlank(message = "제조사를 입력해 주세요.") @Size(max = 100) String manufacturer,
        @NotBlank(message = "제조연월을 입력해 주세요.") @Pattern(regexp = "[0-9]{4}-(0[1-9]|1[0-2])", message = "제조연월은 2026-09처럼 입력해 주세요.") String madeYm,
        @NotBlank(message = "세탁방법을 입력해 주세요.") @Size(max = 1000) String careInstruction,
        @NotBlank(message = "품질보증기준을 입력해 주세요.") @Size(max = 500) String qualityGuarantee,
        @NotBlank(message = "A/S 책임자·전화번호를 입력해 주세요.") @Size(max = 20, message = "A/S 연락처는 20자까지입니다.") String asPhone,
        @Positive(message = "모델 키를 확인해 주세요.") Integer modelHeight,
        @Positive(message = "모델 몸무게를 확인해 주세요.") Integer modelWeight,
        @Size(max = 10) String modelTopSize,
        @Size(max = 10) String modelBottomSize,
        @Positive(message = "모델 신발 사이즈를 확인해 주세요.") Integer modelShoeSize,
        @Size(max = 30) String modelWearSize,
        List<@NotNull(message = "빈 항목이 있습니다.") @Valid OptionForm> options) {

    /** 빈 글은 null로, 앞뒤 공백 없앰 */
    ProductForm clean() {
        return new ProductForm(t(productCode), categoryId, saleType, productName.trim(), t(summary), gender, t(seasonCode), t(productDesc),
                originalPrice, salePrice, t(priceReason), freeShipping, material.trim(), madeIn.trim(), manufacturer.trim(), madeYm,
                careInstruction.trim(), qualityGuarantee.trim(), asPhone.trim(), modelHeight, modelWeight, t(modelTopSize),
                t(modelBottomSize), modelShoeSize, t(modelWearSize), options == null ? List.of() : options.stream()
                .map(o -> new OptionForm(o.optionCode().trim(), o.colorName().trim(), o.sizeName().trim(), o.addPrice(), o.purchaseCost(), o.safetyStock()))
                .toList());
    }

    private static String t(String s) {
        return s == null || s.isBlank() ? null : s.trim();
    }

    /** 옵션 하나 (등록 때·옵션 추가 때). 재고는 0으로 시작 → 입고로 늘림 */
    public record OptionForm(
            @NotBlank(message = "옵션코드를 입력해 주세요.") @Pattern(regexp = "[A-Z0-9]+(-[A-Z0-9]+)*", message = "옵션코드는 TS002-BK-M처럼 영문 대문자·숫자·-입니다.") @Size(max = 30) String optionCode,
            @NotBlank(message = "색상을 입력해 주세요.") @Size(max = 30, message = "색상은 30자까지입니다.") String colorName,
            @NotBlank(message = "사이즈를 입력해 주세요.") @Size(max = 10, message = "사이즈는 10자까지입니다.") String sizeName,
            @PositiveOrZero(message = "옵션 추가금을 확인해 주세요.") long addPrice,
            @PositiveOrZero(message = "원가를 확인해 주세요.") long purchaseCost,
            @PositiveOrZero(message = "안전재고를 확인해 주세요.") int safetyStock) {
    }
}

package com.shop.member;

/** 가입 화면 약관 한 개 */
public record SignupTerms(Long termsId, String termsType, Integer termsVersion, String requiredYn, String termsContent) {
    public boolean required() {
        return "Y".equals(requiredYn);
    }
}

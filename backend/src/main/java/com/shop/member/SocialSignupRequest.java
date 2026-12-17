package com.shop.member;

import jakarta.validation.constraints.*;

import java.time.LocalDate;
import java.util.List;

/** 소셜 가입 입력 (아이디·비밀번호 없음). 휴대폰은 먼저 인증 (PhoneVerification) */
public record SocialSignupRequest(
        @NotBlank(message = "이름을 입력해 주세요.") @Size(max = 50, message = "이름은 50자까지입니다.")
        String memberName,

        @NotBlank(message = "휴대폰 번호를 입력해 주세요.")
        String memberPhone,

        @Email(message = "이메일 형식을 확인해 주세요.") @Size(max = 100, message = "이메일은 100자까지입니다.")
        String memberEmail,

        @Past(message = "생년월일을 확인해 주세요.")
        LocalDate birthDate,

        @Pattern(regexp = "남|여", message = "성별은 남·여 중에서 골라 주세요.")
        String gender,

        @NotNull(message = "약관 동의 목록이 없습니다.")
        List<Long> agreedTermsIds) {
}

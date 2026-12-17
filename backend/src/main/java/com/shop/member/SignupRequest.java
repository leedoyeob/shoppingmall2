package com.shop.member;

import jakarta.validation.constraints.Email;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Past;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;

import java.time.LocalDate;
import java.util.List;

/** 회원가입 입력. 휴대폰은 먼저 인증해야 함 (PhoneVerification) */
public record SignupRequest(
        @NotBlank(message = "아이디를 입력해 주세요.")
        @Pattern(regexp = "[a-z][a-z0-9]{3,19}", message = "아이디는 영문 소문자로 시작하는 4~20자 영문 소문자·숫자입니다.")
        String loginId,

        @NotBlank(message = "비밀번호를 입력해 주세요.")
        @Size(min = 8, max = 64, message = "비밀번호는 8~64자입니다.")
        @Pattern(regexp = "(?=.*[A-Za-z])(?=.*\\d).*", message = "비밀번호에 영문과 숫자를 모두 넣어 주세요.")
        String password,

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

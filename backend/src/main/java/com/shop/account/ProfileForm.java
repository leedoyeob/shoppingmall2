package com.shop.account;

import jakarta.validation.constraints.Email;
import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Past;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;

import java.time.LocalDate;

/** 내 정보 고치기 (휴대폰·비밀번호는 따로). 비운 칸은 지움 */
public record ProfileForm(
        @NotBlank(message = "이름을 입력해 주세요.") @Size(max = 50, message = "이름은 50자까지입니다.")
        String memberName,

        @Email(message = "이메일 형식을 확인해 주세요.") @Size(max = 100, message = "이메일은 100자까지입니다.")
        String memberEmail,

        @Past(message = "생년월일을 확인해 주세요.")
        LocalDate birthDate,

        @Pattern(regexp = "(남|여)?", message = "성별은 남·여 중에서 골라 주세요.")
        String gender,

        @Pattern(regexp = "\\s*|[가-힣A-Za-z0-9_]{2,20}", message = "닉네임은 한글·영문·숫자·_ 2~20자입니다.")
        String nickname,

        @Min(value = 100, message = "키는 100~230cm로 입력해 주세요.") @Max(value = 230, message = "키는 100~230cm로 입력해 주세요.")
        Integer height,

        @Min(value = 20, message = "몸무게는 20~200kg으로 입력해 주세요.") @Max(value = 200, message = "몸무게는 20~200kg으로 입력해 주세요.")
        Integer weight,

        @Min(value = 200, message = "신발 사이즈는 200~320mm로 입력해 주세요.") @Max(value = 320, message = "신발 사이즈는 200~320mm로 입력해 주세요.")
        Integer shoeSize) {

    /** 빈 글은 null로, 앞뒤 공백 없앰 */
    ProfileForm clean() {
        return new ProfileForm(memberName.trim(), blank(memberEmail), birthDate, blank(gender), blank(nickname), height, weight, shoeSize);
    }

    private static String blank(String s) {
        return s == null || s.isBlank() ? null : s.trim();
    }
}

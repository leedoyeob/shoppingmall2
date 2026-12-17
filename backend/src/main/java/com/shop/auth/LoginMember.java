package com.shop.auth;

import java.io.Serializable;
import java.time.LocalDateTime;
import java.util.Objects;

/**
 * 로그인한 회원 (세션에 저장되는 값, 최소한만).
 * stamp = 로그인할 때의 비밀번호바꾼일시. 다른 곳에서 비밀번호를 바꾸면 DB 값과 달라져 이 세션은 끊김 (MemberSessionGuard)
 */
public record LoginMember(long memberId, String loginId, String memberName, String stamp) implements Serializable {

    /** 만든사람·고친사람 칸에 넣을 값 (소셜 가입 회원은 아이디가 없음) */
    public String by() {
        return loginId != null ? loginId : "member:" + memberId;
    }

    public static String stampOf(LocalDateTime passwordChangedAt) {
        return Objects.toString(passwordChangedAt, "-");
    }
}

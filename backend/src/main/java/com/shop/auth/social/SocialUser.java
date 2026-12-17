package com.shop.auth.social;

import java.io.Serializable;

/** 업체가 알려 준 사용자 (가입 전까지 세션에 잠깐 둠) */
public record SocialUser(String providerUserId, String email, Boolean emailVerified, String nickname, String naverAgeRange) implements Serializable {
}

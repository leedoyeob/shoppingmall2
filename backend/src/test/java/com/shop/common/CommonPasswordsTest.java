package com.shop.common;

import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;

import static org.assertj.core.api.Assertions.assertThat;

class CommonPasswordsTest {

    @ParameterizedTest
    @ValueSource(strings = {"password1", "PassWord1", "abcd1234", "qwer1234", "1q2w3e4r", "password123!", "!!admin1234!", "aaaaaaa1", "a1a1a1a1"})
    void weak(String p) {
        assertThat(CommonPasswords.weak(p, null)).isTrue();
    }

    @ParameterizedTest
    @ValueSource(strings = {"shop-test-77", "Temp-pass-1234", "maple7river", "바다거북이2마리a"})
    void fine(String p) {
        assertThat(CommonPasswords.weak(p, "hong2026")).isFalse();
    }

    @Test
    void containsLoginId() {
        assertThat(CommonPasswords.weak("my-Hong2026-pw", "hong2026")).isTrue();
        assertThat(CommonPasswords.weak("my-Hong2026-pw", null)).isFalse();
    }
}

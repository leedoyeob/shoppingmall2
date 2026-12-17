package com.shop.common;

import org.junit.jupiter.api.Test;

import java.nio.charset.StandardCharsets;
import java.time.Instant;

import static org.assertj.core.api.Assertions.assertThat;

class TotpTest {

    /** RFC 6238 부록 B (SHA1, 키 "12345678901234567890") 8자리 값의 끝 6자리 */
    private static final String RFC_SECRET = Totp.base32("12345678901234567890".getBytes(StandardCharsets.US_ASCII));

    @Test
    void rfc6238Vectors() {
        assertThat(Totp.code(RFC_SECRET, 59L / 30)).isEqualTo("287082");          // 94287082
        assertThat(Totp.code(RFC_SECRET, 1111111109L / 30)).isEqualTo("081804");  // 07081804
        assertThat(Totp.code(RFC_SECRET, 1234567890L / 30)).isEqualTo("005924");  // 89005924
        assertThat(Totp.code(RFC_SECRET, 2000000000L / 30)).isEqualTo("279037");  // 69279037
    }

    @Test
    void base32RoundTrip() {
        String s = Totp.newSecret();
        assertThat(s).hasSize(32).matches("[A-Z2-7]+");
        assertThat(Totp.base32(Totp.unbase32(s))).isEqualTo(s);
    }

    @Test
    void acceptsWindowAndRejectsReplay() {
        Instant now = Instant.ofEpochSecond(1_800_000_000L);
        long step = Totp.stepOf(now);
        String s = Totp.newSecret();
        assertThat(Totp.accept(s, Totp.code(s, step), null, now)).isEqualTo(step);
        assertThat(Totp.accept(s, Totp.code(s, step - 1), null, now)).isEqualTo(step - 1);    // 30초 늦은 휴대폰 시계
        assertThat(Totp.accept(s, Totp.code(s, step + 1), null, now)).isEqualTo(step + 1);
        assertThat(Totp.accept(s, Totp.code(s, step - 2), null, now)).isEqualTo(-1);          // 너무 오래됨
        // 이미 쓴 구간(마지막 = step)과 그 앞 번호는 다시 받지 않음
        assertThat(Totp.accept(s, Totp.code(s, step), step, now)).isEqualTo(-1);
        assertThat(Totp.accept(s, Totp.code(s, step - 1), step, now)).isEqualTo(-1);
        assertThat(Totp.accept(s, Totp.code(s, step + 1), step, now)).isEqualTo(step + 1);
        assertThat(Totp.accept(s, "12345", null, now)).isEqualTo(-1);
        assertThat(Totp.accept(s, "abcdef", null, now)).isEqualTo(-1);
    }

    @Test
    void uriForAuthenticatorApps() {
        assertThat(Totp.uri("포트폴리오 관리자", "admin02", "ABC"))
                .startsWith("otpauth://totp/%ED%8F%AC%ED%8A%B8%ED%8F%B4%EB%A6%AC%EC%98%A4%20%EA%B4%80%EB%A6%AC%EC%9E%90:admin02?secret=ABC&issuer=");
    }
}

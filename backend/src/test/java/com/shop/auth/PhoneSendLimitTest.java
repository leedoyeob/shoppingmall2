package com.shop.auth;

import com.shop.common.AppException;
import com.shop.config.ShopProperties;
import org.junit.jupiter.api.Test;

import java.time.LocalDateTime;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatCode;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

/** 인증번호 보내기 제한: 같은 번호로 30초 안에 다시 · 1시간에 6번째는 막음, 다른 번호는 따로 셈 */
class PhoneSendLimitTest {

    private final ShopProperties props = new ShopProperties(null, new ShopProperties.Phone(3, 5, 30, false, 30, 5),
            null, null, null, null, null, null, null, null, null);
    private final PhoneVerification pv = new PhoneVerification((phone, text) -> { }, props);
    private final LocalDateTime t0 = LocalDateTime.of(2026, 12, 21, 10, 0);

    private String code(Runnable r) {
        try { r.run(); return "ok"; } catch (AppException e) { return e.code(); }
    }

    @Test
    void tooSoon() {
        pv.allowSend("01011112222", t0);
        assertThatThrownBy(() -> pv.allowSend("01011112222", t0.plusSeconds(10)))
                .isInstanceOf(AppException.class).hasMessageContaining("20초 뒤");
        assertThatCode(() -> pv.allowSend("01011112222", t0.plusSeconds(31))).doesNotThrowAnyException();
    }

    @Test
    void perHour() {
        for (int i = 0; i < 5; i++) pv.allowSend("01033334444", t0.plusMinutes(i));
        assertThat(code(() -> pv.allowSend("01033334444", t0.plusMinutes(10)))).isEqualTo("PHONE_SEND_LIMIT");
        // 1시간이 지나 처음 보낸 것이 빠지면 다시 됨
        assertThat(code(() -> pv.allowSend("01033334444", t0.plusMinutes(61)))).isEqualTo("ok");
    }

    @Test
    void otherNumberSeparate() {
        pv.allowSend("01055556666", t0);
        assertThat(code(() -> pv.allowSend("01077778888", t0.plusSeconds(1)))).isEqualTo("ok");
    }
}

package com.shop.ops;

import com.shop.common.FieldCrypto;
import org.junit.jupiter.api.Test;

import java.io.ByteArrayOutputStream;
import java.io.PrintStream;
import java.nio.charset.StandardCharsets;
import java.util.Map;

import static org.junit.jupiter.api.Assertions.*;

/** 키 교체 도구: DB에 붙기 전 확인 (DB까지는 KeyRotationDbTest) */
class KeyRotationTest {

    static final String K1 = "MDEyMzQ1Njc4OWFiY2RlZjAxMjM0NTY3ODlhYmNkZWY=";
    static final String K2 = "ZmVkY2JhOTg3NjU0MzIxMGZlZGNiYTk4NzY1NDMyMTA=";

    private final ByteArrayOutputStream out = new ByteArrayOutputStream();

    private int run(Map<String, String> env, String... args) {
        return KeyRotation.main(args, env, new PrintStream(out, true, StandardCharsets.UTF_8));
    }

    @Test
    void onlyItsOwnCommands() {
        assertTrue(KeyRotation.handles(new String[]{"rotate-key"}));
        assertTrue(KeyRotation.handles(new String[]{"check-key"}));
        assertFalse(KeyRotation.handles(new String[]{}));
        assertFalse(KeyRotation.handles(new String[]{"--server.port=8081"}));
    }

    @Test
    void badSettingsStopBeforeDb() {
        assertEquals(KeyRotation.USAGE, run(Map.of("SHOP_CRYPTO_KEY", K1), "rotate-key"));
        assertEquals(KeyRotation.USAGE, run(Map.of("SHOP_CRYPTO_KEY", K1, "SHOP_CRYPTO_KEY_NEW", K1), "rotate-key"));
        assertEquals(KeyRotation.USAGE, run(Map.of("SHOP_CRYPTO_KEY", K1, "SHOP_CRYPTO_KEY_NEW", "c2hvcnQ="), "rotate-key"));
        assertEquals(KeyRotation.USAGE, run(Map.of("SHOP_CRYPTO_KEY", K1, "SHOP_CRYPTO_KEY_NEW", K2), "rotate-key"));   // DB_URL 없음
        String s = out.toString(StandardCharsets.UTF_8);
        assertFalse(s.contains(K1) || s.contains(K2), "키가 화면에 나오면 안 됨");
    }

    @Test
    void keysDoNotReadEachOther() {
        FieldCrypto a = new FieldCrypto(K1), b = new FieldCrypto(K2);
        assertEquals("010-1234-5678", a.decrypt(a.encrypt("010-1234-5678", "x"), "x"));
        assertNull(b.decrypt(a.encrypt("010-1234-5678", "x"), "x"));
        assertNotEquals(a.phoneHash("010-1234-5678"), b.phoneHash("010-1234-5678"));
    }
}

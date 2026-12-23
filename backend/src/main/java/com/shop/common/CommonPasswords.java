package com.shop.common;

import org.springframework.http.HttpStatus;

import java.io.BufferedReader;
import java.io.IOException;
import java.io.InputStream;
import java.io.InputStreamReader;
import java.io.UncheckedIOException;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.util.Arrays;
import java.util.HexFormat;
import java.util.Locale;

/**
 * 흔한 비밀번호 막기 (2026-12-23, NIST SP 800-63B). 글자 종류 규칙은 password1·abcd1234 같은 것을 못 거름.
 * 유출 목록에서 많이 나온 것 + 아이디가 들어간 것 + 몇 글자만 되풀이한 것. 새로 정할 때만 보고, 로그인은 막지 않음.
 * 목록은 밖에 묻지 않고 파일로 가짐 (앱은 인터넷이 없는 망에 있음). 다시 만들기: tools/common_passwords.mjs
 */
public final class CommonPasswords {
    private static final long[] HASHES = load();

    private CommonPasswords() {
    }

    /** 막아야 하면 PASSWORD_COMMON. loginId는 모르면 null */
    public static void check(String password, String loginId) {
        if (weak(password, loginId)) {
            throw new AppException(HttpStatus.BAD_REQUEST, "PASSWORD_COMMON", "많이 쓰이거나 쉽게 맞힐 수 있는 비밀번호입니다. 다른 비밀번호로 정해 주세요.");
        }
    }

    static boolean weak(String password, String loginId) {
        if (password == null) return false;   // 빈 값·길이는 다른 규칙이 봄
        String p = password.toLowerCase(Locale.ROOT);
        if (loginId != null && loginId.length() >= 4 && p.contains(loginId.toLowerCase(Locale.ROOT))) return true;
        if (p.chars().distinct().count() < 4) return true;
        // password123! 처럼 앞뒤에 기호만 붙인 것도 같은 것으로 봄
        return listed(p) || listed(p.replaceAll("^[^a-z0-9]+|[^a-z0-9]+$", ""));
    }

    private static boolean listed(String p) {
        try {
            byte[] h = MessageDigest.getInstance("SHA-256").digest(p.getBytes(StandardCharsets.UTF_8));
            return Arrays.binarySearch(HASHES, HexFormat.fromHexDigitsToLong(HexFormat.of().formatHex(h, 0, 5))) >= 0;
        } catch (NoSuchAlgorithmException e) {
            throw new IllegalStateException(e);
        }
    }

    private static long[] load() {
        try (InputStream in = CommonPasswords.class.getResourceAsStream("/security/common-passwords.txt")) {
            if (in == null) throw new IllegalStateException("security/common-passwords.txt가 없습니다.");
            return new BufferedReader(new InputStreamReader(in, StandardCharsets.UTF_8)).lines()
                    .filter(l -> !l.isBlank() && !l.startsWith("#")).mapToLong(HexFormat::fromHexDigitsToLong).sorted().toArray();
        } catch (IOException e) {
            throw new UncheckedIOException(e);
        }
    }
}

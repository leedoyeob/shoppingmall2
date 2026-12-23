package com.shop.common;

import javax.crypto.Mac;
import javax.crypto.spec.SecretKeySpec;
import java.nio.ByteBuffer;
import java.security.GeneralSecurityException;
import java.security.SecureRandom;
import java.time.Instant;

/**
 * 인증 앱 6자리 번호 (TOTP, RFC 6238: HMAC-SHA1 · 30초 · 6자리). Google Authenticator·Microsoft Authenticator 등과 같은 계산.
 * 휴대폰 시계가 조금 틀려도 되게 앞뒤 1구간(±30초)까지 받음. 같은 구간 번호를 두 번 받지 않는 것은 부르는 쪽이 마지막 구간을 저장해서 막음.
 */
public final class Totp {

    public static final int PERIOD_SECONDS = 30;
    private static final int DIGITS = 6;
    private static final int WINDOW = 1;
    private static final String B32 = "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567";
    private static final SecureRandom RANDOM = new SecureRandom();

    private Totp() {
    }

    /** 새 비밀 키: 20바이트(160비트, RFC 4226 권장) → Base32 32글자 */
    public static String newSecret() {
        byte[] b = new byte[20];
        RANDOM.nextBytes(b);
        return base32(b);
    }

    public static long stepOf(Instant now) {
        return now.getEpochSecond() / PERIOD_SECONDS;
    }

    /** 이 구간의 6자리 */
    public static String code(String secret, long step) {
        try {
            Mac mac = Mac.getInstance("HmacSHA1");
            mac.init(new SecretKeySpec(unbase32(secret), "HmacSHA1"));
            byte[] h = mac.doFinal(ByteBuffer.allocate(8).putLong(step).array());
            int o = h[h.length - 1] & 0x0f;
            int bin = ((h[o] & 0x7f) << 24) | ((h[o + 1] & 0xff) << 16) | ((h[o + 2] & 0xff) << 8) | (h[o + 3] & 0xff);
            return String.format("%0" + DIGITS + "d", bin % 1_000_000);
        } catch (GeneralSecurityException e) {
            throw new IllegalStateException(e);
        }
    }

    /**
     * 맞는 번호면 그 구간 번호, 아니면 -1. lastStep 이하 구간은 이미 쓴 것으로 보고 받지 않음 (엿본 번호로 다시 들어오기 막기).
     * lastStep이 null이면 처음 쓰는 것.
     */
    public static long accept(String secret, String typed, Long lastStep, Instant now) {
        if (secret == null || typed == null || !typed.matches("\\d{" + DIGITS + "}")) return -1;
        long step = stepOf(now);
        for (long s = step - WINDOW; s <= step + WINDOW; s++) {
            if (lastStep != null && s <= lastStep) continue;
            if (constantEquals(code(secret, s), typed)) return s;
        }
        return -1;
    }

    /** 인증 앱에 넣는 주소 (QR로 보여 줌) */
    public static String uri(String issuer, String account, String secret) {
        String label = enc(issuer) + ":" + enc(account);
        return "otpauth://totp/" + label + "?secret=" + secret + "&issuer=" + enc(issuer) + "&algorithm=SHA1&digits=" + DIGITS + "&period=" + PERIOD_SECONDS;
    }

    private static String enc(String s) {
        return java.net.URLEncoder.encode(s, java.nio.charset.StandardCharsets.UTF_8).replace("+", "%20");
    }

    private static boolean constantEquals(String a, String b) {
        return java.security.MessageDigest.isEqual(a.getBytes(), b.getBytes());
    }

    static String base32(byte[] data) {
        StringBuilder sb = new StringBuilder();
        int buffer = 0, bits = 0;
        for (byte d : data) {
            buffer = (buffer << 8) | (d & 0xff);
            bits += 8;
            while (bits >= 5) {
                sb.append(B32.charAt((buffer >> (bits - 5)) & 31));
                bits -= 5;
            }
        }
        if (bits > 0) sb.append(B32.charAt((buffer << (5 - bits)) & 31));
        return sb.toString();
    }

    static byte[] unbase32(String s) {
        String t = s.replace("=", "").replace(" ", "").toUpperCase();
        ByteBuffer out = ByteBuffer.allocate(t.length() * 5 / 8);
        int buffer = 0, bits = 0;
        for (char c : t.toCharArray()) {
            int v = B32.indexOf(c);
            if (v < 0) throw new IllegalArgumentException("Base32가 아닌 글자: " + c);
            buffer = (buffer << 5) | v;
            bits += 5;
            if (bits >= 8) {
                out.put((byte) ((buffer >> (bits - 8)) & 0xff));
                bits -= 8;
            }
        }
        return out.array();
    }

    /** 복구 코드 한 개: 100비트 무작위, 5글자씩 (ABCDE-…-ABCDE). 헷갈리는 글자(0·1·8·9)가 없는 Base32 */
    public static String newRecoveryCode() {
        String s = newSecret();
        return s.substring(0, 5) + "-" + s.substring(5, 10) + "-" + s.substring(10, 15) + "-" + s.substring(15, 20);
    }

    /** 저장·비교용 해시. 코드가 길고 무작위라 느린 해시가 필요 없고, 암호화 키를 바꿔도 그대로 맞음 */
    public static String recoveryHash(String code) {
        String c = code == null ? "" : code.toUpperCase().replaceAll("[^A-Z2-7]", "");
        try {
            return java.util.HexFormat.of().formatHex(java.security.MessageDigest.getInstance("SHA-256")
                    .digest(("admin-recovery:" + c).getBytes(java.nio.charset.StandardCharsets.UTF_8)));
        } catch (java.security.NoSuchAlgorithmException e) {
            throw new IllegalStateException(e);
        }
    }
}

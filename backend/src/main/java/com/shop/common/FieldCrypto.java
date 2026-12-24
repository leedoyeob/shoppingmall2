package com.shop.common;

import com.shop.config.ShopProperties;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.stereotype.Component;

import javax.crypto.Cipher;
import javax.crypto.Mac;
import javax.crypto.spec.GCMParameterSpec;
import javax.crypto.spec.SecretKeySpec;
import java.nio.charset.StandardCharsets;
import java.security.GeneralSecurityException;
import java.security.SecureRandom;
import java.util.Base64;
import java.util.HexFormat;

/**
 * 주문자 연락처 암호화 (주문.주문자휴대폰암호문·검색값, 2026-12-02 설계).
 * 암호문 = "enc:v2:" + Base64(IV 12바이트 + AES-256-GCM 결과) → 같은 번호도 매번 다른 값.
 * v2 (2026-12-24): 암호문을 그 행에 묶음(CipherBinding을 AAD로) → 다른 행에 복사해 넣으면 안 풀림.
 *   묶이지 않은 옛 v1은 decrypt가 받지 않음 (받으면 옛 암호문을 복사해 넣어 피할 수 있음). 키 교체 도구만 v1을 읽어 v2로 바꿈.
 * 검색값 = HMAC-SHA256(검색용 키, 정규화한 값) 16진수 64자 → 같은 번호는 늘 같은 값이라 관리자 검색에 씀 (DB CHECK ^[0-9a-f]{64}$).
 * 검색용 키는 암호화 키에서 따로 뽑아 두 용도가 같은 키를 쓰지 않게 함.
 */
@Component
public class FieldCrypto {

    private static final String PREFIX = "enc:v2:";
    private static final String OLD_PREFIX = "enc:v1:";
    private final SecretKeySpec aesKey;
    private final SecretKeySpec hmacKey;
    private final SecureRandom random = new SecureRandom();

    @Autowired
    public FieldCrypto(ShopProperties props) {
        this(props.crypto() == null ? null : props.crypto().key());
    }

    /** 키를 직접 (키 교체 도구 com.shop.ops.KeyRotation이 옛 키·새 키 둘을 씀) */
    public FieldCrypto(String b64) {
        if (b64 == null || b64.isBlank()) {
            throw new IllegalStateException("shop.crypto.key (환경 변수 SHOP_CRYPTO_KEY)가 없습니다. Base64 32바이트 키를 넣어 주세요.");
        }
        byte[] key = Base64.getDecoder().decode(b64);
        if (key.length != 32) throw new IllegalStateException("shop.crypto.key는 32바이트여야 합니다 (지금 " + key.length + ")");
        this.aesKey = new SecretKeySpec(key, "AES");
        this.hmacKey = new SecretKeySpec(hmac(new SecretKeySpec(key, "HmacSHA256"), "search-key-v1"), "HmacSHA256");
    }

    /** binding: CipherBinding이 만든 이름표 (어느 표·칸·행의 값인지). 풀 때도 같은 이름표여야 함 */
    public String encrypt(String plain, String binding) {
        if (plain == null) return null;
        try {
            byte[] iv = new byte[12];
            random.nextBytes(iv);
            Cipher c = Cipher.getInstance("AES/GCM/NoPadding");
            c.init(Cipher.ENCRYPT_MODE, aesKey, new GCMParameterSpec(128, iv));
            c.updateAAD(binding.getBytes(StandardCharsets.UTF_8));
            byte[] ct = c.doFinal(plain.getBytes(StandardCharsets.UTF_8));
            byte[] out = new byte[iv.length + ct.length];
            System.arraycopy(iv, 0, out, 0, iv.length);
            System.arraycopy(ct, 0, out, iv.length, ct.length);
            return PREFIX + Base64.getEncoder().encodeToString(out);
        } catch (GeneralSecurityException e) {
            throw new IllegalStateException("암호화 실패", e);
        }
    }

    /** 못 풀면 null: 다른 키, 다른 행에서 옮겨 온 암호문, 고쳐진 암호문, 옛 형식(v1) */
    public String decrypt(String enc, String binding) {
        return enc == null || !enc.startsWith(PREFIX) ? null : open(enc.substring(PREFIX.length()), binding);
    }

    /** 키 교체 도구(KeyRotation)만: 묶이지 않은 옛 v1 암호문. 화면·업무 코드에서 쓰면 안 됨 */
    public String decryptV1(String enc) {
        return enc == null || !enc.startsWith(OLD_PREFIX) ? null : open(enc.substring(OLD_PREFIX.length()), null);
    }

    private String open(String b64, String binding) {
        try {
            byte[] in = Base64.getDecoder().decode(b64);
            Cipher c = Cipher.getInstance("AES/GCM/NoPadding");
            c.init(Cipher.DECRYPT_MODE, aesKey, new GCMParameterSpec(128, in, 0, 12));
            if (binding != null) c.updateAAD(binding.getBytes(StandardCharsets.UTF_8));
            return new String(c.doFinal(in, 12, in.length - 12), StandardCharsets.UTF_8);
        } catch (GeneralSecurityException | IllegalArgumentException e) {
            return null;   // 다른 키로 만든 값(예: 이관 샘플)은 풀지 못함
        }
    }

    /** 휴대폰: 숫자만 남겨서 (010-1234-5678 = 01012345678) */
    public String phoneHash(String phone) {
        return phone == null ? null : HexFormat.of().formatHex(hmac(hmacKey, phone.replaceAll("\\D", "")));
    }

    /** 이메일: 앞뒤 공백 빼고 소문자로 */
    public String emailHash(String email) {
        return email == null ? null : HexFormat.of().formatHex(hmac(hmacKey, email.trim().toLowerCase()));
    }

    /** 계좌: 은행코드 + 숫자만 (같은 번호라도 은행이 다르면 다른 계좌) */
    public String accountHash(String bankCode, String accountNo) {
        return HexFormat.of().formatHex(hmac(hmacKey, "acct:" + bankCode + ":" + accountNo.replaceAll("\\D", "")));
    }

    /** 1원 인증 코드처럼 짧은 값의 해시 (원문을 DB에 남기지 않으려고) */
    public String codeHash(String purpose, String code) {
        return HexFormat.of().formatHex(hmac(hmacKey, purpose + ":" + code));
    }

    private static byte[] hmac(SecretKeySpec key, String value) {
        try {
            Mac mac = Mac.getInstance("HmacSHA256");
            mac.init(key);
            return mac.doFinal(value.getBytes(StandardCharsets.UTF_8));
        } catch (GeneralSecurityException e) {
            throw new IllegalStateException(e);
        }
    }
}

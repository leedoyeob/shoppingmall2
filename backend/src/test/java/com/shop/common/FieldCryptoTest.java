package com.shop.common;

import org.junit.jupiter.api.Test;

import static org.junit.jupiter.api.Assertions.*;

/** 암호문이 그 행에 묶이는지 (2026-12-24) */
class FieldCryptoTest {

    private final FieldCrypto crypto = new FieldCrypto("bG9jYWwtZGV2LW9ubHkta2V5LW5vdC1mb3ItcHJvZCE=");

    @Test
    void sameRowOpens() {
        String b = CipherBinding.refundAccount(7L, "004");
        assertEquals("110123456789", crypto.decrypt(crypto.encrypt("110123456789", b), b));
    }

    @Test
    void copiedToAnotherRowDoesNotOpen() {
        String attacker = crypto.encrypt("999999999999", CipherBinding.refundAccount(8L, "004"));
        assertNull(crypto.decrypt(attacker, CipherBinding.refundAccount(7L, "004")), "남의 환불 건으로 옮김");
        assertNull(crypto.decrypt(attacker, CipherBinding.refundAccount(8L, "088")), "은행만 바꿈");
        assertNull(crypto.decrypt(attacker, CipherBinding.accountVerification(8L, null, null, "004")), "다른 표로 옮김");
        assertNull(crypto.decrypt(attacker.replace("enc:v2:", "enc:v1:"), CipherBinding.refundAccount(8L, "004")), "옛 형식인 척");
        assertNull(crypto.decryptV1(attacker.replace("enc:v2:", "enc:v1:")));
    }

    /** 이관 도구가 DB에서 읽은 글자와 앱이 쓰는 숫자가 같은 이름표를 만들어야 함 */
    @Test
    void numberAndTextGiveSameBinding() {
        assertEquals(CipherBinding.accountVerification(7L, 1L, null, "004"), CipherBinding.accountVerification("7", "1", null, "004"));
        assertEquals(CipherBinding.accountVerification(7L, null, null, "004"), CipherBinding.accountVerification("7", "1", null, "004"), "결제취소가 있으면 회원은 안 봄");
    }
}

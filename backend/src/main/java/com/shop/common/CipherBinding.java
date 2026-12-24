package com.shop.common;

/**
 * 암호문을 "어느 표·칸·행의 값인지"에 묶는 이름표 (AES-GCM의 AAD, 2026-12-24).
 * 이름표가 다르면 풀리지 않음 → DB를 고칠 수 있는 사람이 자기 계좌 암호문을 남의 환불계좌 칸에 복사해도 앱이 받지 않음.
 * 이름표 자체는 비밀이 아니고 저장하지도 않음 (그 행의 다른 칸으로 다시 만듦). 만드는 법을 바꾸면 예전 암호문을 못 풂 → 키 교체 도구(KeyRotation)와 같이 고칠 것.
 */
public final class CipherBinding {

    private CipherBinding() {
    }

    public static String orderPhone(String orderNo) {
        return "ORDERS.ORDERER_PHONE_ENC|" + orderNo;
    }

    public static String orderEmail(String orderNo) {
        return "ORDERS.ORDERER_EMAIL_ENC|" + orderNo;
    }

    /** 계좌 인증 요청: 행 번호는 넣은 뒤에야 정해지므로 그 요청의 주인(결제취소 → 없으면 회원 → 비회원)과 은행에 묶음 */
    public static String accountVerification(Object paymentCancelId, Object memberId, Object guestId, String bankCode) {
        String owner = paymentCancelId != null ? "cancel:" + paymentCancelId : memberId != null ? "member:" + memberId : "guest:" + guestId;
        return "ACCOUNT_VERIFICATION.ACCOUNT_NO_ENC|" + owner + "|" + bankCode;
    }

    public static String memberAccount(Object memberId, String bankCode) {
        return "MEMBER_BANK_ACCOUNT.ACCOUNT_NO_ENC|" + memberId + "|" + bankCode;
    }

    /** 실제로 돈을 보낼 계좌: 그 환불 건과 은행에 묶음 */
    public static String refundAccount(Object paymentCancelId, String bankCode) {
        return "REFUND_ACCOUNT.ACCOUNT_NO_ENC|" + paymentCancelId + "|" + bankCode;
    }

    public static String adminOtp(String adminId) {
        return "ADMIN.OTP_SECRET_ENC|" + adminId;
    }

    public static String adminPasskey(String adminId, String credentialId) {
        return "ADMIN_PASSKEY.PUBLIC_KEY_ENC|" + adminId + "|" + credentialId;
    }

    public static String memberCi(Object memberId) {
        return "MEMBER.CI_ENC|" + memberId;
    }
}

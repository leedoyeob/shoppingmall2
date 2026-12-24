package com.shop.config;

import org.springframework.boot.context.properties.ConfigurationProperties;

/**
 * 앱 설정 (application.yml shop.*). 설계에 숫자가 정해지지 않은 정책을 여기서 정함.
 * login.maxFail / lockMinutes: 회원.로그인실패횟수 "일정 횟수 넘으면 잠금" → 기본 5번, 30분
 */
@ConfigurationProperties(prefix = "shop")
public record ShopProperties(Login login, Phone phone, Cart cart, Order order, Crypto crypto, Claim claim, Point point, Guest guest, Address address, Upload upload, Audit audit) {

    /**
     * paymentDueHours: 주문 뒤 결제기한 (DB CHECK: 주문일시 뒤 4일 안)
     * shipWithinDays: 결제 다음 날부터 며칠 안에 보낸다고 약속하는지 (배송정책 안내 "결제 후 1~3일 안에 발송")
     */
    public record Order(int paymentDueHours, int shipWithinDays) {
    }

    /**
     * returnDays: 받은 날부터 며칠 안에 반품·교환 신청 (배송정책 반품안내 "받은 날부터 7일 안에", 숫자 칸 없음)
     * pickupDueDays: 승인 뒤 회수 예정일 (신청.회수기한)
     */
    public record Claim(int returnDays, int pickupDueDays) {
    }

    /**
     * validDays: 구매확정 적립금을 쓸 수 있는 기간 (적립금내역.만료일 = 적립일 + N일, 설계에 숫자 없음)
     * autoConfirm: 받은 날부터 반품 기간(claim.returnDays)이 지나면 자동 구매확정할지
     */
    public record Point(int validDays, boolean autoConfirm) {
    }

    /**
     * accessMinutes: 비회원이 주문 조회 휴대폰 인증을 한 뒤 그 주문을 보고 처리할 수 있는 시간 (세션)
     * privacyYears: 비회원 개인정보 파기 예정일 = 주문일 + N년 (주문고지 "거래 종료 후 5년")
     */
    public record Guest(int accessMinutes, int privacyYears) {
    }

    /** dir: 올린 파일(후기 사진)을 두는 폴더, maxBytes: 한 장 크기 한도 */
    public record Upload(String dir, long maxBytes, String scanHost, int scanPort) {
    }

    /** max: 회원 한 명이 저장할 수 있는 배송지 수 (설계에 숫자 없음) */
    public record Address(int max) {
    }

    /** key: 주문자 연락처 암호화 키 (Base64 32바이트). 운영은 환경 변수 SHOP_CRYPTO_KEY, 코드·저장소에 두지 않음 */
    public record Crypto(String key) {
    }

    /**
     * key: 관리자기록 봉인 키 (Base64 32바이트). 운영은 SHOP_AUDIT_KEY, 암호화 키와 다른 값
     * anchorFile: 마지막 봉인을 적어 두는 DB 밖 파일 (비우면 안 씀)
     */
    public record Audit(String key, String anchorFile) {
    }

    /** maxQuantity: 장바구니 한 줄(옵션 하나)에 담을 수 있는 최대 개수 */
    public record Cart(int maxQuantity) {
    }

    public record Login(int maxFail, int lockMinutes) {
    }

    /**
     * codeMinutes: 인증번호 유효 시간, maxTries: 한 번호로 틀릴 수 있는 횟수, verifiedMinutes: 인증 후 가입을 마쳐야 하는 시간
     * exposeCode: 개발용. 문자 업체가 없어 인증번호를 응답에 같이 돌려줌 (운영에서는 반드시 false)
     * resendSeconds·maxPerHour: 같은 번호로 다시 보내려면 기다릴 초 · 한 번호에 1시간에 보낼 수 있는 수 (문자 폭탄·비용 막기)
     */
    public record Phone(int codeMinutes, int maxTries, int verifiedMinutes, boolean exposeCode, int resendSeconds, int maxPerHour) {
    }
}

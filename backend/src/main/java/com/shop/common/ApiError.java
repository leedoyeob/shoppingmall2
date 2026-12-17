package com.shop.common;

/**
 * 화면에 돌려주는 오류 모양.
 * code  = DB 규칙 번호(-20423 같은 것)나 제약 이름(CK_ORDERS_DUE·UQ_…), 또는 앱 오류 코드(VALIDATION 등)
 * rule  = 어느 트리거·제약이 막았는지 (개발자용, 없으면 null)
 * message = 사용자에게 보여 줄 문장
 */
public record ApiError(String code, String rule, String message) {
}

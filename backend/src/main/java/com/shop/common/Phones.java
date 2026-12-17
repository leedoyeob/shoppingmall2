package com.shop.common;

import org.springframework.http.HttpStatus;

/** 휴대폰 번호를 한 모양(010-1234-5678)으로. DB 샘플·주문서 값과 같은 모양 */
public final class Phones {
    private Phones() {
    }

    public static String normalize(String raw) {
        String d = raw == null ? "" : raw.replaceAll("[^0-9]", "");
        if (!d.matches("01[016789]\\d{7,8}")) {
            throw new AppException(HttpStatus.BAD_REQUEST, "PHONE_FORMAT", "휴대폰 번호를 확인해 주세요.");
        }
        int mid = d.length() == 11 ? 7 : 6;
        return d.substring(0, 3) + "-" + d.substring(3, mid) + "-" + d.substring(mid);
    }
}

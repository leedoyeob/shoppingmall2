package com.shop.order;

import com.shop.auth.PhoneVerification;
import com.shop.common.AppException;
import com.shop.common.Phones;
import jakarta.servlet.http.HttpSession;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;

/**
 * 비회원 주문 조회: 주문번호 + 주문할 때 인증한 휴대폰 → 인증번호 → 맞으면 그 주문을 잠시 볼 수 있음 (GuestAccess).
 * 인증 한 번이 끝날 때(성공, 또는 만료·횟수 초과) 비회원휴대전화인증이력(주문조회)에 1행. 주문번호·번호가 틀리면 어느 쪽이 틀렸는지 말하지 않음.
 */
@Service
@RequiredArgsConstructor
public class GuestOrderService {

    private static final String MISMATCH = "주문번호나 휴대폰 번호가 맞지 않습니다. 주문할 때 인증한 번호를 입력해 주세요.";

    private final GuestMapper guests;
    private final PhoneVerification phone;
    private final GuestAccess access;

    /** 인증번호 보내기. 돌려주는 값은 개발용 인증번호 (운영에서는 null) */
    public String sendLookupCode(HttpSession session, String orderNo, String rawPhone) {
        String p = Phones.normalize(rawPhone);
        GuestMapper.LookupRow row = orderNo == null ? null : guests.findForLookup(orderNo.trim());
        if (row == null || !"주문진행".equals(row.guestStatus()) || !p.equals(row.guestPhone())) {
            throw new AppException(HttpStatus.BAD_REQUEST, "GUEST_LOOKUP_MISMATCH", MISMATCH);
        }
        return phone.send(session, PhoneVerification.GUEST_LOOKUP, p, row.orderNo());
    }

    /** 인증번호 확인 → 맞으면 조회 권한 */
    public String verifyLookup(HttpSession session, String orderNo, String rawPhone, String code, String ip) {
        String no = orderNo == null ? "" : orderNo.trim();
        GuestMapper.LookupRow row = guests.findForLookup(no);
        if (row == null || !"주문진행".equals(row.guestStatus())) {
            throw new AppException(HttpStatus.BAD_REQUEST, "GUEST_LOOKUP_MISMATCH", MISMATCH);
        }
        PhoneVerification.Attempt ok;
        try {
            ok = phone.verify(session, PhoneVerification.GUEST_LOOKUP, rawPhone, no, code);
        } catch (AppException e) {
            if ("PHONE_CODE_EXPIRED".equals(e.code())) {   // 이 인증은 실패로 끝남 → 실패 기록
                PhoneVerification.Attempt f = phone.takeFailed(session, PhoneVerification.GUEST_LOOKUP);
                if (f != null) {
                    guests.insertAuth(row.guestId(), "주문조회", false, f.sentAt(), null, f.expiresAt(), f.tries(), f.txId(), ip);
                }
            }
            throw e;
        }
        guests.insertAuth(row.guestId(), "주문조회", true, ok.sentAt(), ok.verifiedAt(), ok.expiresAt(), ok.tries(), ok.txId(), ip);
        phone.clear(session, PhoneVerification.GUEST_LOOKUP);
        access.grant(session, row.orderNo(), row.guestId());
        return row.orderNo();
    }
}

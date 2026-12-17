package com.shop.auth;

import com.shop.common.AppException;
import com.shop.member.MemberMapper;
import jakarta.servlet.http.HttpSession;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.io.Serializable;
import java.time.LocalDateTime;

/**
 * 휴면 해제 (2026-12-12).
 * 아이디·비밀번호가 맞은 휴면 회원만 (로그인할 때 세션에 표시, 10분) → 가입한 휴대폰으로 인증번호 → 맞으면 한 트랜잭션:
 * 본인인증이력(휴면해제·성공) → 회원 정상 + 휴면해제일시 (DB 트리거 TRG_MEMBER_STATUS가 인증이력을 확인하고 회원이력을 남김)
 * → 로그인이력(성공, 마지막로그인일시는 DB가 갱신). 번호가 회원 번호와 다르면 실패 이력만 남기고 막음.
 * 번호를 바꿨으면 고객센터 (다른 번호로는 풀 수 없음: 남이 비밀번호만 알고 푸는 것을 막으려고).
 */
@Service
@RequiredArgsConstructor
public class DormantService {

    static final String SESSION_KEY = "dormantPending";
    static final int PENDING_MINUTES = 10;

    private final MemberMapper members;
    private final PhoneVerification phones;

    record Pending(long memberId, String loginId, LocalDateTime at) implements Serializable {
    }

    public static void markPending(HttpSession session, long memberId, String loginId) {
        session.setAttribute(SESSION_KEY, new Pending(memberId, loginId, LocalDateTime.now()));
    }

    /** 해제 화면에 보일 아이디 (표시가 없거나 지났으면 null) */
    public String pendingLoginId(HttpSession session) {
        Pending p = pending(session);
        return p == null ? null : p.loginId();
    }

    public String send(HttpSession session, String phone) {
        Pending p = require(session);
        return phones.send(session, PhoneVerification.DORMANT_RELEASE, phone, String.valueOf(p.memberId()));
    }

    /** 인증번호가 맞고 회원 번호와 같으면 풀고 로그인할 회원을 돌려줌 */
    @Transactional(noRollbackFor = AppException.class)
    public LoginMember release(HttpSession session, String phone, String code, String ip, String userAgent) {
        Pending p = require(session);
        PhoneVerification.Attempt a = phones.verify(session, PhoneVerification.DORMANT_RELEASE, phone, String.valueOf(p.memberId()), code);
        phones.clear(session, PhoneVerification.DORMANT_RELEASE);
        MemberMapper.DormantRow m = members.lockDormant(p.memberId());
        if (m == null || !"휴면".equals(m.memberStatus())) {
            session.removeAttribute(SESSION_KEY);
            throw new AppException(HttpStatus.CONFLICT, "DORMANT_NOT", "휴면 계정이 아닙니다. 다시 로그인해 주세요.");
        }
        if (!a.phone().equals(m.memberPhone())) {
            members.insertAuthNow(p.memberId(), "휴면해제", "N");
            throw new AppException(HttpStatus.BAD_REQUEST, "DORMANT_PHONE_MISMATCH",
                    "가입할 때 인증한 휴대폰 번호가 아닙니다. 번호를 바꾸셨다면 고객센터로 문의해 주세요.");
        }
        members.insertAuthNow(p.memberId(), "휴면해제", "Y");
        if (members.releaseDormant(p.memberId()) != 1) throw new IllegalStateException("휴면 해제 실패: member " + p.memberId());
        members.insertLoginHistory(p.memberId(), "Y", null, ip, userAgent);
        session.removeAttribute(SESSION_KEY);
        return new LoginMember(m.memberId(), m.loginId(), m.memberName(), LoginMember.stampOf(m.passwordChangedAt()));
    }

    private Pending pending(HttpSession session) {
        Pending p = (Pending) session.getAttribute(SESSION_KEY);
        if (p == null) return null;
        if (LocalDateTime.now().isAfter(p.at().plusMinutes(PENDING_MINUTES))) {
            session.removeAttribute(SESSION_KEY);
            return null;
        }
        return p;
    }

    private Pending require(HttpSession session) {
        Pending p = pending(session);
        if (p == null) {
            throw new AppException(HttpStatus.BAD_REQUEST, "DORMANT_EXPIRED", "시간이 지났습니다. 아이디·비밀번호로 다시 로그인해 주세요.");
        }
        return p;
    }
}

package com.shop.member;

import com.shop.auth.PhoneVerification;
import com.shop.common.AppException;
import com.shop.common.CommonPasswords;
import com.shop.common.Phones;
import jakarta.servlet.http.HttpSession;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.LocalDateTime;
import java.util.HashSet;
import java.util.List;
import java.util.Set;

@Service
@RequiredArgsConstructor
public class MemberService {

    private final MemberMapper members;
    private final PhoneVerification phoneVerification;
    private final PasswordEncoder passwordEncoder;

    public List<SignupTerms> signupTerms() {
        return members.findSignupTerms();
    }

    public boolean loginIdAvailable(String loginId) {
        return !members.existsLoginId(loginId);
    }

    /**
     * 가입 한 트랜잭션: 회원 + 인증이력(휴대폰·가입·성공) + 약관동의이력(시행 중 약관마다 동의/거부).
     * 필수 약관 동의는 DB 규칙이 없어 여기서 확인. 아이디 중복은 DB UNIQUE(UQ_MEMBER_LOGIN)가 최종으로 막음.
     */
    @Transactional
    public long signup(SignupRequest req, HttpSession session, String ip) {
        CommonPasswords.check(req.password(), req.loginId());
        String phone = Phones.normalize(req.memberPhone());
        LocalDateTime verifiedAt = phoneVerification.requireVerified(session, phone);
        List<SignupTerms> terms = members.findSignupTerms();
        Set<Long> agreed = checkTerms(terms, req.agreedTermsIds());

        NewMember m = NewMember.builder()
                .memberName(req.memberName().trim())
                .memberPhone(phone)
                .memberEmail(blankToNull(req.memberEmail()))
                .birthDate(req.birthDate())
                .gender(blankToNull(req.gender()))
                .phoneVerifiedAt(verifiedAt)
                .loginId(req.loginId())
                .passwordHash(passwordEncoder.encode(req.password()))
                .build();
        return create(m, terms, agreed, verifiedAt, session, ip);
    }

    /**
     * 소셜 가입 (2026-12-12): 아이디·비밀번호 없이, 가입경로 = 카카오·네이버·구글. 휴대폰 인증·약관·가입 쿠폰은 아이디 가입과 같음.
     * 소셜 연결 행은 부르는 쪽(SocialService)이 같은 트랜잭션에서 넣음
     */
    @Transactional
    public long signupSocial(SocialSignupRequest req, String joinPath, HttpSession session, String ip) {
        String phone = Phones.normalize(req.memberPhone());
        LocalDateTime verifiedAt = phoneVerification.requireVerified(session, phone);
        List<SignupTerms> terms = members.findSignupTerms();
        Set<Long> agreed = checkTerms(terms, req.agreedTermsIds());
        NewMember m = NewMember.builder()
                .memberName(req.memberName().trim())
                .memberPhone(phone)
                .memberEmail(blankToNull(req.memberEmail()))
                .birthDate(req.birthDate())
                .gender(blankToNull(req.gender()))
                .phoneVerifiedAt(verifiedAt)
                .joinPath(joinPath)
                .build();
        return create(m, terms, agreed, verifiedAt, session, ip);
    }

    private static Set<Long> checkTerms(List<SignupTerms> terms, List<Long> agreedIds) {
        Set<Long> agreed = new HashSet<>(agreedIds);
        for (SignupTerms t : terms) {
            if (t.required() && !agreed.contains(t.termsId())) {
                throw new AppException(HttpStatus.BAD_REQUEST, "TERMS_REQUIRED", t.termsType() + "에 동의해 주세요.");
            }
        }
        if (!terms.stream().map(SignupTerms::termsId).toList().containsAll(agreed)) {
            throw new AppException(HttpStatus.BAD_REQUEST, "TERMS_INVALID", "약관이 바뀌었습니다. 화면을 새로 고쳐 주세요.");
        }

        return agreed;
    }

    private long create(NewMember m, List<SignupTerms> terms, Set<Long> agreed, LocalDateTime verifiedAt, HttpSession session, String ip) {
        Long gradeId = members.findStartGradeId();
        if (gradeId == null) throw new IllegalStateException("사용 중인 회원 등급이 없음");
        m.setGradeId(gradeId);
        members.insertMember(m);
        long memberId = m.getMemberId();

        members.insertAuthHistory(memberId, "가입", "Y", verifiedAt);
        for (SignupTerms t : terms) {
            String status = agreed.contains(t.termsId()) ? "동의" : "거부";
            if ("쇼핑정보 수신".equals(t.termsType())) {
                for (String ch : List.of("SMS", "이메일")) members.insertTermsAgreement(memberId, t.termsId(), status, ch, ip);
            } else {
                members.insertTermsAgreement(memberId, t.termsId(), status, null, ip);
            }
        }
        phoneVerification.clear(session);
        members.findSignupCoupons().forEach(c -> members.insertSignupCoupon(memberId, c));   // 가입 축하 쿠폰 (같은 트랜잭션: 가입이 실패하면 쿠폰도 없음)
        return memberId;
    }

    private static String blankToNull(String s) {
        return s == null || s.isBlank() ? null : s.trim();
    }
}

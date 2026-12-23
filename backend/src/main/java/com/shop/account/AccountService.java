package com.shop.account;

import com.shop.auth.PhoneVerification;
import com.shop.common.AppException;
import com.shop.common.CommonPasswords;
import jakarta.servlet.http.HttpSession;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.security.SecureRandom;
import java.util.Base64;
import java.util.HexFormat;
import java.util.List;

/**
 * 로그인 전 계정 찾기 (휴대폰 인증으로 본인 확인).
 * 아이디 찾기: 이름 + 휴대폰 → 인증하면 그 이름·번호의 아이디를 모두 보여 줌.
 * 비밀번호 찾기: 아이디 + 휴대폰 → 인증하고 회원 번호와 맞으면 재설정값(30분, 한 번)을 줌 → 새 비밀번호.
 *   재설정하면 로그인 실패 횟수·잠금도 풀림 (잠긴 계정을 바로 푸는 길).
 *   인증번호는 회원이 있든 없든 보냄 (보내기만으로 가입 여부를 알 수 없게).
 */
@Service
@RequiredArgsConstructor
public class AccountService {

    public static final int RESET_MINUTES = 30;
    private static final SecureRandom RANDOM = new SecureRandom();

    private final AccountMapper accounts;
    private final PhoneVerification phones;
    private final PasswordEncoder passwordEncoder;

    public String sendFindId(HttpSession session, String name, String phone) {
        return phones.send(session, PhoneVerification.FIND_ID, phone, name.trim());
    }

    @Transactional(readOnly = true)
    public List<AccountMapper.FoundId> findId(HttpSession session, String name, String phone, String code) {
        PhoneVerification.Attempt a = phones.verify(session, PhoneVerification.FIND_ID, phone, name.trim(), code);
        phones.clear(session, PhoneVerification.FIND_ID);   // 한 번 보면 끝 (다시 보려면 다시 인증)
        return accounts.findLoginIds(name.trim(), a.phone());
    }

    public String sendReset(HttpSession session, String loginId, String phone) {
        return phones.send(session, PhoneVerification.RESET_PASSWORD, phone, loginId.trim());
    }

    /** 인증번호가 맞고 아이디·휴대폰이 같은 회원이면 재설정값. 번호가 다르면 실패도 본인인증이력에 남김 */
    @Transactional(noRollbackFor = AppException.class)
    public String verifyReset(HttpSession session, String loginId, String phone, String code) {
        PhoneVerification.Attempt a = phones.verify(session, PhoneVerification.RESET_PASSWORD, phone, loginId.trim(), code);
        phones.clear(session, PhoneVerification.RESET_PASSWORD);
        AccountMapper.ResetTarget t = accounts.findByLoginId(loginId.trim());
        if (t == null || !t.memberPhone().equals(a.phone())) {
            if (t != null) accounts.insertAuthHistory(t.memberId(), "비번찾기", "N", a.verifiedAt());
            throw new AppException(HttpStatus.BAD_REQUEST, "RESET_NO_MATCH", "아이디와 휴대폰 번호가 맞는 회원이 없습니다.");
        }
        accounts.insertAuthHistory(t.memberId(), "비번찾기", "Y", a.verifiedAt());
        byte[] raw = new byte[32];
        RANDOM.nextBytes(raw);
        String token = Base64.getUrlEncoder().withoutPadding().encodeToString(raw);
        accounts.saveResetToken(t.memberId(), sha256(token), RESET_MINUTES);
        return token;
    }

    @Transactional
    public void resetPassword(String token, String password, String ip) {
        AccountMapper.TokenOwner o = token == null || token.isBlank() ? null : accounts.lockByResetToken(sha256(token));
        if (o == null) {
            throw new AppException(HttpStatus.BAD_REQUEST, "RESET_TOKEN_INVALID",
                    "비밀번호 재설정 시간이 지났거나 이미 바꿨습니다. 처음부터 다시 해 주세요.");
        }
        if (o.passwordHash() != null && passwordEncoder.matches(password, o.passwordHash())) {
            throw new AppException(HttpStatus.BAD_REQUEST, "PASSWORD_SAME", "지금 비밀번호와 다른 비밀번호를 넣어 주세요.");
        }
        CommonPasswords.check(password, null);
        accounts.resetPassword(o.memberId(), passwordEncoder.encode(password));
        accounts.insertHistory(o.memberId(), "비밀번호", null, null, ip);
    }

    static String sha256(String s) {
        try {
            return HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256").digest(s.getBytes(StandardCharsets.UTF_8)));
        } catch (NoSuchAlgorithmException e) {
            throw new IllegalStateException(e);
        }
    }
}

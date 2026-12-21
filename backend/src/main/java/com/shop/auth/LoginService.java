package com.shop.auth;

import com.shop.common.WindowCounter;
import com.shop.config.ShopProperties;
import com.shop.member.LoginRow;
import com.shop.member.MemberMapper;
import jakarta.annotation.PostConstruct;
import java.time.Duration;
import lombok.RequiredArgsConstructor;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * 아이디·비밀번호 로그인. 실패도 로그인이력에 남기고 실패 횟수를 저장해야 하므로 예외로 되돌리지 않고 결과를 돌려줌.
 * 순서: 잠김 → 비밀번호 → 회원상태 (휴면·정지·탈퇴는 비밀번호가 맞을 때만 알려 줌: 남의 계정 상태를 떠보지 못하게)
 */
@Service
@RequiredArgsConstructor
public class LoginService {

    /** 없는 아이디도 비밀번호 확인 시간이 같게 (아이디가 있는지 시간으로 알아내지 못하게) */
    private String dummyHash;

    private final MemberMapper members;
    private final PasswordEncoder passwordEncoder;
    private final ShopProperties props;

    public sealed interface Result permits Success, Failure, Dormant {}
    public record Success(LoginMember member) implements Result {}
    public record Failure(String code, String message) implements Result {}
    /** 비밀번호는 맞았지만 휴면: 본인 확인(휴대폰)을 마치면 풀고 로그인 (DormantService) */
    public record Dormant(long memberId, String loginId) implements Result {}

    /** 없는 아이디도 N번 틀리면 똑같이 '잠김'으로 답함 (응답으로 아이디가 있는지 알아내지 못하게, 보안 기준서 3.2) */
    private WindowCounter unknownFails;

    @PostConstruct
    void init() {
        dummyHash = passwordEncoder.encode("dummy-password-for-timing");
        unknownFails = new WindowCounter(Duration.ofMinutes(props.login().lockMinutes()));
    }

    private Failure locked() {
        return new Failure("LOGIN_LOCKED", "비밀번호를 " + props.login().maxFail() + "번 틀려 로그인이 잠겼습니다. "
                + props.login().lockMinutes() + "분 뒤에 다시 시도해 주세요.");
    }

    private static final Failure BAD_CREDENTIALS = new Failure("LOGIN_FAILED", "아이디 또는 비밀번호가 맞지 않습니다.");

    @Transactional
    public Result login(String loginId, String password, String ip, String userAgent) {
        LoginRow m = members.lockForLogin(loginId);
        if (m == null || m.passwordHash() == null) {
            passwordEncoder.matches(password, dummyHash);
            String key = loginId == null ? "" : loginId.trim().toLowerCase();
            long now = System.currentTimeMillis();
            if (unknownFails.peek(key, now) >= props.login().maxFail()) return locked();
            unknownFails.hit(key, now);
            return BAD_CREDENTIALS;   // 회원이 없으면 로그인이력을 남길 회원ID가 없음
        }
        int maxFail = props.login().maxFail();
        int lockMinutes = props.login().lockMinutes();

        if (m.lockedAt() != null) {
            if (m.now().isBefore(m.lockedAt().plusMinutes(lockMinutes))) {
                members.insertLoginHistory(m.memberId(), "N", "잠김", ip, userAgent);
                return locked();
            }
            members.resetLoginFail(m.memberId());   // 잠금 시간이 지남 → 처음부터 다시 셈
            m = new LoginRow(m.memberId(), m.memberName(), m.passwordHash(), m.memberStatus(), 0, null, m.now(), m.loginId(), m.passwordChangedAt());
        }

        if (!passwordEncoder.matches(password, m.passwordHash())) {
            int fails = m.loginFailCount() + 1;
            boolean lock = fails >= maxFail;
            members.updateLoginFail(m.memberId(), fails, lock);
            members.insertLoginHistory(m.memberId(), "N", "비번오류", ip, userAgent);
            if (lock) return locked();
            return BAD_CREDENTIALS;   // 몇 번째인지는 알려 주지 않음 (없는 아이디와 같은 답)
        }

        String status = m.memberStatus();
        if (!"정상".equals(status)) {
            members.insertLoginHistory(m.memberId(), "N", status, ip, userAgent);   // 휴면·정지·탈퇴 = 실패이유 값과 같음
            return switch (status) {
                case "휴면" -> new Dormant(m.memberId(), m.loginId());
                case "정지" -> new Failure("MEMBER_SUSPENDED", "이용이 정지된 계정입니다. 고객센터로 문의해 주세요.");
                default -> BAD_CREDENTIALS;   // 탈퇴
            };
        }

        members.resetLoginFail(m.memberId());
        members.insertLoginHistory(m.memberId(), "Y", null, ip, userAgent);
        return new Success(new LoginMember(m.memberId(), m.loginId(), m.memberName(), LoginMember.stampOf(m.passwordChangedAt())));
    }
}

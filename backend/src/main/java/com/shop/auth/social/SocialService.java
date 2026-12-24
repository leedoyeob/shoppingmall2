package com.shop.auth.social;

import com.shop.auth.DormantService;
import com.shop.auth.LoginMember;
import com.shop.common.AppException;
import com.shop.member.MemberService;
import com.shop.member.SocialSignupRequest;
import jakarta.servlet.http.HttpSession;
import lombok.RequiredArgsConstructor;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.io.Serializable;
import java.security.SecureRandom;
import java.time.LocalDateTime;
import java.util.Base64;
import java.util.List;

/**
 * 소셜 로그인 (2026-12-12). 카카오·네이버·구글 OAuth 2.0 (local 프로필은 가짜 업체).
 * - 로그인: 연결된 소셜계정이 있으면 그 회원으로 (상태 확인: 휴면이면 휴면 해제 화면, 정지·탈퇴면 막음). 로그인이력 = 그 업체.
 * - 처음 보는 소셜계정: 세션에 잠깐 두고(10분) 소셜 가입 화면으로. 같은 이메일의 회원이 있어도 자동으로 붙이지 않음
 *   (업체 이메일만 믿고 남의 계정에 붙는 것을 막으려고) → 그 회원이면 아이디로 로그인한 뒤 마이페이지에서 연결.
 * - 연결: 로그인한 회원이 마이페이지에서 업체를 하나씩 연결 (업체당 하나, 남이 연결한 계정은 못 씀: DB UX_SOCIAL_LINKED).
 * - 해제: 아이디·비밀번호가 없는 회원은 마지막 연결을 끊지 못함 (로그인할 방법이 없어져서). 탈퇴하면 모두 해제.
 * state(위조 요청 막기)와 돌아갈 화면은 세션에 둠. 돌아갈 화면은 우리 사이트 경로만 (다른 사이트로 보내기 막음).
 */
@Service
@RequiredArgsConstructor
public class SocialService {

    static final String STATE_KEY = "socialState";
    static final String PENDING_KEY = "socialPending";
    static final String AUTH_AT_KEY = "socialAuthAt";
    static final int STATE_MINUTES = 10;
    /** 아이디 없는 회원의 탈퇴 확인: 소셜 로그인한 지 이 시간 안이면 비밀번호 대신 */
    public static final int REAUTH_MINUTES = 10;

    private static final SecureRandom RANDOM = new SecureRandom();

    private final SocialMapper social;
    private final MemberService memberService;

    record State(String value, SocialProvider provider, boolean link, Long memberId, String from, LocalDateTime at) implements Serializable {
    }

    record Pending(SocialProvider provider, SocialUser user, String from, LocalDateTime at) implements Serializable {
    }

    /** 업체로 보내기 전에 state를 만들어 세션에 둠 */
    String begin(HttpSession session, SocialProvider p, boolean link, Long memberId, String from) {
        byte[] b = new byte[24];
        RANDOM.nextBytes(b);
        String value = Base64.getUrlEncoder().withoutPadding().encodeToString(b);
        session.setAttribute(STATE_KEY, new State(value, p, link, memberId, safePath(from), LocalDateTime.now()));
        return value;
    }

    /** 돌아온 state 확인 (한 번만 씀) */
    State takeState(HttpSession session, SocialProvider p, String value) {
        State s = (State) session.getAttribute(STATE_KEY);
        session.removeAttribute(STATE_KEY);
        if (s == null || value == null || !s.value().equals(value) || s.provider() != p
                || LocalDateTime.now().isAfter(s.at().plusMinutes(STATE_MINUTES))) {
            throw new AppException(HttpStatus.BAD_REQUEST, "SOCIAL_STATE", "로그인 요청이 맞지 않거나 시간이 지났습니다. 처음부터 다시 해 주세요.");
        }
        return s;
    }

    /** 결과: 로그인 · 휴면 · 가입 필요 */
    sealed interface Outcome permits LoggedIn, Dormant, NeedSignup {
    }

    record LoggedIn(LoginMember member) implements Outcome {
    }

    record Dormant(long memberId) implements Outcome {
    }

    record NeedSignup() implements Outcome {
    }

    @Transactional(noRollbackFor = AppException.class)
    Outcome login(HttpSession session, SocialProvider p, SocialUser u, String from, String ip, String userAgent) {
        SocialMapper.Linked l = social.findLinked(p.name(), u.providerUserId());
        if (l == null) {
            session.setAttribute(PENDING_KEY, new Pending(p, u, from, LocalDateTime.now()));
            return new NeedSignup();
        }
        String status = l.memberStatus();
        if (!"정상".equals(status)) {
            social.insertLoginHistory(l.memberId(), p.label, "N", status, ip, userAgent);
            return switch (status) {
                case "휴면" -> {
                    DormantService.markPending(session, l.memberId(), l.loginId() != null ? l.loginId() : p.label + " 로그인 회원");
                    yield new Dormant(l.memberId());
                }
                case "정지" -> throw new AppException(HttpStatus.FORBIDDEN, "MEMBER_SUSPENDED", "이용이 정지된 계정입니다. 고객센터로 문의해 주세요.");
                default -> throw new AppException(HttpStatus.FORBIDDEN, "MEMBER_WITHDRAWN", "탈퇴한 계정입니다.");
            };
        }
        social.touchLogin(l.socialAccountId());
        social.insertLoginHistory(l.memberId(), p.label, "Y", null, ip, userAgent);
        session.setAttribute(AUTH_AT_KEY, LocalDateTime.now());
        return new LoggedIn(new LoginMember(l.memberId(), l.loginId(), l.memberName(), LoginMember.stampOf(l.passwordChangedAt())));
    }

    /** 로그인한 회원에 연결 */
    @Transactional
    void link(long memberId, SocialProvider p, SocialUser u) {
        social.lockMember(memberId);
        SocialMapper.Linked other = social.findLinked(p.name(), u.providerUserId());
        if (other != null) {
            if (other.memberId() == memberId) return;   // 이미 이 회원에 연결됨
            throw new AppException(HttpStatus.CONFLICT, "SOCIAL_TAKEN", "그 " + p.label + " 계정은 다른 회원에 연결되어 있습니다.");
        }
        if (social.findLinks(memberId).stream().anyMatch(x -> x.provider().equals(p.name()))) {
            throw new AppException(HttpStatus.CONFLICT, "SOCIAL_ALREADY", p.label + " 계정이 이미 연결되어 있습니다. 바꾸려면 먼저 해제해 주세요.");
        }
        try {
            social.insert(memberId, p.name(), u, "member:" + memberId);
        } catch (DuplicateKeyException e) {
            throw new AppException(HttpStatus.CONFLICT, "SOCIAL_TAKEN", "그 " + p.label + " 계정은 다른 회원에 연결되어 있습니다.");
        }
    }

    /** 가입 화면에 보일 것 (세션에 있는 소셜 사용자) */
    public record PendingView(String provider, String providerName, String email, String nickname) {
    }

    public PendingView pendingView(HttpSession session) {
        Pending p = pending(session);
        return p == null ? null : new PendingView(p.provider().name(), p.provider().label, p.user().email(), p.user().nickname());
    }

    /** 소셜 가입 + 연결 (한 트랜잭션) → 로그인할 회원 */
    @Transactional
    public LoginMember signup(HttpSession session, SocialSignupRequest req, String ip, String userAgent) {
        Pending p = pending(session);
        if (p == null) throw new AppException(HttpStatus.BAD_REQUEST, "SOCIAL_EXPIRED", "시간이 지났습니다. 소셜 로그인을 다시 해 주세요.");
        if (social.findLinked(p.provider().name(), p.user().providerUserId()) != null) {
            session.removeAttribute(PENDING_KEY);
            throw new AppException(HttpStatus.CONFLICT, "SOCIAL_TAKEN", "이미 가입한 " + p.provider().label + " 계정입니다. 로그인해 주세요.");
        }
        long memberId = memberService.signupSocial(req, p.provider().label, session, ip);
        try {
            social.insert(memberId, p.provider().name(), p.user(), "member:" + memberId);
        } catch (DuplicateKeyException e) {
            throw new AppException(HttpStatus.CONFLICT, "SOCIAL_TAKEN", "이미 가입한 " + p.provider().label + " 계정입니다. 로그인해 주세요.");
        }
        social.insertLoginHistory(memberId, p.provider().label, "Y", null, ip, userAgent);
        session.removeAttribute(PENDING_KEY);
        session.setAttribute(AUTH_AT_KEY, LocalDateTime.now());
        return new LoginMember(memberId, null, req.memberName().trim(), "-");
    }

    String pendingFrom(HttpSession session) {
        Pending p = pending(session);
        return p == null ? "/" : p.from();
    }

    public record Links(boolean hasPassword, List<SocialMapper.Link> links, List<String> available) {
    }

    public Links links(long memberId, List<String> available) {
        return new Links(social.hasPassword(memberId), social.findLinks(memberId), available);
    }

    @Transactional
    public void unlink(long memberId, SocialProvider p) {
        social.lockMember(memberId);
        List<SocialMapper.Link> links = social.findLinks(memberId);
        if (links.stream().noneMatch(x -> x.provider().equals(p.name()))) {
            throw new AppException(HttpStatus.NOT_FOUND, "SOCIAL_NOT_LINKED", p.label + " 계정이 연결되어 있지 않습니다.");
        }
        if (links.size() == 1 && !social.hasPassword(memberId)) {
            throw new AppException(HttpStatus.CONFLICT, "SOCIAL_LAST", "로그인할 다른 방법이 없어 마지막 연결은 해제할 수 없습니다. 다른 소셜 계정을 먼저 연결해 주세요.");
        }
        social.unlink(memberId, p.name(), "member:" + memberId);
    }

    /** 아이디 없는 회원이 탈퇴할 때: 방금(10분 안) 소셜 로그인했는지 */
    public static boolean recentlyAuthenticated(HttpSession session) {
        Object at = session == null ? null : session.getAttribute(AUTH_AT_KEY);
        return at instanceof LocalDateTime t && LocalDateTime.now().isBefore(t.plusMinutes(REAUTH_MINUTES));
    }

    private Pending pending(HttpSession session) {
        Pending p = (Pending) session.getAttribute(PENDING_KEY);
        if (p == null) return null;
        if (LocalDateTime.now().isAfter(p.at().plusMinutes(STATE_MINUTES))) {
            session.removeAttribute(PENDING_KEY);
            return null;
        }
        return p;
    }

    /** 우리 사이트 경로만 ("/"로 시작, "//"·"\"·제어 문자 없음. 브라우저는 탭·줄바꿈을 지우고 읽어 "/<탭>/evil.com"이 "//evil.com"이 됨) */
    static String safePath(String from) {
        if (from == null || !from.startsWith("/") || from.startsWith("//") || from.contains("\\")
                || from.chars().anyMatch(Character::isISOControl)) return "/";
        return from;
    }
}

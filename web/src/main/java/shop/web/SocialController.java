package shop.web;

import java.io.Serializable;
import java.security.SecureRandom;
import java.time.LocalDateTime;
import java.util.Base64;
import java.util.List;
import java.util.Map;

import org.springframework.dao.DuplicateKeyException;
import org.springframework.stereotype.Controller;
import org.springframework.ui.Model;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.servlet.mvc.support.RedirectAttributes;

import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpSession;
import shop.Db;
import shop.ShopException;
import shop.auth.Auth;
import shop.auth.PhoneCode;
import shop.auth.Security;
import shop.auth.Social;
import shop.auth.Social.Provider;
import shop.member.MemberService;

/**
 * 소셜 로그인·가입·연결 (관리자 화면 백엔드 SocialService와 같은 규칙).
 * - 로그인: 연결된 소셜 계정이 있으면 그 회원으로 (휴면이면 휴면 해제 화면, 정지·탈퇴면 막음). 로그인이력 = 그 업체.
 * - 처음 보는 소셜 계정: 세션에 잠깐(10분) 두고 소셜 가입 화면으로 (휴대폰 인증 + 약관). 같은 이메일의 회원이 있어도 자동으로 붙이지 않음
 *   (업체 이메일만 믿고 남의 계정에 붙는 것을 막으려고) → 그 회원이면 아이디로 로그인한 뒤 마이페이지에서 연결.
 * - 연결·해제: 마이페이지. 업체당 하나, 남이 연결한 계정은 못 씀 (DB UX_SOCIAL_LINKED). 비밀번호 없는 회원은 마지막 연결을 끊지 못함.
 * state(위조 요청 막기)와 돌아갈 화면은 세션에.
 */
@Controller
public class SocialController {
    static final String STATE_KEY = "socialState", PENDING_KEY = "socialPending", AUTH_AT_KEY = "socialAuthAt";
    static final int STATE_MINUTES = 10, REAUTH_MINUTES = 10;
    private static final SecureRandom RANDOM = new SecureRandom();
    private final Db db;
    private final Auth auth;
    private final Social social;
    private final PhoneCode phones;
    private final MemberService members;

    public SocialController(Db db, Auth auth, Social social, PhoneCode phones, MemberService members) {
        this.db = db;
        this.auth = auth;
        this.social = social;
        this.phones = phones;
        this.members = members;
    }

    record State(String value, Provider provider, Long linkMemberId, String next, LocalDateTime at) implements Serializable {}

    record Pending(Provider provider, Social.User user, String next, LocalDateTime at) implements Serializable {}

    /** 아이디 없는 회원이 탈퇴할 때: 방금(10분 안) 소셜 로그인했는지 */
    static boolean recentlyAuthenticated(HttpSession s) {
        return s.getAttribute(AUTH_AT_KEY) instanceof LocalDateTime t && LocalDateTime.now().isBefore(t.plusMinutes(REAUTH_MINUTES));
    }

    private static String base(HttpServletRequest req) {
        String scheme = req.getScheme(), host = req.getServerName();
        int port = req.getServerPort();
        boolean dflt = ("http".equals(scheme) && port == 80) || ("https".equals(scheme) && port == 443);
        return scheme + "://" + host + (dflt ? "" : ":" + port);
    }

    private static Provider provider(String s) {
        return Provider.of(s).orElseThrow(() -> new ShopException("없는 로그인 방법이에요"));
    }

    // ── 업체로 보내기 · 돌아오기 ─────────────────────────────

    /** link=1이면 로그인한 회원에 연결. fakeId = 데모(가짜 업체)에서 쓸 업체 사용자 번호 */
    @GetMapping("/social/{p}/start")
    public String start(@PathVariable String p, @RequestParam(defaultValue = "0") int link, @RequestParam(defaultValue = "/") String next,
                        @RequestParam(required = false) String fakeId, HttpSession s, HttpServletRequest req, RedirectAttributes ra) {
        try {
            Provider pv = provider(p);
            if (!social.enabled().contains(pv)) throw new ShopException(pv.label + " 로그인은 쓰지 않아요");
            Auth.Member me = Auth.member(s);
            if (link == 1 && me == null) return "redirect:/login?next=%2Fmy%2Fsocial";
            byte[] b = new byte[24];
            RANDOM.nextBytes(b);
            String state = Base64.getUrlEncoder().withoutPadding().encodeToString(b);
            s.setAttribute(STATE_KEY, new State(state, pv, link == 1 ? me.id() : null, Security.safeNext(next), LocalDateTime.now()));
            return "redirect:" + social.authorizeUrl(pv, state, social.callbackUri(base(req), pv), fakeId);
        } catch (RuntimeException e) {
            ra.addFlashAttribute("err", Db.friendly(e));
            return link == 1 ? "redirect:/my/social" : "redirect:/login";
        }
    }

    @GetMapping("/social/{p}/callback")
    public String callback(@PathVariable String p, @RequestParam(required = false) String code, @RequestParam(required = false) String state,
                           @RequestParam(required = false) String error, HttpSession s, HttpServletRequest req, RedirectAttributes ra) {
        Provider pv;
        State st;
        try {
            pv = provider(p);
            st = s.getAttribute(STATE_KEY) instanceof State x ? x : null;
            s.removeAttribute(STATE_KEY);           // 한 번만 씀
            if (st == null || state == null || !st.value().equals(state) || st.provider() != pv || LocalDateTime.now().isAfter(st.at().plusMinutes(STATE_MINUTES)))
                throw new ShopException("로그인 요청이 맞지 않거나 시간이 지났어요. 처음부터 다시 해 주세요");
        } catch (RuntimeException e) {
            ra.addFlashAttribute("err", Db.friendly(e));
            return "redirect:/login";
        }
        String ip = req.getRemoteAddr(), ua = req.getHeader("User-Agent");
        if (st.linkMemberId() != null) {                // 마이페이지에서 연결
            Auth.Member me = Auth.member(s);
            try {
                if (me == null || me.id() != st.linkMemberId()) throw new ShopException("로그인 요청이 맞지 않아요. 다시 로그인해 주세요");
                if (error != null || code == null) throw new ShopException("연결을 취소했어요");
                link(me.id(), pv, social.fetchUser(pv, code, state, social.callbackUri(base(req), pv)), ip);
                ra.addFlashAttribute("msg", pv.label + " 계정을 연결했어요. 다음부터 " + pv.label + "로 로그인할 수 있어요");
            } catch (RuntimeException e) {
                ra.addFlashAttribute("err", Db.friendly(e));
            }
            return "redirect:/my/social";
        }
        try {
            if (error != null || code == null) throw new ShopException("로그인을 취소했어요");
            Social.User u = social.fetchUser(pv, code, state, social.callbackUri(base(req), pv));
            Map<String, Object> l = db.one("""
                    SELECT S.SOCIAL_ACCOUNT_ID, M.MEMBER_ID, M.MEMBER_STATUS, M.LOGIN_ID FROM SOCIAL_ACCOUNT S JOIN MEMBER M ON M.MEMBER_ID = S.MEMBER_ID
                     WHERE S.PROVIDER = ? AND S.PROVIDER_USER_ID = ? AND S.LINK_STATUS = '연결중'""", pv.name(), u.providerUserId());
            if (l == null) {                               // 처음 보는 계정 → 가입
                s.setAttribute(PENDING_KEY, new Pending(pv, u, st.next(), LocalDateTime.now()));
                return "redirect:/social/signup";
            }
            long memberId = ((Number) l.get("MEMBER_ID")).longValue();
            String status = (String) l.get("MEMBER_STATUS");
            if (!"정상".equals(status)) {
                db.txRun(null, ip, () -> auth.loginHistory(memberId, pv.label, status, ip, ua));
                if ("휴면".equals(status)) {
                    DormantController.markPending(s, memberId, l.get("LOGIN_ID") != null ? (String) l.get("LOGIN_ID") : pv.label + " 로그인 회원", st.next(), pv.label);
                    ra.addFlashAttribute("msg", "오래 로그인하지 않아 휴면 계정이 됐어요. 가입한 휴대폰으로 본인 확인을 하면 바로 다시 쓸 수 있어요");
                    return "redirect:/dormant";
                }
                throw new ShopException("정지".equals(status) ? "이용이 정지된 계정이에요. 고객센터(1588-0000)로 문의해 주세요" : "탈퇴한 계정이에요");
            }
            db.txRun(null, ip, () -> {
                db.update("UPDATE SOCIAL_ACCOUNT SET LAST_SOCIAL_LOGIN_AT = NOW() WHERE SOCIAL_ACCOUNT_ID = ?", l.get("SOCIAL_ACCOUNT_ID"));
                auth.loginHistory(memberId, pv.label, null, ip, ua);
            });
            login(req, memberId);
            return "redirect:" + st.next();
        } catch (RuntimeException e) {
            ra.addFlashAttribute("err", Db.friendly(e));
            return "redirect:/login";
        }
    }

    private void login(HttpServletRequest req, long memberId) {
        Security.renew(req);
        HttpSession s = req.getSession();
        s.setAttribute(Auth.MEMBER, auth.member(memberId));
        s.setAttribute(AUTH_AT_KEY, LocalDateTime.now());
    }

    private void link(long memberId, Provider pv, Social.User u, String ip) {
        db.txRun(null, ip, () -> {
            db.one("SELECT MEMBER_ID FROM MEMBER WHERE MEMBER_ID = ? FOR UPDATE", memberId);
            Map<String, Object> other = db.one("SELECT MEMBER_ID FROM SOCIAL_ACCOUNT WHERE PROVIDER = ? AND PROVIDER_USER_ID = ? AND LINK_STATUS = '연결중'", pv.name(), u.providerUserId());
            if (other != null) {
                if (((Number) other.get("MEMBER_ID")).longValue() == memberId) return;
                throw new ShopException("그 " + pv.label + " 계정은 다른 회원에 연결되어 있어요");
            }
            if (db.num("SELECT COUNT(*) FROM SOCIAL_ACCOUNT WHERE MEMBER_ID = ? AND PROVIDER = ? AND LINK_STATUS = '연결중'", memberId, pv.name()) > 0)
                throw new ShopException(pv.label + " 계정이 이미 연결되어 있어요. 바꾸려면 먼저 해제해 주세요");
            insert(memberId, pv, u);
        });
    }

    private void insert(long memberId, Provider pv, Social.User u) {
        try {
            db.update("""
                    INSERT INTO SOCIAL_ACCOUNT (MEMBER_ID, PROVIDER, PROVIDER_USER_ID, LINK_STATUS, LINKED_AT, LAST_SOCIAL_LOGIN_AT,
                                                SOCIAL_EMAIL, SOCIAL_EMAIL_VERIFIED_YN, SOCIAL_NICKNAME, NAVER_AGE_RANGE, CREATED_BY, UPDATED_BY)
                    VALUES (?, ?, ?, '연결중', NOW(), NOW(), LEFT(?, 100), ?, LEFT(?, 50), ?, CONCAT('member:', ?), CONCAT('member:', ?))""",
                    memberId, pv.name(), u.providerUserId(), u.email(), u.emailVerified() == null ? null : u.emailVerified() ? "Y" : "N", u.nickname(),
                    pv == Provider.NAVER && u.naverAgeRange() != null ? u.naverAgeRange().substring(0, Math.min(10, u.naverAgeRange().length())) : null, memberId, memberId);
        } catch (DuplicateKeyException e) {
            throw new ShopException("그 " + pv.label + " 계정은 다른 회원에 연결되어 있어요");
        }
    }

    // ── 소셜 가입 ─────────────────────────────────────

    private static Pending pending(HttpSession s) {
        if (!(s.getAttribute(PENDING_KEY) instanceof Pending p)) return null;
        if (LocalDateTime.now().isAfter(p.at().plusMinutes(STATE_MINUTES))) {
            s.removeAttribute(PENDING_KEY);
            return null;
        }
        return p;
    }

    private static String expired(RedirectAttributes ra) {
        ra.addFlashAttribute("err", "시간이 지났어요. 소셜 로그인을 다시 해 주세요");
        return "redirect:/login";
    }

    @GetMapping("/social/signup")
    public String signupForm(HttpSession s, Model m, RedirectAttributes ra) {
        Pending p = pending(s);
        if (p == null) return expired(ra);
        m.addAttribute("pv", p.provider());
        m.addAttribute("u", p.user());
        m.addAttribute("verified", phones.verified(s, PhoneCode.SOCIAL_SIGNUP, null));
        m.addAttribute("sent", phones.pending(s, PhoneCode.SOCIAL_SIGNUP));
        m.addAttribute("terms", db.list("""
                SELECT TERMS_TYPE, TERMS_VERSION, TERMS_CONTENT FROM TERMS WHERE TERMS_STATUS = '시행중' AND TERMS_TYPE IN ('이용약관', '개인정보', '쇼핑정보 수신')
                 ORDER BY FIELD(TERMS_TYPE, '이용약관', '개인정보', '쇼핑정보 수신')"""));
        return "store/social_signup";
    }

    @PostMapping("/social/signup/phone/send")
    public String sendCode(@RequestParam(defaultValue = "") String phone, HttpSession s, RedirectAttributes ra) {
        if (pending(s) == null) return expired(ra);
        try {
            String code = phones.send(s, PhoneCode.SOCIAL_SIGNUP, phone, "signup");
            ra.addFlashAttribute("msg", "인증번호를 보냈어요. 3분 안에 넣어 주세요" + (code != null ? " (데모: 인증번호 " + code + ")" : ""));
        } catch (RuntimeException e) {
            ra.addFlashAttribute("err", Db.friendly(e));
        }
        return "redirect:/social/signup";
    }

    @PostMapping("/social/signup/phone/verify")
    public String verifyCode(@RequestParam(defaultValue = "") String code, HttpSession s, RedirectAttributes ra) {
        if (pending(s) == null) return expired(ra);
        PhoneCode.Attempt a = phones.pending(s, PhoneCode.SOCIAL_SIGNUP);
        try {
            if (a == null) throw new ShopException("인증번호를 먼저 받아 주세요");
            phones.verify(s, PhoneCode.SOCIAL_SIGNUP, a.phone(), "signup", code);
            ra.addFlashAttribute("msg", "휴대폰 인증을 마쳤어요");
        } catch (RuntimeException e) {
            ra.addFlashAttribute("err", Db.friendly(e));
        }
        return "redirect:/social/signup";
    }

    @PostMapping("/social/signup/phone/reset")
    public String resetCode(HttpSession s) {
        phones.clear(s, PhoneCode.SOCIAL_SIGNUP);
        return "redirect:/social/signup";
    }

    @PostMapping("/social/signup")
    public String signup(@RequestParam(defaultValue = "") String name, @RequestParam(defaultValue = "") String email,
                         @RequestParam(defaultValue = "") String birth, @RequestParam(defaultValue = "") String gender,
                         @RequestParam(defaultValue = "false") boolean agreeTerms, @RequestParam(defaultValue = "false") boolean agreePrivacy,
                         @RequestParam(defaultValue = "false") boolean agreeMarketing, @RequestParam(defaultValue = "false") boolean over14,
                         HttpSession s, HttpServletRequest req, RedirectAttributes ra) {
        Pending p = pending(s);
        if (p == null) return expired(ra);
        PhoneCode.Attempt v = phones.verified(s, PhoneCode.SOCIAL_SIGNUP, null);
        String ip = req.getRemoteAddr(), ua = req.getHeader("User-Agent");
        long memberId;
        try {
            if (v == null) throw new ShopException("휴대폰 인증을 해 주세요");
            if (db.one("SELECT 1 FROM SOCIAL_ACCOUNT WHERE PROVIDER = ? AND PROVIDER_USER_ID = ? AND LINK_STATUS = '연결중'", p.provider().name(), p.user().providerUserId()) != null) {
                s.removeAttribute(PENDING_KEY);
                throw new ShopException("이미 가입한 " + p.provider().label + " 계정이에요. 로그인해 주세요");
            }
            memberId = db.tx(null, ip, () -> {
                long id = members.joinSocial(p.provider().label, name, v, email, birth, gender, agreeTerms, agreePrivacy, agreeMarketing, over14, ip);
                insert(id, p.provider(), p.user());
                auth.loginHistory(id, p.provider().label, null, ip, ua);
                return id;
            });
        } catch (RuntimeException e) {
            ra.addFlashAttribute("err", Db.friendly(e));
            return "redirect:/social/signup";
        }
        s.removeAttribute(PENDING_KEY);
        phones.clear(s, PhoneCode.SOCIAL_SIGNUP);
        login(req, memberId);
        ra.addFlashAttribute("msg", "가입을 환영해요! 가입축하 쿠폰과 적립금 " + String.format("%,d", MemberService.JOIN_POINT) + "원을 넣어 드렸어요");
        return "redirect:" + Security.safeNext(p.next());
    }

    // ── 마이페이지: 연결 관리 ─────────────────────────────

    @GetMapping("/my/social")
    public String links(HttpSession s, Model m) {
        long id = Auth.member(s).id();
        List<Map<String, Object>> links = db.list("""
                SELECT PROVIDER, SOCIAL_EMAIL, SOCIAL_NICKNAME, DATE_FORMAT(LINKED_AT, '%Y-%m-%d') LINKED, DATE_FORMAT(LAST_SOCIAL_LOGIN_AT, '%Y-%m-%d %H:%i') LAST_LOGIN
                  FROM SOCIAL_ACCOUNT WHERE MEMBER_ID = ? AND LINK_STATUS = '연결중' ORDER BY LINKED_AT""", id);
        Map<String, Map<String, Object>> linked = new java.util.HashMap<>();
        for (Map<String, Object> l : links) linked.put((String) l.get("PROVIDER"), l);
        m.addAttribute("links", links);
        m.addAttribute("linked", linked);
        m.addAttribute("providers", social.enabled());
        m.addAttribute("fake", social.fake());
        m.addAttribute("hasPassword", db.num("SELECT COUNT(*) FROM MEMBER WHERE MEMBER_ID = ? AND LOGIN_ID IS NOT NULL AND PASSWORD_HASH IS NOT NULL", id) > 0);
        m.addAttribute("tab", "social");
        return "store/my_social";
    }

    @PostMapping("/my/social/{p}/unlink")
    public String unlink(@PathVariable String p, HttpSession s, HttpServletRequest req, RedirectAttributes ra) {
        long id = Auth.member(s).id();
        try {
            Provider pv = provider(p);
            db.txRun(null, req.getRemoteAddr(), () -> {
                db.one("SELECT MEMBER_ID FROM MEMBER WHERE MEMBER_ID = ? FOR UPDATE", id);
                long n = db.num("SELECT COUNT(*) FROM SOCIAL_ACCOUNT WHERE MEMBER_ID = ? AND LINK_STATUS = '연결중'", id);
                if (db.num("SELECT COUNT(*) FROM SOCIAL_ACCOUNT WHERE MEMBER_ID = ? AND PROVIDER = ? AND LINK_STATUS = '연결중'", id, pv.name()) == 0)
                    throw new ShopException(pv.label + " 계정이 연결되어 있지 않아요");
                if (n == 1 && db.num("SELECT COUNT(*) FROM MEMBER WHERE MEMBER_ID = ? AND LOGIN_ID IS NOT NULL AND PASSWORD_HASH IS NOT NULL", id) == 0)
                    throw new ShopException("로그인할 다른 방법이 없어 마지막 연결은 해제할 수 없어요. 다른 소셜 계정을 먼저 연결해 주세요");
                db.update("UPDATE SOCIAL_ACCOUNT SET LINK_STATUS = '해제', UNLINKED_AT = NOW(), UPDATED_BY = CONCAT('member:', ?) WHERE MEMBER_ID = ? AND PROVIDER = ? AND LINK_STATUS = '연결중'",
                        id, id, pv.name());
            });
            ra.addFlashAttribute("msg", pv.label + " 연결을 해제했어요");
        } catch (RuntimeException e) {
            ra.addFlashAttribute("err", Db.friendly(e));
        }
        return "redirect:/my/social";
    }
}

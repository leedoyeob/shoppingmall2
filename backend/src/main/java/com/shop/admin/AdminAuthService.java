package com.shop.admin;

import com.shop.admin.passkey.PasskeyMapper;
import com.shop.admin.passkey.PasskeyService;
import com.shop.common.AppException;
import com.shop.common.CipherBinding;
import com.shop.common.CommonPasswords;
import com.shop.common.FieldCrypto;
import com.shop.common.Totp;
import com.shop.common.WindowCounter;
import com.shop.config.ShopProperties;
import jakarta.annotation.PostConstruct;
import jakarta.servlet.http.HttpSession;
import lombok.RequiredArgsConstructor;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.HttpStatus;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Service;

import java.io.Serializable;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.time.Duration;
import java.time.Instant;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/**
 * 관리자 로그인 (2026-12-17: 2차 인증). 재직 중인 사람 계정만.
 * ① 비밀번호 → ② 인증 앱 6자리 (처음이면 인증 앱 등록부터) → ③ 임시 비밀번호면 새 비밀번호 → 로그인.
 *   패스키를 등록한 관리자는 ②에서 6자리 대신 패스키만 (2026-12-24). 6자리도 받으면 가짜 사이트가 비밀번호와 6자리를 받아 그대로 쓸 수 있어 뜻이 없음.
 *   기기를 잃어버리면 복구 코드, 그것도 없으면 다른 관리자의 인증 앱 초기화 (둘 다 패스키를 모두 지움).
 * ①을 지나면 세션에 '진행 중'(Pending)만 두고, 로그인은 끝 단계에서 함. 진행 중은 5분 지나면 처음부터.
 * 비밀번호·6자리를 합쳐 연속 N번(회원과 같은 값) 틀리면 상태를 잠금으로 (풀어 주는 것은 다른 관리자가).
 * 성공·실패 모두 관리자기록에 남김.
 */
@Service
@RequiredArgsConstructor
public class AdminAuthService {

    private final AdminMapper admins;
    private final AdminActor actor;
    private final PasswordEncoder passwordEncoder;
    private final ShopProperties props;
    private final FieldCrypto crypto;
    private final PasskeyService passkeys;
    private final PasskeyMapper passkeyRows;
    private String dummyHash;

    /** 로컬 개발: 인증 앱 대신 지금 6자리를 응답(devCode)에 같이 줌 (휴대폰 인증번호와 같은 방식) */
    @Value("${shop.admin.otp.expose-code:false}")
    private boolean exposeCode;
    /** 같은 30초 구간 번호를 두 번 받지 않기. 로컬 시험은 같은 계정으로 30초 안에 여러 번 로그인해서 끔 (TotpTest가 규칙을 확인) */
    @Value("${shop.admin.otp.replay-guard:true}")
    private boolean replayGuard;
    @Value("${shop.admin.otp.issuer:포트폴리오 관리자}")
    private String issuer;

    static final Duration PENDING_TTL = Duration.ofMinutes(5);

    public sealed interface Result permits Success, Failure, Next {}
    public record Success(LoginAdmin admin) implements Result {}
    public record Failure(String code, String message) implements Result {}

    /** 다음 단계: OTP_SETUP(인증 앱 등록) · OTP(6자리) · PASSKEY(패스키) · PASSWORD(새 비밀번호) */
    public record Next(String step, String adminId, String adminName, String secret, String otpauthUri, String devCode) implements Result {}

    /** 세션에 두는 진행 상태 (로그인 전) */
    public record Pending(String adminId, String step, String setupSecret, Instant startedAt) implements Serializable {
        boolean expired() {
            return startedAt.plus(PENDING_TTL).isBefore(Instant.now());
        }
    }

    private static final Failure BAD = new Failure("ADMIN_LOGIN_FAILED", "아이디 또는 비밀번호가 맞지 않습니다.");
    private static final Failure EXPIRED = new Failure("ADMIN_LOGIN_EXPIRED", "로그인을 처음부터 다시 해 주세요 (5분이 지났거나 진행 중인 로그인이 없음).");

    /** 없는 아이디도 N번 틀리면 똑같이 '잠김'으로 답함 (응답으로 아이디가 있는지 알아내지 못하게, 보안 기준서 3.2) */
    private WindowCounter unknownFails;

    @PostConstruct
    void init() {
        dummyHash = passwordEncoder.encode("dummy-password-for-timing");
        unknownFails = new WindowCounter(Duration.ofMinutes(30));
    }

    // ── ① 비밀번호

    /** 성공이면 Next(OTP_SETUP 또는 OTP)와 함께 세션에 둘 Pending을 pendingOut[0]에 */
    public Result login(String adminId, String password, String ip, Pending[] pendingOut) {
        return actor.run("SYSTEM", ip, () -> {
            AdminMapper.AdminLoginRow a = admins.lockForLogin(adminId);
            if (a == null || !"사람".equals(a.accountType()) || a.passwordHash() == null) {
                passwordEncoder.matches(password, dummyHash);
                String key = adminId == null ? "" : adminId.trim().toLowerCase();
                long now = System.currentTimeMillis();
                if (unknownFails.peek(key, now) >= props.login().maxFail()) return lockedMessage();   // 있는 계정이 잠겼을 때와 같은 답
                unknownFails.hit(key, now);
                return BAD;
            }
            Failure blocked = blocked(a, ip);
            if (blocked != null) return blocked;
            if (!matches(password, a.passwordHash())) return fail(a, ip, "비번오류", "아이디 또는 비밀번호가 맞지 않습니다.", false);
            if (!"재직".equals(a.adminStatus())) {
                admins.insertLog(a.adminId(), "로그인실패", null, null, a.adminStatus(), null, ip);
                return new Failure("ADMIN_INACTIVE", a.adminStatus() + " 상태인 계정은 로그인할 수 없습니다.");
            }
            if (a.otpEnabledAt() == null) {
                String secret = Totp.newSecret();
                pendingOut[0] = new Pending(a.adminId(), "OTP_SETUP", secret, Instant.now());
                return new Next("OTP_SETUP", a.adminId(), a.adminName(), secret, Totp.uri(issuer, a.adminId(), secret), dev(secret));
            }
            if (passkeys.has(a.adminId())) {
                pendingOut[0] = new Pending(a.adminId(), "PASSKEY", null, Instant.now());
                return new Next("PASSKEY", a.adminId(), a.adminName(), null, null, null);
            }
            pendingOut[0] = new Pending(a.adminId(), "OTP", null, Instant.now());
            return new Next("OTP", a.adminId(), a.adminName(), null, null, dev(crypto.decrypt(a.otpSecretEnc(), CipherBinding.adminOtp(a.adminId()))));
        });
    }

    // ── ② 인증 앱 6자리 (등록도 여기서 끝냄)

    public Result verifyOtp(Pending p, String code, String ip, Pending[] pendingOut) {
        if (p == null || p.expired() || !(p.step().equals("OTP") || p.step().equals("OTP_SETUP"))) return EXPIRED;
        return actor.run("SYSTEM", ip, () -> {
            AdminMapper.AdminLoginRow a = admins.lockForLogin(p.adminId());
            if (a == null) return EXPIRED;
            Failure blocked = blocked(a, ip);
            if (blocked != null) return blocked;
            if (!"재직".equals(a.adminStatus())) return new Failure("ADMIN_INACTIVE", a.adminStatus() + " 상태인 계정은 로그인할 수 없습니다.");
            boolean setup = p.step().equals("OTP_SETUP");
            if (setup != (a.otpEnabledAt() == null)) return EXPIRED;   // 그 사이 다른 곳에서 등록·초기화됨
            String secret = setup ? p.setupSecret() : crypto.decrypt(a.otpSecretEnc(), CipherBinding.adminOtp(a.adminId()));
            String typed = code == null ? "" : code.replaceAll("\\s", "");
            long step = Totp.accept(secret, typed, replayGuard ? a.otpLastStep() : null, Instant.now());
            if (step < 0) return fail(a, ip, "인증번호오류", "인증 앱의 6자리 번호가 맞지 않습니다.", true);
            if (setup) {
                admins.saveOtp(a.adminId(), crypto.encrypt(secret, CipherBinding.adminOtp(a.adminId())), step);
                admins.insertTargetLog(a.adminId(), "수정", "관리자", a.adminId(), "2차인증", a.adminId(), null, "등록", null, ip);
            } else {
                admins.setOtpStep(a.adminId(), step);
            }
            return afterSecond(a, ip, pendingOut);
        });
    }

    /** 2차 인증까지 맞음 → 임시 비밀번호면 새 비밀번호 단계, 아니면 로그인 */
    private Result afterSecond(AdminMapper.AdminLoginRow a, String ip, Pending[] pendingOut) {
        if (!"Y".equals(a.passwordTempYn())) return finish(a, ip);
        admins.setLoginFail(a.adminId(), 0);
        pendingOut[0] = new Pending(a.adminId(), "PASSWORD", null, Instant.now());
        return new Next("PASSWORD", a.adminId(), a.adminName(), null, null, null);
    }

    // ── ② 패스키 (등록한 관리자)

    /** 기기에 물어볼 문제. 비밀번호를 맞힌 뒤에만 */
    public Map<String, Object> passkeyLoginOptions(Pending p, HttpSession s) {
        if (p == null || p.expired() || !p.step().equals("PASSKEY")) return null;
        return passkeys.requestOptions(s, PasskeyService.Purpose.LOGIN, p.adminId());
    }

    public Result verifyPasskey(Pending p, HttpSession s, String credential, String ip, Pending[] pendingOut) {
        if (p == null || p.expired() || !p.step().equals("PASSKEY")) return EXPIRED;
        return actor.run("SYSTEM", ip, () -> {
            AdminMapper.AdminLoginRow a = admins.lockForLogin(p.adminId());
            if (a == null) return EXPIRED;
            Failure blocked = blocked(a, ip);
            if (blocked != null) return blocked;
            if (!"재직".equals(a.adminStatus())) return new Failure("ADMIN_INACTIVE", a.adminStatus() + " 상태인 계정은 로그인할 수 없습니다.");
            if (!passkeys.verify(s, PasskeyService.Purpose.LOGIN, a.adminId(), credential)) return fail(a, ip, "패스키오류", "패스키를 확인하지 못했습니다.", true);
            return afterSecond(a, ip, pendingOut);
        });
    }

    // ── ②-1 인증 앱을 못 쓸 때: 복구 코드 (2026-12-23, 보안 기준서 3.5)

    /**
     * 비밀번호를 맞힌 뒤 6자리 대신 복구 코드. 맞으면 예전 인증 앱과 그 코드를 지우고 새 인증 앱 등록 단계로 (코드는 한 번만).
     * 틀리면 6자리와 같은 실패 횟수 → 다 틀리면 잠금.
     */
    public Result useRecoveryCode(Pending p, String code, String ip, Pending[] pendingOut) {
        if (p == null || p.expired() || !(p.step().equals("OTP") || p.step().equals("PASSKEY"))) return EXPIRED;
        return actor.run("SYSTEM", ip, () -> {
            AdminMapper.AdminLoginRow a = admins.lockForLogin(p.adminId());
            if (a == null || a.otpEnabledAt() == null) return EXPIRED;
            Failure blocked = blocked(a, ip);
            if (blocked != null) return blocked;
            if (!"재직".equals(a.adminStatus())) return new Failure("ADMIN_INACTIVE", a.adminStatus() + " 상태인 계정은 로그인할 수 없습니다.");
            boolean ok = a.recoveryCodeHash() != null && MessageDigest.isEqual(
                    a.recoveryCodeHash().getBytes(StandardCharsets.US_ASCII), Totp.recoveryHash(code).getBytes(StandardCharsets.US_ASCII));
            if (!ok) return fail(a, ip, "복구코드오류", "복구 코드가 맞지 않습니다.", true);
            admins.useRecoveryCode(a.adminId());
            passkeyRows.deleteAll(a.adminId());   // 잃어버린 기기로 못 들어오게
            admins.insertTargetLog(a.adminId(), "수정", "관리자", a.adminId(), "2차인증", a.adminId(), "등록", "복구 코드로 초기화", null, ip);
            String secret = Totp.newSecret();
            pendingOut[0] = new Pending(a.adminId(), "OTP_SETUP", secret, Instant.now());
            return new Next("OTP_SETUP", a.adminId(), a.adminName(), secret, Totp.uri(issuer, a.adminId(), secret), dev(secret));
        });
    }

    /** 로그인한 관리자가 자기 복구 코드를 (다시) 만듦. 이때 한 번만 보여 주고 해시만 저장. 예전 코드는 못 씀 */
    public String newRecoveryCode(LoginAdmin me, String ip) {
        return actor.run(me.adminId(), ip, () -> {
            String code = Totp.newRecoveryCode();
            admins.saveRecoveryCode(me.adminId(), Totp.recoveryHash(code));
            admins.insertTargetLog(me.adminId(), "수정", "관리자", me.adminId(), "복구코드", me.adminId(), null, "새로 만듦", null, ip);
            return code;
        });
    }

    // ── ③ 임시 비밀번호 → 새 비밀번호

    public Result changeTempPassword(Pending p, String next, String ip) {
        if (p == null || p.expired() || !p.step().equals("PASSWORD")) return EXPIRED;
        return actor.run(p.adminId(), ip, () -> {
            AdminMapper.AdminLoginRow a = admins.lockForLogin(p.adminId());
            if (a == null || !"재직".equals(a.adminStatus())) return EXPIRED;
            checkNewPassword(next, a.adminId(), a.passwordHash());
            admins.changeOwnPassword(a.adminId(), passwordEncoder.encode(next));
            admins.insertTargetLog(a.adminId(), "수정", "관리자", a.adminId(), "비밀번호", a.adminId(), "임시", "본인 변경", null, ip);
            return finish(admins.lockForLogin(a.adminId()), ip);
        });
    }

    /** 로그인한 관리자가 자기 비밀번호를 바꿈. 새 stamp를 돌려줌 (이 세션은 유지, 다른 세션은 끊김) */
    public String changeOwnPassword(LoginAdmin me, String current, String next, String ip) {
        return actor.run(me.adminId(), ip, () -> {
            AdminMapper.AdminLoginRow a = admins.lockForLogin(me.adminId());
            if (!matches(current, a.passwordHash())) {
                throw new AppException(HttpStatus.BAD_REQUEST, "PASSWORD_WRONG", "지금 비밀번호가 맞지 않습니다.");
            }
            checkNewPassword(next, a.adminId(), a.passwordHash());
            String hash = passwordEncoder.encode(next);
            admins.changeOwnPassword(a.adminId(), hash);
            admins.insertTargetLog(a.adminId(), "수정", "관리자", a.adminId(), "비밀번호", a.adminId(), null, "본인 변경", null, ip);
            return LoginAdmin.stampOf(hash, a.otpEnabledAt());
        });
    }

    /**
     * 관리자 비밀번호 규칙: 10~64자, 영문·숫자·특수문자를 모두 (회원 8자보다 강하게), 지금 비밀번호와 다르게.
     * 다른 관리자가 만들어 주는 임시 비밀번호도 같은 규칙.
     */
    public static void checkPasswordRule(String pw, String adminId) {
        if (pw == null || pw.length() < 10 || pw.length() > 64) {
            throw new AppException(HttpStatus.BAD_REQUEST, "PASSWORD_RULE", "관리자 비밀번호는 10~64자입니다.");
        }
        if (!pw.matches(".*[A-Za-z].*") || !pw.matches(".*\\d.*") || !pw.matches(".*[^A-Za-z0-9].*")) {
            throw new AppException(HttpStatus.BAD_REQUEST, "PASSWORD_RULE", "관리자 비밀번호에는 영문·숫자·특수문자가 모두 들어가야 합니다.");
        }
        CommonPasswords.check(pw, adminId);
    }

    private void checkNewPassword(String next, String adminId, String currentHash) {
        checkPasswordRule(next, adminId);
        if (matches(next, currentHash)) throw new AppException(HttpStatus.BAD_REQUEST, "PASSWORD_SAME", "지금 비밀번호와 다른 비밀번호로 바꿔 주세요.");
    }

    private Success finish(AdminMapper.AdminLoginRow a, String ip) {
        admins.loginOk(a.adminId());
        // 최근 90일 로그인 IP와 대역(IPv4 앞 3칸 · IPv6 앞 4칸)이 하나도 안 겹치면 '낯선IP'로 표시 → 대시보드 경보 · 본인 다음 로그인 때 안내
        // 첫 로그인(기록 없음)은 비교할 곳이 없어 표시 안 함
        List<String> before = admins.recentLoginIps(a.adminId(), 90);
        boolean newPlace = !before.isEmpty() && before.stream().noneMatch(old -> sameNetwork(old, ip));
        if (newPlace) admins.insertLog(a.adminId(), "로그인", null, "로그인위치", "낯선IP", null, ip);
        else admins.insertLog(a.adminId(), "로그인", null, null, null, null, ip);
        Map<String, String> menus = new LinkedHashMap<>();
        admins.findMenus(a.adminId()).forEach(m -> menus.put(m.menu(), m.accessLevel()));
        AdminMapper.SessionState s = admins.sessionState(a.adminId());
        return new Success(new LoginAdmin(a.adminId(), a.adminName(), Map.copyOf(menus), LoginAdmin.stampOf(s.passwordHash(), s.otpEnabledAt())));
    }

    /** 같은 망으로 볼지: IPv4는 앞 3칸(/24), IPv6는 앞 4칸(/64)이 같으면 같은 곳 (집·회사 공유기에서 끝자리만 바뀌는 건 낯설지 않음) */
    static boolean sameNetwork(String a, String b) {
        if (a == null || b == null) return false;
        if (a.equals(b)) return true;
        String[] x = a.contains(":") ? a.split(":") : a.split("\\.");
        String[] y = b.contains(":") ? b.split(":") : b.split("\\.");
        int n = a.contains(":") ? 4 : 3;
        if (a.contains(":") != b.contains(":") || x.length < n || y.length < n) return false;
        for (int i = 0; i < n; i++) if (!x[i].equalsIgnoreCase(y[i])) return false;
        return true;
    }

    private Failure blocked(AdminMapper.AdminLoginRow a, String ip) {
        if (!"잠금".equals(a.adminStatus())) return null;
        admins.insertLog(a.adminId(), "로그인실패", null, null, "잠금", null, ip);
        return lockedMessage();
    }

    private Failure lockedMessage() {
        return new Failure("ADMIN_LOCKED", "비밀번호·인증번호를 " + props.login().maxFail() + "번 틀려 잠긴 계정입니다. 다른 관리자에게 풀어 달라고 요청해 주세요.");
    }

    /** 비밀번호·6자리 실패: 횟수를 더하고 N번이면 잠금.
     *  횟수는 6자리 단계(비밀번호를 이미 맞힘)에서만 알려 줌 — 비밀번호 단계에서 알려 주면 있는 아이디인지 드러남 */
    private Failure fail(AdminMapper.AdminLoginRow a, String ip, String why, String message, boolean showCount) {
        int max = props.login().maxFail();
        int fails = a.loginFailCount() + 1;
        admins.setLoginFail(a.adminId(), fails);
        admins.insertLog(a.adminId(), "로그인실패", null, null, why, null, ip);
        if (fails >= max && "재직".equals(a.adminStatus())) {
            admins.lockAccount(a.adminId());   // 상태변경 관리자기록은 DB가 남김
            return new Failure("ADMIN_LOCKED", "비밀번호·인증번호를 " + max + "번 틀려 계정을 잠갔습니다. 다른 관리자에게 풀어 달라고 요청해 주세요.");
        }
        return showCount ? new Failure("ADMIN_LOGIN_FAILED", message + " (" + fails + "/" + max + "회)") : BAD;
    }

    private String dev(String secret) {
        return exposeCode ? Totp.code(secret, Totp.stepOf(Instant.now())) : null;
    }

    /** 샘플 자리표시 해시({bcrypt}로 시작하지 않음)는 비교할 수 없으니 틀린 것으로 */
    private boolean matches(String raw, String hash) {
        try {
            return raw != null && passwordEncoder.matches(raw, hash);
        } catch (IllegalArgumentException e) {
            return false;
        }
    }

    // ── 위험 작업 전 다시 인증 (step-up, 2026-12-22)

    /**
     * 로그인한 관리자가 인증 앱 6자리를 다시 넣음. 맞으면 null, 틀리면 실패 (로그인과 같은 실패 횟수 → N번이면 잠금 → 세션도 끊김).
     * 같은 30초 번호를 두 번 받지 않는 규칙도 로그인과 같음.
     */
    public Failure stepUp(LoginAdmin me, String code, String ip) {
        return actor.run(me.adminId(), ip, () -> {
            AdminMapper.AdminLoginRow a = admins.lockForLogin(me.adminId());
            if (a == null || !"재직".equals(a.adminStatus())) return new Failure("ADMIN_INACTIVE", "쓸 수 없는 계정입니다.");
            if (passkeys.has(a.adminId())) return new Failure("STEP_UP_PASSKEY", "패스키를 등록한 계정입니다. 패스키로 인증해 주세요.");
            if (a.otpEnabledAt() == null || a.otpSecretEnc() == null) return new Failure("STEP_UP_NO_OTP", "인증 앱이 등록되지 않았습니다. 다시 로그인해 주세요.");
            String typed = code == null ? "" : code.replaceAll("\\s", "");
            long step = Totp.accept(crypto.decrypt(a.otpSecretEnc(), CipherBinding.adminOtp(a.adminId())), typed, replayGuard ? a.otpLastStep() : null, Instant.now());
            if (step < 0) return fail(a, ip, "재인증오류", "인증 앱의 6자리 번호가 맞지 않습니다.", true);
            admins.setOtpStep(a.adminId(), step);
            if (a.loginFailCount() > 0) admins.setLoginFail(a.adminId(), 0);
            admins.insertLog(a.adminId(), "로그인", null, "재인증", "위험 작업", null, ip);
            return null;
        });
    }

    /** 다시 인증을 패스키로 (등록한 관리자는 이것만) */
    public Failure stepUpPasskey(LoginAdmin me, HttpSession s, String credential, String ip) {
        return actor.run(me.adminId(), ip, () -> {
            AdminMapper.AdminLoginRow a = admins.lockForLogin(me.adminId());
            if (a == null || !"재직".equals(a.adminStatus())) return new Failure("ADMIN_INACTIVE", "쓸 수 없는 계정입니다.");
            if (!passkeys.verify(s, PasskeyService.Purpose.STEP_UP, a.adminId(), credential)) return fail(a, ip, "재인증오류", "패스키를 확인하지 못했습니다.", true);
            if (a.loginFailCount() > 0) admins.setLoginFail(a.adminId(), 0);
            admins.insertLog(a.adminId(), "로그인", null, "재인증", "위험 작업", null, ip);
            return null;
        });
    }

    /** 로컬 개발·시험: 지금 6자리 (인증 앱 대신). 운영은 null */
    public String devCodeFor(String adminId) {
        if (!exposeCode) return null;
        AdminMapper.AdminLoginRow a = admins.lockForLogin(adminId);
        if (a == null || a.otpSecretEnc() == null) return null;
        // 같은 30초 번호를 두 번 못 쓰게 해 둔 서버(데모)는 로그인에 쓴 번호를 또 주면 틀림 → 다음 구간 번호 (받는 범위 안)
        long step = Totp.stepOf(Instant.now());
        if (replayGuard && a.otpLastStep() != null && a.otpLastStep() >= step) step = a.otpLastStep() + 1;
        return Totp.code(crypto.decrypt(a.otpSecretEnc(), CipherBinding.adminOtp(a.adminId())), step);
    }

    public void logout(String adminId, String ip) {
        actor.run(adminId, ip, () -> {
            admins.insertLog(adminId, "로그아웃", null, null, null, null, ip);
        });
    }
}

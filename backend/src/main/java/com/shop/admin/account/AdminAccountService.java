package com.shop.admin.account;

import com.shop.admin.AdminActor;
import com.shop.admin.AdminAuthService;
import com.shop.admin.AdminMapper;
import com.shop.admin.LoginAdmin;
import com.shop.common.AppException;
import com.shop.common.NotFoundException;
import com.shop.common.Phones;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Service;

import java.time.LocalDateTime;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;

/**
 * 관리자 계정·권한 (메뉴 '관리자', 2026-12-17). 보기 = 조회, 바꾸기 = 처리.
 * - 새 계정은 임시 비밀번호로 시작 → 첫 로그인 때 인증 앱 등록 + 본인 비밀번호로 바꿈
 * - 권한·상태 변경과 계정 생성 기록은 DB 트리거가 남김 (이유는 @admin_reason으로 같이). 비밀번호·인증 앱 초기화·이름 수정은 여기서 기록
 * - 자기 자신은 상태·권한·초기화를 못 함 (실수로 스스로 잠그지 않게, 자기 비밀번호는 '내 비밀번호'에서)
 * - 계정·권한을 관리할 수 있는 사람(재직 + 관리자 처리)이 한 명은 남게
 * - 바뀐 권한·상태는 그 관리자의 다음 요청부터 바로 반영 (AdminSessionGuard)
 */
@Service
@RequiredArgsConstructor
public class AdminAccountService {

    public static final List<String> MENUS = List.of("주문", "결제", "배송", "상품", "회원", "알림", "통계", "손익통계", "비용관리", "관리자");
    public static final List<String> LOG_TYPES = List.of("로그인", "로그인실패", "로그아웃", "조회", "다운로드", "등록", "수정", "취소", "인쇄",
            "권한부여", "권한변경", "권한회수", "상태변경", "계정생성");
    private static final Set<String> LEVELS = Set.of("조회", "처리");
    private static final String MENU = "관리자";

    private final AdminAccountMapper mapper;
    private final AdminMapper admins;
    private final AdminActor actor;
    private final PasswordEncoder passwordEncoder;
    private final com.shop.admin.passkey.PasskeyMapper passkeys;

    public record Account(String adminId, String adminName, String adminPhone, String adminStatus, int loginFailCount,
                          LocalDateTime lastLoginAt, LocalDateTime retiredAt, boolean otpEnabled, LocalDateTime otpEnabledAt,
                          boolean tempPassword, LocalDateTime createdAt, String createdBy, Map<String, String> menus, boolean stale) {
        static Account of(AdminAccountMapper.Row r) {
            return new Account(r.adminId(), r.adminName(), r.adminPhone(), r.adminStatus(), r.loginFailCount(), r.lastLoginAt(), r.retiredAt(),
                    r.otpEnabledAt() != null, r.otpEnabledAt(), "Y".equals(r.passwordTempYn()), r.createdAt(), r.createdBy(),
                    LoginAdmin.menusOf(r.menus()), r.stale());
        }
    }

    public record ListView(List<Account> rows, List<String> menus, boolean canDo) {
    }

    public ListView list(LoginAdmin a) {
        a.requireView(MENU);
        return new ListView(mapper.list().stream().map(Account::of).toList(), MENUS, a.canDo(MENU));
    }

    public record NewAccount(String adminId, String name, String phone, String password, Map<String, String> menus) {
    }

    public String create(LoginAdmin a, NewAccount b, String ip) {
        a.requireDo(MENU);
        String id = b.adminId() == null ? "" : b.adminId().trim();
        if (!id.matches("[a-z][a-z0-9_]{3,19}")) throw bad("ADMIN_ID_FORMAT", "관리자 아이디는 영문 소문자로 시작하는 4~20자 (소문자·숫자·_)입니다.");
        if ("system".equalsIgnoreCase(id)) throw bad("ADMIN_ID_TAKEN", "쓸 수 없는 아이디입니다.");
        String name = required(b.name(), "이름", 50);
        String phone = phone(b.phone());
        AdminAuthService.checkPasswordRule(b.password(), id);
        Map<String, String> menus = menus(b.menus());
        return actor.run(a.adminId(), ip, () -> {
            if (mapper.exists(id) > 0) throw bad("ADMIN_ID_TAKEN", "이미 있는 아이디입니다 (퇴사한 계정의 아이디도 다시 쓸 수 없음).");
            mapper.insert(id, name, phone, passwordEncoder.encode(b.password()), a.adminId());   // 계정생성 기록은 DB가
            menus.forEach((m, lv) -> mapper.insertMenu(id, m, lv));                              // 권한부여 기록도 DB가
            return id;
        });
    }

    public record Profile(String name, String phone) {
    }

    public void updateProfile(LoginAdmin a, String id, Profile b, String ip) {
        a.requireDo(MENU);
        String name = required(b.name(), "이름", 50);
        String phone = phone(b.phone());
        actor.run(a.adminId(), ip, () -> {
            AdminAccountMapper.Row r = target(id);
            if (r.adminStatus().equals("퇴사")) throw bad("ADMIN_RETIRED", "퇴사한 계정은 고칠 수 없습니다.");
            mapper.updateProfile(id, name, phone, a.adminId());
            admins.insertTargetLog(a.adminId(), "수정", MENU, id, "관리자정보", id, r.adminName(), name, null, ip);
        });
    }

    /** 권한을 이 목록대로 맞춤 (없는 메뉴는 회수). 바꿀 것만 바꿔서 기록도 바뀐 것만 */
    public void setMenus(LoginAdmin a, String id, Map<String, String> wanted, String reason, String ip) {
        a.requireDo(MENU);
        if (id.equals(a.adminId())) throw bad("ADMIN_SELF", "자기 권한은 바꿀 수 없습니다. 다른 관리자에게 요청해 주세요.");
        if (blankToNull(reason) == null) throw bad("REASON_REQUIRED", "권한을 바꾸는 이유를 적어 주세요.");
        Map<String, String> next = menus(wanted);
        actor.run(a.adminId(), ip, () -> {
            AdminAccountMapper.Row r = target(id);
            if (!r.adminStatus().equals("재직")) throw bad("ADMIN_NOT_ACTIVE", r.adminStatus() + " 상태인 계정에는 권한을 줄 수 없습니다 (재직만).");
            Map<String, String> now = LoginAdmin.menusOf(r.menus());
            if ("처리".equals(now.get(MENU)) && !"처리".equals(next.get(MENU)) && mapper.countOtherManagers(id) == 0) {
                throw bad("ADMIN_LAST_MANAGER", "계정·권한을 관리할 수 있는 마지막 관리자라 '관리자' 처리 권한을 뺄 수 없습니다.");
            }
            admins.setReason(blankToNull(reason));
            for (String m : MENUS) {
                String before = now.get(m), after = next.get(m);
                if (before == null && after != null) mapper.insertMenu(id, m, after);
                else if (before != null && after == null) mapper.deleteMenu(id, m);
                else if (before != null && !before.equals(after)) mapper.updateMenu(id, m, after);
            }
        });
    }

    /** 재직 ↔ 휴직, 잠금 → 재직(풀기), 무엇이든 → 퇴사 (되돌릴 수 없음, 권한은 DB가 모두 거둠) */
    public void setStatus(LoginAdmin a, String id, String status, String reason, String ip) {
        a.requireDo(MENU);
        if (id.equals(a.adminId())) throw bad("ADMIN_SELF", "자기 계정 상태는 바꿀 수 없습니다.");
        if (!List.of("재직", "휴직", "잠금", "퇴사").contains(status)) throw bad("ADMIN_STATUS", "상태는 재직·휴직·잠금·퇴사 중 하나입니다.");
        String why = blankToNull(reason);
        if (!status.equals("재직") && why == null) throw bad("REASON_REQUIRED", status + "(으)로 바꾸는 이유를 적어 주세요.");
        actor.run(a.adminId(), ip, () -> {
            AdminAccountMapper.Row r = target(id);
            if (r.adminStatus().equals("퇴사")) throw bad("ADMIN_RETIRED", "퇴사한 계정은 되돌릴 수 없습니다. 새 계정을 만들어 주세요.");
            if (r.adminStatus().equals(status)) throw bad("ADMIN_SAME_STATUS", "이미 " + status + " 상태입니다.");
            boolean manager = "처리".equals(LoginAdmin.menusOf(r.menus()).get(MENU));
            if (manager && !status.equals("재직") && mapper.countOtherManagers(id) == 0) {
                throw bad("ADMIN_LAST_MANAGER", "계정·권한을 관리할 수 있는 마지막 관리자라 " + status + "(으)로 바꿀 수 없습니다.");
            }
            admins.setReason(why);
            mapper.setStatus(id, status, a.adminId());   // 상태변경(+ 퇴사면 권한회수) 기록은 DB가
        });
    }

    /** 임시 비밀번호로 바꿈 → 그 관리자는 로그인이 끊기고, 다음 로그인 때 새 비밀번호를 정해야 함 */
    public void resetPassword(LoginAdmin a, String id, String password, String reason, String ip) {
        a.requireDo(MENU);
        if (id.equals(a.adminId())) throw bad("ADMIN_SELF", "자기 비밀번호는 '내 비밀번호'에서 바꿔 주세요.");
        AdminAuthService.checkPasswordRule(password, id);
        String why = required(reason, "초기화 이유", 500);
        actor.run(a.adminId(), ip, () -> {
            AdminAccountMapper.Row r = target(id);
            if (r.adminStatus().equals("퇴사")) throw bad("ADMIN_RETIRED", "퇴사한 계정입니다.");
            mapper.resetPassword(id, passwordEncoder.encode(password), a.adminId());
            admins.insertTargetLog(a.adminId(), "수정", MENU, id, "비밀번호", id, null, "임시 비밀번호", why, ip);
        });
    }

    /** 휴대폰을 바꾸거나 잃어버림 → 인증 앱 등록을 지움. 그 관리자는 로그인이 끊기고 다음 로그인 때 새로 등록 */
    public void resetOtp(LoginAdmin a, String id, String reason, String ip) {
        a.requireDo(MENU);
        if (id.equals(a.adminId())) throw bad("ADMIN_SELF", "자기 인증 앱은 초기화할 수 없습니다. 다른 관리자에게 요청해 주세요.");
        String why = required(reason, "초기화 이유", 500);
        actor.run(a.adminId(), ip, () -> {
            AdminAccountMapper.Row r = target(id);
            if (r.otpEnabledAt() == null) throw bad("OTP_NOT_SET", "아직 인증 앱을 등록하지 않은 계정입니다.");
            mapper.resetOtp(id, a.adminId());
            passkeys.deleteAll(id);   // 인증 앱과 같이: 잃어버린 기기의 패스키로 못 들어오게
            admins.insertTargetLog(a.adminId(), "수정", MENU, id, "2차인증", id, "등록", "초기화", why, ip);
        });
    }

    // ── 작업 기록

    public record LogPage(List<AdminAccountMapper.LogRow> rows, int total, int page, int size, List<String> types, List<String> menus) {
    }

    public LogPage logs(LoginAdmin a, AdminAccountMapper.LogFilter f, int page, String ip) {
        a.requireView(MENU);
        int size = 50, p = Math.max(1, page);
        AdminAccountMapper.LogFilter clean = new AdminAccountMapper.LogFilter(blankToNull(f.adminId()), blankToNull(f.targetAdminId()),
                blankToNull(f.type()), blankToNull(f.menu()), f.from(), f.to(), blankToNull(f.q()));
        if (clean.from() != null && clean.to() != null && clean.from().isAfter(clean.to())) throw bad("DATE_RANGE", "시작일이 끝일보다 늦습니다.");
        int total = mapper.countLogs(clean);
        List<AdminAccountMapper.LogRow> rows = mapper.logs(clean, (p - 1) * size, size);
        // 기록을 본 것도 기록 (누가 누구의 기록을 봤는지)
        actor.run(a.adminId(), ip, () -> {
            admins.insertLog(a.adminId(), "조회", MENU, "관리자기록", clean.adminId(), rows.size(), ip);
        });
        return new LogPage(rows, total, p, size, LOG_TYPES, MENUS);
    }

    // ── 도움

    private AdminAccountMapper.Row target(String id) {
        AdminAccountMapper.Row r = mapper.lock(id);
        if (r == null) throw new NotFoundException("관리자 계정을 찾을 수 없습니다.");
        return r;
    }

    private static Map<String, String> menus(Map<String, String> raw) {
        Map<String, String> out = new LinkedHashMap<>();
        if (raw != null) {
            raw.forEach((m, lv) -> {
                if (lv == null || lv.isBlank()) return;
                if (!MENUS.contains(m)) throw bad("MENU_UNKNOWN", "없는 메뉴입니다: " + m);
                if (!LEVELS.contains(lv)) throw bad("MENU_LEVEL", "권한은 조회·처리 중 하나입니다.");
                out.put(m, lv);
            });
        }
        return out;
    }

    private static String phone(String raw) {
        return raw == null || raw.isBlank() ? null : Phones.normalize(raw);
    }

    private static String required(String v, String what, int max) {
        String t = v == null ? "" : v.trim();
        if (t.isEmpty()) throw bad("REQUIRED", what + "을(를) 입력해 주세요.");
        if (t.length() > max) throw bad("TOO_LONG", what + "은(는) " + max + "자까지입니다.");
        return t;
    }

    private static String blankToNull(String s) {
        return s == null || s.isBlank() ? null : s.trim();
    }

    private static AppException bad(String code, String message) {
        return new AppException(HttpStatus.BAD_REQUEST, code, message);
    }
}

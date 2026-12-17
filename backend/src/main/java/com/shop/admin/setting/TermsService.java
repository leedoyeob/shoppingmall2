package com.shop.admin.setting;

import com.shop.admin.AdminActor;
import com.shop.admin.AdminMapper;
import com.shop.admin.LoginAdmin;
import com.shop.common.AppException;
import com.shop.common.NotFoundException;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.support.TransactionTemplate;

import java.time.LocalDate;
import java.time.LocalDateTime;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/**
 * 약관 (메뉴 '회원', 2026-12-17). 고칠 때마다 새 버전: 작성중 → 시행예정(시행일 전, 고객에게 미리 보임) → 시행중 → 종료.
 * 시행일이 되면 새 버전이 시행중, 같은 종류의 앞 버전은 종료 (SettingJobs가 1분마다, 지금 시행이면 바로).
 * 시행된 약관은 고칠 수 없음 (누가 어느 버전에 동의했는지가 남아야 해서). 한 종류에 작성중·시행예정은 한 개만.
 * 필수 여부는 종류로 정함: 이용약관·개인정보·주문고지 = 필수, 쇼핑정보 수신 = 선택.
 */
@Service
@RequiredArgsConstructor
public class TermsService {

    public static final Map<String, String> TYPES = new LinkedHashMap<>();

    static {
        TYPES.put("이용약관", "Y");
        TYPES.put("개인정보", "Y");
        TYPES.put("쇼핑정보 수신", "N");
        TYPES.put("주문고지", "Y");
    }

    private static final String MENU = "회원";

    private final SettingMapper mapper;
    private final AdminMapper admins;
    private final AdminActor actor;
    private final TransactionTemplate tx;

    public record View(List<SettingMapper.Terms> rows, List<String> types, boolean canDo) {
    }

    public View list(LoginAdmin a) {
        a.requireView(MENU);
        return new View(mapper.terms(), List.copyOf(TYPES.keySet()), a.canDo(MENU));
    }

    public SettingMapper.TermsFull detail(LoginAdmin a, long id) {
        a.requireView(MENU);
        SettingMapper.TermsFull t = tx.execute(s -> mapper.lockTerms(id));
        if (t == null) throw new NotFoundException("약관을 찾을 수 없습니다.");
        return t;
    }

    public long create(LoginAdmin a, String type, String content, LocalDate effective, String ip) {
        a.requireDo(MENU);
        if (!TYPES.containsKey(type)) throw bad("TERMS_TYPE", "약관 종류는 " + String.join("·", TYPES.keySet()) + " 중 하나입니다.");
        String body = content(content);
        LocalDateTime when = effective == null ? LocalDate.now().plusDays(7).atStartOfDay() : future(effective);
        return actor.run(a.adminId(), ip, () -> {
            int max = mapper.lockTermsType(type);
            if (!mapper.termsOf(type, List.of("작성중", "시행예정")).isEmpty()) {
                throw bad("TERMS_OPEN", type + "에 작성 중이거나 시행 예정인 버전이 이미 있습니다. 그 버전을 고치거나 지운 뒤 만들어 주세요.");
            }
            SettingMapper.TermsForm f = new SettingMapper.TermsForm();
            f.setTermsType(type);
            f.setTermsVersion(max + 1);
            f.setRequiredYn(TYPES.get(type));
            f.setTermsContent(body);
            f.setEffectiveDate(when);
            mapper.insertTerms(f, a.adminId());
            admins.insertTargetLog(a.adminId(), "등록", MENU, null, "약관", type + " v" + f.getTermsVersion(), null, "작성중", null, ip);
            return f.getTermsId();
        });
    }

    public void update(LoginAdmin a, long id, String content, LocalDate effective, String ip) {
        a.requireDo(MENU);
        String body = content(content);
        LocalDateTime when = effective == null ? null : future(effective);
        actor.run(a.adminId(), ip, () -> {
            SettingMapper.TermsFull t = lock(id);
            if (!t.termsStatus().equals("작성중")) throw bad("TERMS_LOCKED", t.termsStatus() + "인 약관은 고칠 수 없습니다 (작성중만). 바꾸려면 새 버전을 만들어 주세요.");
            mapper.updateTermsDraft(id, body, when == null ? t.effectiveDate() : when, a.adminId());
            admins.insertTargetLog(a.adminId(), "수정", MENU, null, "약관", t.termsType() + " v" + t.termsVersion(), null, "내용 수정", null, ip);
        });
    }

    /** 시행일이 오늘 이전이거나 비어 있으면 바로 시행, 아니면 시행예정 (그날 0시에 시행) */
    public String publish(LoginAdmin a, long id, LocalDate effective, String ip) {
        a.requireDo(MENU);
        return actor.run(a.adminId(), ip, () -> {
            SettingMapper.TermsFull t = lock(id);
            if (!t.termsStatus().equals("작성중")) throw bad("TERMS_STATE", "작성중인 약관만 시행할 수 있습니다 (지금 " + t.termsStatus() + ").");
            mapper.lockTermsType(t.termsType());
            LocalDate day = effective != null ? effective : t.effectiveDate().toLocalDate();
            if (day.isBefore(LocalDate.now())) day = LocalDate.now();
            String status;
            if (!day.isAfter(LocalDate.now())) {
                mapper.setTermsStatus(id, "작성중", "시행중", LocalDateTime.now().withNano(0), a.adminId());
                mapper.endCurrentTerms(t.termsType(), id, a.adminId());
                status = "시행중";
            } else {
                mapper.setTermsStatus(id, "작성중", "시행예정", day.atStartOfDay(), a.adminId());
                status = "시행예정";
            }
            admins.insertTargetLog(a.adminId(), "수정", MENU, null, "약관", t.termsType() + " v" + t.termsVersion(), "작성중", status, null, ip);
            return status;
        });
    }

    /** 시행예정을 거둬 다시 작성중으로 */
    public void unpublish(LoginAdmin a, long id, String ip) {
        a.requireDo(MENU);
        actor.run(a.adminId(), ip, () -> {
            SettingMapper.TermsFull t = lock(id);
            if (!t.termsStatus().equals("시행예정")) throw bad("TERMS_STATE", "시행예정인 약관만 거둘 수 있습니다 (지금 " + t.termsStatus() + ").");
            mapper.setTermsStatus(id, "시행예정", "작성중", null, a.adminId());
            admins.insertTargetLog(a.adminId(), "수정", MENU, null, "약관", t.termsType() + " v" + t.termsVersion(), "시행예정", "작성중", null, ip);
        });
    }

    public void delete(LoginAdmin a, long id, String ip) {
        a.requireDo(MENU);
        actor.run(a.adminId(), ip, () -> {
            SettingMapper.TermsFull t = lock(id);
            if (!t.termsStatus().equals("작성중") || t.agreementCount() > 0) throw bad("TERMS_STATE", "작성중이고 동의한 사람이 없는 약관만 지울 수 있습니다.");
            mapper.deleteTermsDraft(id);
            admins.insertTargetLog(a.adminId(), "취소", MENU, null, "약관", t.termsType() + " v" + t.termsVersion(), "작성중", "삭제", null, ip);
        });
    }

    /** 시행일이 된 시행예정을 시행중으로 (앞 버전은 종료). SettingJobs가 1분마다 */
    public int activateDue() {
        int n = 0;
        for (SettingMapper.TermsFull due : mapper.dueTerms()) {
            Integer done = tx.execute(s -> {
                mapper.lockTermsType(due.termsType());
                SettingMapper.TermsFull t = mapper.lockTerms(due.termsId());
                if (t == null || !t.termsStatus().equals("시행예정") || t.effectiveDate().isAfter(LocalDateTime.now())) return 0;
                mapper.setTermsStatus(t.termsId(), "시행예정", "시행중", null, "SYSTEM");
                mapper.endCurrentTerms(t.termsType(), t.termsId(), "SYSTEM");
                return 1;
            });
            n += done == null ? 0 : done;
        }
        return n;
    }

    // ── 고객 안내

    public record Public(String type, SettingMapper.TermsFull current, SettingMapper.TermsFull upcoming, List<Integer> versions) {
    }

    public Public publicView(String type, Integer version) {
        if (!TYPES.containsKey(type)) throw new NotFoundException("없는 약관입니다.");
        List<SettingMapper.TermsFull> all = mapper.termsOf(type, List.of("시행중", "시행예정", "종료"));
        SettingMapper.TermsFull current = all.stream().filter(t -> t.termsStatus().equals("시행중")).findFirst().orElse(null);
        SettingMapper.TermsFull upcoming = all.stream().filter(t -> t.termsStatus().equals("시행예정")).findFirst().orElse(null);
        if (version != null) {
            current = all.stream().filter(t -> t.termsVersion() == version).findFirst().orElseThrow(() -> new NotFoundException("없는 버전입니다."));
        }
        return new Public(type, current, upcoming, all.stream().filter(t -> !t.termsStatus().equals("시행예정")).map(SettingMapper.TermsFull::termsVersion).toList());
    }

    private SettingMapper.TermsFull lock(long id) {
        SettingMapper.TermsFull t = mapper.lockTerms(id);
        if (t == null) throw new NotFoundException("약관을 찾을 수 없습니다.");
        return t;
    }

    private static String content(String c) {
        String t = c == null ? "" : c.strip();
        if (t.length() < 20) throw bad("TERMS_CONTENT", "약관 내용은 20자 이상입니다.");
        if (t.length() > 200_000) throw bad("TERMS_CONTENT", "약관 내용은 20만 자까지입니다.");
        return t;
    }

    private static LocalDateTime future(LocalDate d) {
        if (d.isBefore(LocalDate.now())) throw bad("TERMS_DATE", "시행일은 오늘 이후로 골라 주세요.");
        if (d.isAfter(LocalDate.now().plusYears(1))) throw bad("TERMS_DATE", "시행일은 1년 안으로 골라 주세요.");
        return d.atStartOfDay();
    }

    private static AppException bad(String code, String message) {
        return new AppException(HttpStatus.BAD_REQUEST, code, message);
    }
}

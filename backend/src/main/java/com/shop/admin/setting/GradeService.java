package com.shop.admin.setting;

import com.shop.admin.AdminActor;
import com.shop.admin.AdminMapper;
import com.shop.admin.LoginAdmin;
import com.shop.common.AppException;
import com.shop.common.NotFoundException;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.support.TransactionTemplate;

import java.math.BigDecimal;
import java.math.RoundingMode;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.HashSet;
import java.util.List;
import java.util.Set;

/**
 * 회원 등급 기준 (메뉴 '회원', 2026-12-17). 등급 = 최근 N개월 구매확정 금액이 기준 이상인 가장 높은 등급 (뷰 V_MEMBER_GRADE_BASIS).
 * 지켜야 할 것: 쓰는 등급 중 가장 낮은 등급은 기준 0원(가입하면 이 등급), 순서가 높을수록 기준 금액이 커야 함, 쓰는 등급이 하나는 있어야 함.
 * 할인율·무료배송은 고친 뒤 주문부터 바로 적용. 회원 등급 자체는 매일 밤 갱신(또는 '지금 다시 계산').
 */
@Slf4j
@Service
@RequiredArgsConstructor
public class GradeService {

    private static final String MENU = "회원";

    private final SettingMapper mapper;
    private final AdminMapper admins;
    private final AdminActor actor;
    private final TransactionTemplate tx;

    public record View(List<SettingMapper.Grade> grades, int changeCount, boolean canDo) {
    }

    public View list(LoginAdmin a) {
        a.requireView(MENU);
        return new View(mapper.grades(false), mapper.gradeChangeCount(), a.canDo(MENU));
    }

    /** gradeId가 없으면 새 등급 */
    public long save(LoginAdmin a, SettingMapper.GradeForm f, String ip) {
        a.requireDo(MENU);
        clean(f);
        return actor.run(a.adminId(), ip, () -> {
            List<SettingMapper.Grade> now = mapper.lockGrades();
            SettingMapper.Grade before = f.getGradeId() == null ? null
                    : now.stream().filter(g -> g.gradeId() == f.getGradeId()).findFirst().orElseThrow(() -> new NotFoundException("등급을 찾을 수 없습니다."));
            checkWhole(now, f);
            if (before == null) {
                mapper.insertGrade(f, a.adminId());
                admins.insertTargetLog(a.adminId(), "등록", MENU, null, "회원등급", f.getGradeName(), null, summary(f), null, ip);
            } else {
                mapper.updateGrade(f, a.adminId());
                admins.insertTargetLog(a.adminId(), "수정", MENU, null, "회원등급", f.getGradeName(), summary(before), summary(f), null, ip);
            }
            return f.getGradeId();
        });
    }

    /** 관리자 '지금 다시 계산' (밤에 하는 갱신을 바로) */
    public int applyNow(LoginAdmin a, String ip) {
        a.requireDo(MENU);
        int n = applyChanges();
        actor.run(a.adminId(), ip, () -> {
            admins.insertTargetLog(a.adminId(), "수정", MENU, null, "회원등급", "등급 다시 계산", null, n + "명 바뀜", null, ip);
        });
        return n;
    }

    /** 바꿔야 하는 회원의 등급을 바꾸고 회원기록(등급변경)을 남김. 한 명씩 짧은 트랜잭션, 그 사이 등급이 바뀌었으면 건너뜀 */
    public int applyChanges() {
        int moved = 0;
        for (int round = 0; round < 40; round++) {
            List<SettingMapper.GradeChange> list = mapper.gradeChanges(500);
            if (list.isEmpty()) break;
            int before = moved;
            for (SettingMapper.GradeChange c : list) {
                Integer n = tx.execute(s -> {
                    if (mapper.moveGrade(c.memberId(), c.fromGradeId(), c.toGradeId()) != 1) return 0;
                    mapper.insertGradeHistory(c.memberId(), c.fromName(), c.toName());
                    return 1;
                });
                moved += n == null ? 0 : n;
            }
            if (moved == before) break;   // 더 바뀌는 것이 없음 (동시에 다른 곳이 바꾸는 중)
        }
        return moved;
    }

    private static void clean(SettingMapper.GradeForm f) {
        String name = f.getGradeName() == null ? "" : f.getGradeName().trim();
        if (name.isEmpty() || name.length() > 30) throw bad("GRADE_NAME", "등급 이름은 1~30자입니다.");
        f.setGradeName(name);
        if (!List.of("사용", "사용중지").contains(f.getGradeStatus())) throw bad("GRADE_STATUS", "상태는 사용·사용중지 중 하나입니다.");
        if (f.getGradeLevel() < 1 || f.getGradeLevel() > 99) throw bad("GRADE_LEVEL", "등급 순서는 1~99입니다 (높을수록 좋은 등급).");
        if (f.getEvalMonths() < 1 || f.getEvalMonths() > 24) throw bad("GRADE_MONTHS", "산정 기간은 1~24개월입니다.");
        if (f.getUpgradeAmount() < 0 || f.getUpgradeAmount() > 1_000_000_000L) throw bad("GRADE_AMOUNT", "기준 금액은 0원~10억 원입니다.");
        f.setPointRate(rate(f.getPointRate(), "적립률", 20));
        f.setDiscountRate(rate(f.getDiscountRate(), "할인율", 50));
        if (!List.of("Y", "N").contains(f.getFreeShippingYn())) throw bad("GRADE_FREE", "무료배송은 Y·N 중 하나입니다.");
    }

    private static BigDecimal rate(BigDecimal v, String what, int max) {
        if (v == null || v.signum() < 0 || v.compareTo(BigDecimal.valueOf(max)) > 0) throw bad("GRADE_RATE", what + "은 0~" + max + "%입니다.");
        if (v.scale() > 2 && v.setScale(2, RoundingMode.DOWN).compareTo(v) != 0) throw bad("GRADE_RATE", what + "은 소수 둘째 자리까지입니다.");
        return v.setScale(2, RoundingMode.DOWN);
    }

    /** 바꾼 뒤 전체 등급이 규칙에 맞는지 (가장 낮은 사용 등급 = 0원, 위로 갈수록 기준 금액 증가, 이름·순서 겹침 없음) */
    private static void checkWhole(List<SettingMapper.Grade> now, SettingMapper.GradeForm f) {
        record G(Long id, String name, String status, int level, long amount) {
        }
        List<G> all = new ArrayList<>();
        for (SettingMapper.Grade g : now) {
            if (f.getGradeId() != null && g.gradeId() == f.getGradeId()) continue;
            all.add(new G(g.gradeId(), g.gradeName(), g.gradeStatus(), g.gradeLevel(), g.upgradeAmount()));
        }
        Set<String> names = new HashSet<>();
        Set<Integer> levels = new HashSet<>();
        for (G g : all) {
            names.add(g.name());
            levels.add(g.level());
        }
        if (names.contains(f.getGradeName())) throw bad("GRADE_NAME_TAKEN", "같은 이름의 등급이 이미 있습니다.");
        if (levels.contains(f.getGradeLevel())) throw bad("GRADE_LEVEL_TAKEN", "등급 순서 " + f.getGradeLevel() + "은(는) 다른 등급이 쓰고 있습니다.");
        all.add(new G(f.getGradeId(), f.getGradeName(), f.getGradeStatus(), f.getGradeLevel(), f.getUpgradeAmount()));
        List<G> used = all.stream().filter(g -> g.status().equals("사용")).sorted(Comparator.comparingInt(G::level)).toList();
        if (used.isEmpty()) throw bad("GRADE_NONE", "쓰는 등급이 하나는 있어야 합니다.");
        if (used.getFirst().amount() != 0) {
            throw bad("GRADE_BASE", "쓰는 등급 중 가장 낮은 등급(" + used.getFirst().name() + ")의 기준 금액은 0원이어야 합니다 (가입하면 이 등급).");
        }
        for (int i = 1; i < used.size(); i++) {
            if (used.get(i).amount() <= used.get(i - 1).amount()) {
                throw bad("GRADE_ORDER", used.get(i).name() + "의 기준 금액은 아래 등급(" + used.get(i - 1).name() + ")보다 커야 합니다.");
            }
        }
    }

    private static String summary(SettingMapper.Grade g) {
        return cut(g.gradeName() + " " + g.gradeStatus() + " 순서" + g.gradeLevel() + " " + g.evalMonths() + "개월 " + g.upgradeAmount() + "원↑ 적립"
                + g.pointRate().stripTrailingZeros().toPlainString() + "% 할인" + g.discountRate().stripTrailingZeros().toPlainString() + "% 무료배송" + g.freeShippingYn());
    }

    private static String summary(SettingMapper.GradeForm g) {
        return cut(g.getGradeName() + " " + g.getGradeStatus() + " 순서" + g.getGradeLevel() + " " + g.getEvalMonths() + "개월 " + g.getUpgradeAmount() + "원↑ 적립"
                + g.getPointRate().stripTrailingZeros().toPlainString() + "% 할인" + g.getDiscountRate().stripTrailingZeros().toPlainString() + "% 무료배송" + g.getFreeShippingYn());
    }

    static String cut(String s) {
        return s.length() <= 100 ? s : s.substring(0, 100);
    }

    private static AppException bad(String code, String message) {
        return new AppException(HttpStatus.BAD_REQUEST, code, message);
    }
}

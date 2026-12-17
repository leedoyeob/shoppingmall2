package com.shop.admin.setting;

import com.shop.admin.AdminActor;
import com.shop.admin.AdminMapper;
import com.shop.admin.LoginAdmin;
import com.shop.common.AppException;
import com.shop.common.NotFoundException;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;

import java.time.LocalDateTime;
import java.util.ArrayList;
import java.util.List;

/**
 * 배송비 정책 (메뉴 '배송', 2026-12-17). 기존 행은 고치지 않고 바꿀 때마다 새 행 (적용시작일시가 지난 것 중 최신을 씀 —
 * 지난 주문이 그때의 배송비로 계산됐다는 것이 남음). 적용 시작을 미래로 하면 예약, 시작 전이면 지울 수 있음.
 * 제주·도서산간 = 우편번호 구간마다 추가 배송비(보낼 때)·추가 반품비(회수할 때). 구간을 멈출 때는 0원인 새 행.
 */
@Service
@RequiredArgsConstructor
public class ShippingPolicyService {

    private static final String MENU = "배송";
    private static final long MAX_FEE = 100_000;

    private final SettingMapper mapper;
    private final AdminMapper admins;
    private final AdminActor actor;

    public record View(SettingMapper.Policy base, List<SettingMapper.Policy> areas, List<SettingMapper.Policy> scheduled,
                       List<SettingMapper.Policy> history, boolean canDo) {
    }

    public View view(LoginAdmin a) {
        a.requireView(MENU);
        return new View(mapper.currentBase(), mapper.currentAreas(false), mapper.scheduled(), mapper.policyHistory(40), a.canDo(MENU));
    }

    public long saveBase(LoginAdmin a, SettingMapper.PolicyForm f, String ip) {
        a.requireDo(MENU);
        f.setPolicyType("기본");
        f.setBaseFee(fee(f.getBaseFee(), "기본 배송비"));
        f.setReturnFee(fee(f.getReturnFee(), "반품 배송비(편도)"));
        f.setExchangeFee(fee(f.getExchangeFee(), "교환 배송비(왕복)"));
        if (f.getFreeThreshold() == null || f.getFreeThreshold() < 0 || f.getFreeThreshold() > 10_000_000) throw bad("FEE", "무료배송 기준 금액은 0원~1,000만 원입니다 (0원이면 늘 무료).");
        String zip = f.getReturnZipcode() == null ? "" : f.getReturnZipcode().trim();
        if (!zip.matches("\\d{5}")) throw bad("ZIPCODE", "반품지 우편번호는 숫자 5자리입니다.");
        f.setReturnZipcode(zip);
        f.setReturnAddress(text(f.getReturnAddress(), "반품지 주소", 200, true));
        f.setReturnReceiver(text(f.getReturnReceiver(), "반품지 받는 곳", 50, true));
        String phone = f.getReturnPhone() == null ? "" : f.getReturnPhone().trim();
        if (!phone.matches("[0-9][0-9-]{6,18}[0-9]")) throw bad("PHONE", "반품지 연락처는 숫자·하이픈으로 적어 주세요 (예 1588-0000).");
        f.setReturnPhone(phone);
        f.setShippingGuide(text(f.getShippingGuide(), "배송 안내", 2000, false));
        f.setReturnGuide(text(f.getReturnGuide(), "반품 안내", 2000, false));
        f.setAppliedAt(when(f.getAppliedAt()));
        clearArea(f);
        return actor.run(a.adminId(), ip, () -> {
            mapper.lockAllPolicies();
            if (f.getAppliedAt() == null) f.setAppliedAt(mapper.immediateStart("기본", null));
            mapper.insertPolicy(f, a.adminId());
            admins.insertTargetLog(a.adminId(), "등록", MENU, null, "배송정책", "기본 #" + f.getShippingPolicyId(), null,
                    GradeService.cut("배송비 " + f.getBaseFee() + " · " + f.getFreeThreshold() + "원↑무료 · 반품 " + f.getReturnFee() + " · 교환 " + f.getExchangeFee()
                            + " · " + f.getAppliedAt() + "부터"), null, ip);
            return f.getShippingPolicyId();
        });
    }

    /** 제주·도서산간 구간 추가·변경·멈춤(0원). 같은 (종류, 시작 우편번호)면 그 구간의 새 버전 */
    public long saveArea(LoginAdmin a, SettingMapper.PolicyForm f, String ip) {
        a.requireDo(MENU);
        if (!List.of("제주", "도서산간").contains(f.getPolicyType())) throw bad("AREA_TYPE", "지역 종류는 제주·도서산간 중 하나입니다.");
        String from = f.getZipcodeFrom() == null ? "" : f.getZipcodeFrom().trim();
        String to = f.getZipcodeTo() == null ? "" : f.getZipcodeTo().trim();
        if (!from.matches("\\d{5}") || !to.matches("\\d{5}")) throw bad("ZIPCODE", "우편번호 구간은 숫자 5자리로 적어 주세요.");
        if (from.compareTo(to) > 0) throw bad("ZIPCODE", "구간 시작 우편번호가 끝보다 큽니다.");
        f.setZipcodeFrom(from);
        f.setZipcodeTo(to);
        f.setAreaName(text(f.getAreaName(), "지역 이름", 100, true));
        f.setExtraFee(fee(f.getExtraFee(), "추가 배송비"));
        f.setExtraReturnFee(fee(f.getExtraReturnFee(), "추가 반품비"));
        f.setAppliedAt(when(f.getAppliedAt()));
        f.setBaseFee(null);
        f.setFreeThreshold(null);
        f.setReturnFee(null);
        f.setExchangeFee(null);
        f.setReturnZipcode(null);
        f.setReturnAddress(null);
        f.setReturnReceiver(null);
        f.setReturnPhone(null);
        f.setShippingGuide(null);
        f.setReturnGuide(null);
        boolean stop = f.getExtraFee() == 0 && f.getExtraReturnFee() == 0;
        return actor.run(a.adminId(), ip, () -> {
            mapper.lockAllPolicies();
            List<SettingMapper.Policy> others = new ArrayList<>(mapper.currentAreas(true));
            others.addAll(mapper.scheduled().stream().filter(p -> !p.policyType().equals("기본") && (p.extraFee() > 0 || p.extraReturnFee() > 0)).toList());
            boolean exists = mapper.currentAreas(false).stream().anyMatch(p -> p.policyType().equals(f.getPolicyType()) && p.zipcodeFrom().equals(from));
            if (stop && !exists) throw bad("AREA_NONE", "멈출 구간이 없습니다 (0원은 있던 구간을 멈출 때만).");
            if (!stop) {
                for (SettingMapper.Policy p : others) {
                    boolean same = p.policyType().equals(f.getPolicyType()) && p.zipcodeFrom().equals(from);
                    if (!same && from.compareTo(p.zipcodeTo()) <= 0 && p.zipcodeFrom().compareTo(to) <= 0) {
                        throw bad("AREA_OVERLAP", "다른 구간(" + p.areaName() + " " + p.zipcodeFrom() + "~" + p.zipcodeTo() + ")과 우편번호가 겹칩니다.");
                    }
                }
            }
            if (f.getAppliedAt() == null) f.setAppliedAt(mapper.immediateStart(f.getPolicyType(), from));
            mapper.insertPolicy(f, a.adminId());
            admins.insertTargetLog(a.adminId(), "등록", MENU, null, "배송정책", f.getPolicyType() + " " + from + " #" + f.getShippingPolicyId(), null,
                    GradeService.cut(f.getAreaName() + " " + from + "~" + to + (stop ? " 멈춤" : " +" + f.getExtraFee() + " / 반품 +" + f.getExtraReturnFee())), null, ip);
            return f.getShippingPolicyId();
        });
    }

    /** 아직 시작 안 한 예약만 지움 */
    public void deleteScheduled(LoginAdmin a, long id, String ip) {
        a.requireDo(MENU);
        actor.run(a.adminId(), ip, () -> {
            SettingMapper.Policy p = mapper.lockPolicy(id);
            if (p == null) throw new NotFoundException("배송 정책을 찾을 수 없습니다.");
            if (!p.scheduled()) throw bad("POLICY_STARTED", "이미 적용이 시작된 정책은 지울 수 없습니다. 새 정책을 넣어 바꿔 주세요.");
            mapper.deleteScheduled(id);
            admins.insertTargetLog(a.adminId(), "취소", MENU, null, "배송정책", p.policyType() + " #" + id, "예약 " + p.appliedAt(), "삭제", null, ip);
        });
    }

    // ── 고객 안내

    public List<SettingMapper.Policy> publicAreas() {
        return mapper.currentAreas(true);
    }

    public SettingMapper.RemoteFee fee(String zipcode) {
        String z = zipcode == null ? "" : zipcode.trim();
        if (!z.matches("\\d{5}")) throw bad("ZIPCODE", "우편번호 5자리를 넣어 주세요.");
        return mapper.remoteFee(z);
    }

    private static void clearArea(SettingMapper.PolicyForm f) {
        f.setZipcodeFrom(null);
        f.setZipcodeTo(null);
        f.setAreaName(null);
        f.setExtraFee(null);
        f.setExtraReturnFee(null);
    }

    private static long fee(Long v, String what) {
        if (v == null || v < 0 || v > MAX_FEE) throw bad("FEE", what + "는 0원~" + String.format("%,d", MAX_FEE) + "원입니다.");
        return v;
    }

    /** 비우면 지금부터, 미래면 예약 (1년 안). 지난 시각은 받지 않음 */
    private static LocalDateTime when(LocalDateTime t) {
        if (t == null || !t.isAfter(LocalDateTime.now().plusMinutes(1))) {
            if (t != null && t.isBefore(LocalDateTime.now().minusMinutes(5))) throw bad("APPLIED_AT", "적용 시작은 지금 이후로 골라 주세요 (비우면 바로).");
            return null;
        }
        if (t.isAfter(LocalDateTime.now().plusYears(1))) throw bad("APPLIED_AT", "적용 시작은 1년 안으로 골라 주세요.");
        return t.withSecond(0).withNano(0);
    }

    private static String text(String v, String what, int max, boolean required) {
        String t = v == null ? "" : v.strip();
        if (required && t.isEmpty()) throw bad("REQUIRED", what + "을(를) 적어 주세요.");
        if (t.length() > max) throw bad("TOO_LONG", what + "은(는) " + max + "자까지입니다.");
        return t.isEmpty() ? null : t;
    }

    private static AppException bad(String code, String message) {
        return new AppException(HttpStatus.BAD_REQUEST, code, message);
    }
}

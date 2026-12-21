package com.shop.admin.delivery;

import com.shop.admin.AdminActor;
import com.shop.admin.AdminMapper;
import com.shop.admin.LoginAdmin;
import com.shop.common.AppException;
import com.shop.common.NotFoundException;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;

import java.time.LocalDate;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.stream.Collectors;

/**
 * 택배사 · 택배계약 (메뉴 '배송', 2026-12-21).
 * <ul>
 * <li>계약택배로 보내려면 그날 유효한 계약이 있어야 함 (DB 트리거). 같은 택배사의 계약 기간은 겹칠 수 없음.</li>
 * <li>새 계약을 넣으면 그 전까지 이어지던 계약은 새 계약 시작 전날로 끝냄 (같은 처리 안에서).</li>
 * <li>시작한 계약의 운임·조건은 고치지 않음 — 조건이 바뀌면 새 계약 (그 기간 비용을 그때 조건으로 볼 수 있게).
 *     시작한 계약에서 고칠 수 있는 것은 계약끝일·담당자·메모뿐. 시작 전 계약은 모두 고치거나 지울 수 있음.</li>
 * <li>계약끝일은 그 계약으로 이미 보낸 상자보다 앞으로 당길 수 없음.</li>
 * <li>택배사는 지우지 않고 사용여부 N으로 멈춤 (예전 상자가 가리킴). 택배사코드·종류는 만든 뒤 바꾸지 않음.</li>
 * </ul>
 */
@Service
@RequiredArgsConstructor
public class CarrierService {

    private static final String MENU = "배송";
    private static final long MAX_FARE = 1_000_000;
    private static final long MAX_LOSS = 100_000_000;

    private final CarrierMapper mapper;
    private final AdminMapper admins;
    private final AdminActor actor;

    public record Row(CarrierMapper.Carrier carrier, Long currentContractId, List<CarrierMapper.Contract> contracts) {
    }

    public record View(List<Row> carriers, LocalDate today, boolean canDo) {
    }

    public View view(LoginAdmin a) {
        a.requireView(MENU);
        LocalDate today = LocalDate.now();
        Map<String, List<CarrierMapper.Contract>> byCarrier = mapper.contracts().stream()
                .collect(Collectors.groupingBy(CarrierMapper.Contract::carrierCode));
        List<Row> rows = mapper.carriers().stream().map(c -> {
            List<CarrierMapper.Contract> ks = byCarrier.getOrDefault(c.carrierCode(), List.of());
            Long current = ks.stream().filter(k -> covers(k, today)).map(CarrierMapper.Contract::contractId).findFirst().orElse(null);
            return new Row(c, current, ks);
        }).toList();
        return new View(rows, today, a.canDo(MENU));
    }

    // ── 택배사

    public String addCarrier(LoginAdmin a, CarrierMapper.CarrierForm f, String ip) {
        a.requireDo(MENU);
        String code = f.getCarrierCode() == null ? "" : f.getCarrierCode().strip().toUpperCase();
        if (!code.matches("[0-9A-Z]{1,10}")) throw bad("CARRIER_CODE", "택배사코드는 영문 대문자·숫자 10자까지입니다 (배송조회 서비스의 번호, 예 04).");
        f.setCarrierCode(code);
        if (!List.of("택배", "퀵").contains(f.getCarrierType())) throw bad("CARRIER_TYPE", "종류는 택배·퀵 중 하나입니다.");
        cleanCarrier(f);
        return actor.run(a.adminId(), ip, () -> {
            if (mapper.lockCarrier(code) != null) throw bad("CARRIER_DUP", "이미 있는 택배사코드입니다: " + code);
            if (mapper.countCarrierName(f.getCarrierName(), null) > 0) throw bad("CARRIER_NAME_DUP", "같은 이름의 택배사가 이미 있습니다.");
            mapper.insertCarrier(f, a.adminId());
            admins.insertTargetLog(a.adminId(), "등록", MENU, null, "택배사", code, null,
                    cut(f.getCarrierName() + " (" + f.getCarrierType() + ")" + ("N".equals(f.getUseYn()) ? " 멈춤" : "")), null, ip);
            return code;
        });
    }

    public void saveCarrier(LoginAdmin a, String code, CarrierMapper.CarrierForm f, String ip) {
        a.requireDo(MENU);
        f.setCarrierCode(code);
        cleanCarrier(f);
        actor.run(a.adminId(), ip, () -> {
            CarrierMapper.Carrier old = mapper.lockCarrier(code);
            if (old == null) throw new NotFoundException("택배사를 찾을 수 없습니다.");
            if (mapper.countCarrierName(f.getCarrierName(), code) > 0) throw bad("CARRIER_NAME_DUP", "같은 이름의 택배사가 이미 있습니다.");
            mapper.updateCarrier(f, a.adminId());
            String before = carrierText(old.carrierName(), old.csPhone(), old.trackingUrlTemplate(), old.useYn());
            String after = carrierText(f.getCarrierName(), f.getCsPhone(), f.getTrackingUrlTemplate(), f.getUseYn());
            if (!before.equals(after)) admins.insertTargetLog(a.adminId(), "수정", MENU, null, "택배사", code, cut(before), cut(after), null, ip);
        });
    }

    // ── 택배계약

    public long addContract(LoginAdmin a, String code, CarrierMapper.ContractForm f, String ip) {
        a.requireDo(MENU);
        f.setCarrierCode(code);
        f.setContractId(null);
        cleanContract(f);
        LocalDate start = f.getStartDate();
        if (start.isAfter(LocalDate.now().plusYears(1))) throw bad("CONTRACT_START", "계약 시작일은 1년 안으로 골라 주세요.");
        return actor.run(a.adminId(), ip, () -> {
            CarrierMapper.Carrier c = mapper.lockCarrier(code);
            if (c == null) throw new NotFoundException("택배사를 찾을 수 없습니다.");
            if (!"택배".equals(c.carrierType())) throw bad("CONTRACT_QUICK", "퀵업체는 계약을 넣지 않습니다 (택배 종류만).");
            List<CarrierMapper.Contract> ks = mapper.lockContracts(code);
            // 새 계약 시작 전에 시작해서 그 뒤까지 이어지는 계약 하나는 전날로 끝냄. 그 밖에 겹치면 막음
            CarrierMapper.Contract prev = null;
            for (CarrierMapper.Contract k : ks) {
                if (!overlaps(k.startDate(), k.endDate(), start, f.getEndDate())) continue;
                if (k.startDate().isBefore(start) && prev == null) {
                    prev = k;
                } else {
                    throw bad("CONTRACT_OVERLAP", "다른 계약(#" + k.contractId() + " " + k.startDate() + "~" + (k.endDate() == null ? "" : k.endDate())
                            + ")과 기간이 겹칩니다.");
                }
            }
            if (prev != null) {
                LocalDate end = start.minusDays(1);
                LocalDate used = mapper.lastContractDispatch(code, start, prev.endDate());
                if (used != null) throw bad("CONTRACT_USED", "지금 계약(#" + prev.contractId() + ")으로 " + used + "에 보낸 상자가 있어 그 전에 새 계약을 시작할 수 없습니다. "
                        + "새 계약 시작일을 " + used.plusDays(1) + " 이후로 골라 주세요.");
                mapper.setEndDate(prev.contractId(), end, a.adminId());
                admins.insertTargetLog(a.adminId(), "수정", MENU, null, "택배계약", code + " #" + prev.contractId(),
                        "계약끝일 " + (prev.endDate() == null ? "없음" : prev.endDate()), "계약끝일 " + end + " (새 계약 시작)", null, ip);
            }
            mapper.insertContract(f, a.adminId());
            admins.insertTargetLog(a.adminId(), "등록", MENU, null, "택배계약", code + " #" + f.getContractId(), null, cut(contractText(f)), null, ip);
            return f.getContractId();
        });
    }

    public void saveContract(LoginAdmin a, long id, CarrierMapper.ContractForm f, String ip) {
        a.requireDo(MENU);
        cleanContract(f);
        actor.run(a.adminId(), ip, () -> {
            CarrierMapper.Contract old = findLocked(id);
            f.setContractId(id);
            f.setCarrierCode(old.carrierCode());
            LocalDate today = LocalDate.now();
            boolean started = !old.startDate().isAfter(today);
            if (started) {
                if (!f.getStartDate().equals(old.startDate()) || !sameTerms(old, f)) {
                    throw bad("CONTRACT_STARTED", "이미 시작한 계약의 시작일·운임·조건은 바꿀 수 없습니다. 조건이 바뀌면 새 계약을 넣어 주세요 (계약끝일·담당자·메모만 고칠 수 있음).");
                }
            } else if (f.getStartDate().isBefore(today)) {
                throw bad("CONTRACT_START", "시작 전 계약의 시작일은 오늘 이후로만 옮길 수 있습니다.");
            }
            for (CarrierMapper.Contract k : mapper.lockContracts(old.carrierCode())) {
                if (k.contractId() != id && overlaps(k.startDate(), k.endDate(), f.getStartDate(), f.getEndDate())) {
                    throw bad("CONTRACT_OVERLAP", "다른 계약(#" + k.contractId() + " " + k.startDate() + "~" + (k.endDate() == null ? "" : k.endDate())
                            + ")과 기간이 겹칩니다.");
                }
            }
            if (f.getEndDate() != null && (old.endDate() == null || f.getEndDate().isBefore(old.endDate()))) {
                LocalDate used = mapper.lastContractDispatch(old.carrierCode(), f.getEndDate().plusDays(1), old.endDate());
                if (used != null) throw bad("CONTRACT_USED", "이 계약으로 " + used + "에 보낸 상자가 있어 계약끝일을 그 전으로 당길 수 없습니다.");
            }
            mapper.updateContract(f, a.adminId());
            String before = contractText(old);
            String after = contractText(f);
            if (!before.equals(after)) {
                admins.insertTargetLog(a.adminId(), "수정", MENU, null, "택배계약", old.carrierCode() + " #" + id, cut(before), cut(after), null, ip);
            }
        });
    }

    /** 아직 시작 안 한 계약만 지움 */
    public void deleteContract(LoginAdmin a, long id, String ip) {
        a.requireDo(MENU);
        actor.run(a.adminId(), ip, () -> {
            CarrierMapper.Contract old = findLocked(id);
            if (!old.startDate().isAfter(LocalDate.now())) throw bad("CONTRACT_STARTED", "이미 시작한 계약은 지울 수 없습니다. 계약끝일을 정해 끝내 주세요.");
            mapper.deleteContract(id);
            admins.insertTargetLog(a.adminId(), "취소", MENU, null, "택배계약", old.carrierCode() + " #" + id, cut(contractText(old)), "삭제", null, ip);
        });
    }

    // ── 도움

    private CarrierMapper.Contract findLocked(long id) {
        CarrierMapper.Contract hit = mapper.contracts().stream().filter(k -> k.contractId() == id).findFirst().orElse(null);
        if (hit == null) throw new NotFoundException("택배계약을 찾을 수 없습니다.");
        return mapper.lockContracts(hit.carrierCode()).stream().filter(k -> k.contractId() == id).findFirst()
                .orElseThrow(() -> new NotFoundException("택배계약을 찾을 수 없습니다."));
    }

    static boolean covers(CarrierMapper.Contract k, LocalDate day) {
        return !k.startDate().isAfter(day) && (k.endDate() == null || !k.endDate().isBefore(day));
    }

    static boolean overlaps(LocalDate s1, LocalDate e1, LocalDate s2, LocalDate e2) {
        return (e2 == null || !s1.isAfter(e2)) && (e1 == null || !s2.isAfter(e1));
    }

    private static boolean sameTerms(CarrierMapper.Contract o, CarrierMapper.ContractForm f) {
        return o.boxFare() == f.getBoxFare() && o.pickupFare() == f.getPickupFare() && o.jejuExtraFare() == f.getJejuExtraFare()
                && o.islandExtraFare() == f.getIslandExtraFare() && o.pickupCutoff().equals(f.getPickupCutoff())
                && o.pickupVisitDays() == f.getPickupVisitDays() && o.lossLimit() == f.getLossLimit() && o.settleCycle().equals(f.getSettleCycle());
    }

    private static String carrierText(String name, String phone, String url, String use) {
        return name + " · " + Objects.toString(phone, "-") + " · 조회주소 " + (url == null ? "없음" : "있음") + ("N".equals(use) ? " · 멈춤" : " · 사용");
    }

    private static String contractText(CarrierMapper.Contract k) {
        return terms(k.startDate(), k.endDate(), k.boxFare(), k.pickupFare(), k.pickupCutoff(), k.managerName(), k.managerPhone());
    }

    private static String contractText(CarrierMapper.ContractForm k) {
        return terms(k.getStartDate(), k.getEndDate(), k.getBoxFare(), k.getPickupFare(), k.getPickupCutoff(), k.getManagerName(), k.getManagerPhone());
    }

    private static String terms(LocalDate s, LocalDate e, long box, long pickup, String cutoff, String manager, String phone) {
        return s + "~" + (e == null ? "" : e) + " · 상자 " + box + " · 회수 " + pickup + " · 마감 " + cutoff + " · " + manager + " " + phone;
    }

    private static void cleanCarrier(CarrierMapper.CarrierForm f) {
        f.setCarrierName(text(f.getCarrierName(), "택배사 이름", 50, true));
        f.setCsPhone(phone(f.getCsPhone(), "고객센터 번호", false));
        String url = text(f.getTrackingUrlTemplate(), "배송조회 주소", 500, false);
        if (url != null && (!url.startsWith("https://") || !url.contains("{운송장번호}"))) {
            throw bad("TRACKING_URL", "배송조회 주소는 https:// 로 시작하고 운송장번호 자리에 {운송장번호} 를 넣어 주세요.");
        }
        f.setTrackingUrlTemplate(url);
        if (f.getUseYn() == null) f.setUseYn("Y");
        if (!List.of("Y", "N").contains(f.getUseYn())) throw bad("USE_YN", "사용여부는 Y·N 중 하나입니다.");
    }

    private static void cleanContract(CarrierMapper.ContractForm f) {
        if (f.getStartDate() == null) throw bad("CONTRACT_START", "계약 시작일을 골라 주세요.");
        if (f.getEndDate() != null && f.getEndDate().isBefore(f.getStartDate())) throw bad("CONTRACT_END", "계약끝일이 시작일보다 앞입니다.");
        f.setBoxFare(money(f.getBoxFare(), "상자당 운임", MAX_FARE, false));
        f.setPickupFare(money(f.getPickupFare(), "회수 운임", MAX_FARE, false));
        f.setJejuExtraFare(money(f.getJejuExtraFare(), "제주 추가 운임", MAX_FARE, true));
        f.setIslandExtraFare(money(f.getIslandExtraFare(), "도서산간 추가 운임", MAX_FARE, true));
        f.setLossLimit(money(f.getLossLimit(), "분실 보상 한도", MAX_LOSS, false));
        String cut = f.getPickupCutoff() == null ? "" : f.getPickupCutoff().strip();
        if (!cut.matches("([01][0-9]|2[0-3]):[0-5][0-9]")) throw bad("CONTRACT_CUTOFF", "집하 마감 시각은 16:00처럼 적어 주세요.");
        f.setPickupCutoff(cut);
        if (f.getPickupVisitDays() == null || f.getPickupVisitDays() < 1 || f.getPickupVisitDays() > 30) throw bad("CONTRACT_VISIT", "회수 방문 일수는 1~30일입니다.");
        if (!List.of("월말", "보름").contains(f.getSettleCycle())) throw bad("CONTRACT_SETTLE", "정산 주기는 월말·보름 중 하나입니다.");
        f.setManagerName(text(f.getManagerName(), "담당자 이름", 50, true));
        f.setManagerPhone(phone(f.getManagerPhone(), "담당자 연락처", true));
        f.setMemo(text(f.getMemo(), "계약 메모", 500, false));
    }

    private static long money(Long v, String what, long max, boolean zeroIfEmpty) {
        if (v == null && zeroIfEmpty) return 0;
        if (v == null || v < 0 || v > max) throw bad("CONTRACT_FARE", what + "은(는) 0원~" + String.format("%,d", max) + "원입니다.");
        return v;
    }

    private static String phone(String v, String what, boolean required) {
        String t = text(v, what, 20, required);
        if (t != null && !t.matches("[0-9][0-9-]{6,18}[0-9]")) throw bad("PHONE", what + "은(는) 숫자·하이픈으로 적어 주세요 (예 1588-1255).");
        return t;
    }

    private static String text(String v, String what, int max, boolean required) {
        String t = v == null ? "" : v.strip();
        if (required && t.isEmpty()) throw bad("REQUIRED", what + "을(를) 적어 주세요.");
        if (t.length() > max) throw bad("TOO_LONG", what + "은(는) " + max + "자까지입니다.");
        return t.isEmpty() ? null : t;
    }

    private static String cut(String s) {
        return s.length() <= 100 ? s : s.substring(0, 100);
    }

    private static AppException bad(String code, String message) {
        return new AppException(HttpStatus.BAD_REQUEST, code, message);
    }
}

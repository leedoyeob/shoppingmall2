package com.shop.admin.delivery;

import com.shop.admin.AdminActor;
import com.shop.admin.AdminMapper;
import com.shop.admin.LoginAdmin;
import com.shop.common.AppException;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;

import java.time.LocalDateTime;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;

/**
 * 관리자 메뉴 '배송' → 배송 문제: 분실·파손·수취인 부재 같은 문제 한 건을 접수해 끝까지 따라감.
 *
 * 상태: 접수 → 처리중(처리 기록을 하나라도 남기면) ⇄ 보류 → 해결(해결방법 필수) / 취소(잘못 접수, 이유 필수). 해결·취소 뒤에는 못 바꿈(DB -20147).
 * 처리 기록은 배송이력에 한 줄씩 (할일 종류 = 처리단계의 할일). 문제 종류마다 정해 둔 처리단계를 다 했는지·기한을 넘겼는지 보여 줌.
 * 상태가 바뀔 때의 배송이력 줄은 DB 트리거가 남김 (TRG_DP_LOG_I/U).
 * 다시 보내기·환불 같은 실제 처리는 주문 화면의 기존 기능으로 하고, 여기는 처리 경과와 해결방법·책임을 남김.
 */
@Service
@RequiredArgsConstructor
public class DeliveryProblemService {

    static final List<String> ACTION_LIST = List.of("원인확인", "증빙등록", "SMS발송", "전화", "지연알림", "택배사문의", "주소변경", "수령장소변경",
            "재배송일정등록", "기사재배정", "송장재발급", "보류", "재개", "재발송", "회수", "환불", "보상청구");
    static final List<String> RESOLUTION_LIST = List.of("재발송", "고객수령", "대리수령", "회수", "환불", "배송취소", "보상");
    static final Set<String> ACTIONS = Set.copyOf(ACTION_LIST);
    static final Set<String> RESOLUTIONS = Set.copyOf(RESOLUTION_LIST);
    static final Set<String> RESPONSIBLES = Set.of("고객", "판매자", "택배사");
    static final Set<String> OPEN = Set.of("접수", "처리중", "보류");

    private final DeliveryProblemMapper problems;
    private final AdminMapper admins;
    private final AdminActor actor;

    public record Types(List<DeliveryProblemMapper.Type> types, Map<String, List<DeliveryProblemMapper.Step>> steps,
                        List<String> actions, List<String> resolutions) {
    }

    public Types types(LoginAdmin a) {
        a.requireView("배송");
        Map<String, List<DeliveryProblemMapper.Step>> steps = new LinkedHashMap<>();
        for (DeliveryProblemMapper.Step s : problems.findSteps(null)) steps.computeIfAbsent(s.typeCode(), k -> new ArrayList<>()).add(s);
        return new Types(problems.findTypes(), steps, ACTION_LIST, RESOLUTION_LIST);
    }

    public record ListView(DeliveryProblemMapper.Summary summary, List<DeliveryProblemMapper.Row> rows) {
    }

    public ListView list(LoginAdmin a, String status, String q, String ip) {
        a.requireView("배송");
        String st = status == null ? "open" : status;
        if (!st.isEmpty() && !"open".equals(st) && !OPEN.contains(st) && !"해결".equals(st) && !"취소".equals(st)) throw bad("상태를 확인해 주세요.");
        String query = q == null ? "" : q.trim();
        List<DeliveryProblemMapper.Row> rows = problems.findList(st, query, 200);
        if (!query.isEmpty()) admins.insertLog(a.adminId(), "조회", "배송", "배송문제", query, rows.size(), ip);
        return new ListView(problems.summary(), rows);
    }

    public record StepView(int stepNo, String actionType, boolean required, String guide, LocalDateTime dueAt, boolean done, boolean late) {
    }

    public record Detail(DeliveryProblemMapper.Row problem, List<StepView> steps, List<DeliveryProblemMapper.History> history) {
    }

    public Detail detail(LoginAdmin a, long id) {
        a.requireView("배송");
        DeliveryProblemMapper.Row p = problems.findOne(id);
        if (p == null) throw new AppException(HttpStatus.NOT_FOUND, "NOT_FOUND", "배송 문제를 찾을 수 없습니다.");
        List<DeliveryProblemMapper.History> history = problems.findHistory(id);
        Map<String, LocalDateTime> doneAt = new LinkedHashMap<>();
        for (DeliveryProblemMapper.History h : history) if (h.actionType() != null) doneAt.putIfAbsent(h.actionType(), h.occurredAt());
        LocalDateTime now = LocalDateTime.now();
        List<StepView> steps = new ArrayList<>();
        for (DeliveryProblemMapper.Step s : problems.findSteps(p.typeCode())) {
            LocalDateTime due = s.dueHours() == null ? null : p.occurredAt().plusHours(s.dueHours());
            LocalDateTime at = doneAt.get(s.actionType());
            boolean late = due != null && (at == null ? OPEN.contains(p.status()) && now.isAfter(due) : at.isAfter(due));
            steps.add(new StepView(s.stepNo(), s.actionType(), s.required(), s.guide(), due, at != null, late));
        }
        return new Detail(p, steps, history);
    }

    public long create(LoginAdmin a, long dispatchId, Long itemId, String typeCode, String detail, LocalDateTime occurredAt, String ip) {
        a.requireDo("배송");
        DeliveryProblemMapper.Type type = problems.findTypes().stream().filter(t -> t.code().equals(typeCode)).findFirst()
                .orElseThrow(() -> bad("문제 종류를 골라 주세요."));
        if ("상품".equals(type.scope()) && itemId == null) throw bad(type.name() + "은(는) 상품 하나의 문제입니다. 상자 안의 상품을 골라 주세요.");
        Long item = "상품".equals(type.scope()) ? itemId : null;
        LocalDateTime at = occurredAt == null ? LocalDateTime.now().withNano(0) : occurredAt.withNano(0);
        if (at.isAfter(LocalDateTime.now().plusMinutes(1))) throw bad("생긴 때가 지금보다 뒤입니다.");
        String text = trim(detail, 500, "문제 내용");
        return actor.run(a.adminId(), ip, () -> {
            DeliveryProblemMapper.Box box = problems.findBox(dispatchId);
            if (box == null) throw new AppException(HttpStatus.NOT_FOUND, "NOT_FOUND", "상자를 찾을 수 없습니다.");
            if ("배송취소".equals(box.shipmentStatus())) throw conflict("BOX_CANCELED", "배송취소된 상자에는 문제를 접수하지 않습니다.");
            if (!type.beforeShip() && Set.of("배송준비중", "배송보류", "배송대기").contains(box.shipmentStatus())) {
                throw conflict("BOX_NOT_SENT", type.name() + "은(는) 보낸 상자(배송중부터)에만 생기는 문제입니다.");
            }
            if (problems.countOpenSame(dispatchId, item, typeCode) > 0) {
                throw conflict("PROBLEM_DUP", "같은 상자에 처리 중인 " + type.name() + " 문제가 이미 있습니다. 그 문제에 기록을 더해 주세요.");
            }
            DeliveryProblemMapper.ProblemInsert p = new DeliveryProblemMapper.ProblemInsert();
            p.dispatchId = dispatchId;
            p.dispatchItemId = item;
            p.typeCode = typeCode;
            p.detail = text;
            p.occurredAt = at;
            p.responsible = type.defaultResponsible();
            p.adminId = a.adminId();
            problems.insert(p);
            admins.insertLog(a.adminId(), "등록", "배송", "배송문제", String.valueOf(p.problemId), null, ip);
            return p.problemId;
        });
    }

    /** 처리 기록 하나: 접수 → 처리중, '보류' → 보류, '재개' → 처리중. 다음 할 일 시각은 보낸 값으로 바꿈(비우면 없앰) */
    public void act(LoginAdmin a, long id, String action, String content, LocalDateTime nextActionAt, String ip) {
        a.requireDo("배송");
        if (action == null || !ACTIONS.contains(action)) throw bad("한 일을 골라 주세요.");
        String text = trim(content, 500, "내용");
        if (text == null) throw bad("무엇을 했는지 적어 주세요.");
        LocalDateTime next = nextActionAt == null ? null : nextActionAt.withNano(0);
        if (next != null && next.isBefore(LocalDateTime.now().minusMinutes(1))) throw bad("다음 할 일 시각이 이미 지났습니다.");
        if ("보류".equals(action) && next == null) throw bad("보류하면 언제 다시 볼지 '다음 할 일 시각'을 넣어 주세요.");
        actor.run(a.adminId(), ip, () -> {
            DeliveryProblemMapper.Locked p = lockOpen(id);
            if ("재개".equals(action) && !"보류".equals(p.status())) throw conflict("PROBLEM_STATE", "보류한 문제만 다시 시작할 수 있습니다.");
            String status = switch (action) {
                case "보류" -> "보류";
                case "재개" -> "처리중";
                default -> "접수".equals(p.status()) ? "처리중" : p.status();
            };
            problems.logAction(p.shipmentId(), p.dispatchId(), id, action, text);
            problems.setState(id, status, next, a.adminId());
            admins.insertLog(a.adminId(), "수정", "배송", "배송문제", String.valueOf(id), null, ip);
        });
    }

    public void resolve(LoginAdmin a, long id, String resolution, String responsible, String note, String ip) {
        a.requireDo("배송");
        if (resolution == null || !RESOLUTIONS.contains(resolution)) throw bad("어떻게 끝났는지 해결방법을 골라 주세요.");
        String resp = responsible == null || responsible.isBlank() ? null : responsible;
        if (resp != null && !RESPONSIBLES.contains(resp)) throw bad("책임을 확인해 주세요.");
        if ("보상".equals(resolution) && resp == null) throw bad("보상으로 끝내려면 누구 책임인지 골라 주세요 (비용을 누가 낼지).");
        String text = trim(note, 500, "내용");
        actor.run(a.adminId(), ip, () -> {
            DeliveryProblemMapper.Locked p = lockOpen(id);
            if (text != null) problems.logAction(p.shipmentId(), p.dispatchId(), id, resolutionAction(resolution), text);
            problems.resolve(id, resolution, resp, a.adminId());
            admins.insertLog(a.adminId(), "수정", "배송", "배송문제", String.valueOf(id), null, ip);
        });
    }

    public void cancel(LoginAdmin a, long id, String reason, String ip) {
        a.requireDo("배송");
        String text = trim(reason, 500, "취소 이유");
        if (text == null) throw bad("왜 취소하는지 적어 주세요 (예: 같은 문제를 두 번 접수함).");
        actor.run(a.adminId(), ip, () -> {
            lockOpen(id);
            problems.cancel(id, text, a.adminId());
            admins.insertLog(a.adminId(), "취소", "배송", "배송문제", String.valueOf(id), null, ip);
        });
    }

    /** 해결하며 남긴 말은 가장 가까운 할일로 기록 (배송이력 할일 칸은 정해진 값만 받음) */
    private static String resolutionAction(String resolution) {
        return switch (resolution) {
            case "재발송" -> "재발송";
            case "회수" -> "회수";
            case "환불", "배송취소" -> "환불";
            case "보상" -> "보상청구";
            default -> "원인확인";
        };
    }

    private DeliveryProblemMapper.Locked lockOpen(long id) {
        DeliveryProblemMapper.Locked p = problems.lock(id);
        if (p == null) throw new AppException(HttpStatus.NOT_FOUND, "NOT_FOUND", "배송 문제를 찾을 수 없습니다.");
        if (!OPEN.contains(p.status())) throw conflict("PROBLEM_CLOSED", "이미 " + p.status() + "된 문제입니다. 다시 생기면 새로 접수해 주세요.");
        return p;
    }

    private static String trim(String s, int max, String label) {
        if (s == null || s.isBlank()) return null;
        String t = s.trim();
        if (t.length() > max) throw bad(label + "은(는) " + max + "자까지 적을 수 있어요.");
        return t;
    }

    private static AppException bad(String m) {
        return new AppException(HttpStatus.BAD_REQUEST, "VALIDATION", m);
    }

    private static AppException conflict(String code, String m) {
        return new AppException(HttpStatus.CONFLICT, code, m);
    }
}

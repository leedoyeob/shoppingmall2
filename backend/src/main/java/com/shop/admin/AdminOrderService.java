package com.shop.admin;

import com.shop.common.DbRuleError;
import com.shop.common.AppException;
import com.shop.common.CipherBinding;
import com.shop.common.FieldCrypto;
import com.shop.common.NotFoundException;
import com.shop.common.Phones;
import com.shop.order.CancelService;
import com.shop.order.ClaimMapper;
import com.shop.order.DispatchMapper;
import com.shop.order.OrderMapper;
import com.shop.order.PgClient;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.support.TransactionTemplate;

import java.time.LocalDateTime;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;

/**
 * 관리자 주문관리. 메뉴 권한: 보기 = 주문(조회), 발송 상자 = 배송(처리), 환불 다시 = 결제(처리), 관리자 메모 = 주문(처리).
 * 처리는 AdminActor로 DB에 처리자를 붙여 → 배송이력·고친사람이 그 관리자로 남음. 주문상태(배송중·배송완료)는 DB가 상자 상태로 맞춤.
 * 주문 상세를 보면(개인정보) 관리자기록에 조회로 남김.
 */
@Slf4j
@Service
@RequiredArgsConstructor
public class AdminOrderService {

    private static final int PAGE_SIZE = 20;

    private final AdminOrderMapper mapper;
    private final AdminMapper admins;
    private final AdminActor actor;
    private final OrderMapper orders;
    private final ClaimMapper claims;
    private final DispatchMapper dispatches;
    private final CancelService cancels;
    private final AdminReturnService returnAdmin;
    private final com.shop.order.ReturnMapper returns;
    private final PgClient pg;
    private final FieldCrypto crypto;
    private final TransactionTemplate tx;

    public record Page(List<AdminOrderMapper.OrderRow> rows, long total, int page, int size, AdminOrderMapper.Counts counts) {
    }

    public Page list(LoginAdmin a, String view, String q, int page, String ip) {
        return list(a, view, q, null, null, null, page, ip);
    }

    private static final java.util.Set<String> DATE_BY = java.util.Set.of("ordered", "paid", "cancel", "claim", "shipped", "delivered");

    public Page list(LoginAdmin a, String view, String q, java.time.LocalDate from, java.time.LocalDate to, String by, int page, String ip) {
        String dateBy = by == null || by.isBlank() ? "ordered" : by;
        if (!DATE_BY.contains(dateBy)) throw new com.shop.common.AppException(org.springframework.http.HttpStatus.BAD_REQUEST, "VALIDATION", "날짜 기준이 올바르지 않습니다.");
        a.requireView("주문");
        String query = q == null ? null : q.trim();
        String phoneHash = null;
        if (query != null && query.replaceAll("[^0-9]", "").matches("01[016789]\\d{7,8}") && query.matches("[0-9 -]+")) {
            phoneHash = crypto.phoneHash(Phones.normalize(query));
        }
        int p = Math.max(1, page);
        var f = new AdminOrderMapper.Filter(view, query, phoneHash, from, to, dateBy, (p - 1) * PAGE_SIZE, PAGE_SIZE);
        List<AdminOrderMapper.OrderRow> rows = mapper.findOrders(f);
        long total = mapper.countOrders(f);
        admins.insertLog(a.adminId(), "조회", "주문", "주문목록", from == null && to == null ? view : view + " " + dateBy + " " + from + "~" + to, rows.size(), ip);
        return new Page(rows, total, p, PAGE_SIZE, mapper.findCounts());
    }

    public record Orderer(Long memberId, String loginId, Long guestId, String name, String phone, String email,
                          String orderMemo, String adminMemo, String receiptMethod, LocalDateTime promisedShipDate) {
    }

    public record Can(boolean ship, boolean refund, boolean memo) {
    }

    public record Detail(OrderMapper.OrderHead head, Orderer orderer, List<OrderMapper.OrderLineView> lines,
                         Map<Integer, Integer> unsent, List<ClaimMapper.ClaimView> claims, List<DispatchMapper.Box> boxes,
                         List<AdminOrderMapper.RefundRow> refunds, List<AdminOrderMapper.HistoryRow> history,
                         List<AdminOrderMapper.ShipLogRow> shipLog, List<AdminOrderMapper.Carrier> carriers, Can can,
                         List<com.shop.order.ReturnMapper.InspectionRow> inspections, List<com.shop.order.ReturnMapper.Grade> grades) {
    }

    public Detail detail(LoginAdmin a, String orderNo, String ip) {
        a.requireView("주문");
        OrderMapper.OrderHead head = orders.findOrderHead(orderNo, null, null);
        if (head == null) throw new NotFoundException("주문을 찾을 수 없습니다.");
        AdminOrderMapper.Orderer o = mapper.findOrderer(orderNo);
        Orderer orderer = new Orderer(o.memberId(), o.loginId(), o.guestId(), o.ordererName(), crypto.decrypt(o.phoneEnc(), CipherBinding.orderPhone(o.orderNo())), crypto.decrypt(o.emailEnc(), CipherBinding.orderEmail(o.orderNo())),
                o.orderMemo(), o.adminMemo(), o.receiptMethod(), o.promisedShipDate());
        admins.insertLog(a.adminId(), "조회", "주문", "주문번호", orderNo, null, ip);
        return new Detail(head, orderer, orders.findOrderLines(orderNo), unsent(head), claims.findClaims(orderNo), dispatches.boxes(orderNo),
                mapper.findRefunds(orderNo), mapper.findHistory(orderNo), mapper.findShipLog(orderNo), mapper.findCarriers(),
                new Can(a.canDo("배송"), a.canDo("결제"), a.canDo("주문")), returns.findInspections(orderNo), returns.findGrades());
    }

    /** 줄마다 아직 상자에 담지 않은 수량 (결제된 상품준비중·배송중 주문만) */
    private Map<Integer, Integer> unsent(OrderMapper.OrderHead h) {
        Map<Integer, Integer> m = new LinkedHashMap<>();
        if (!shippable(h.orderStatus(), h.payStatus())) return m;
        for (ClaimMapper.CancelLine l : claims.findCancelLines(h.orderNo(), false)) {
            if (l.cancelable() > 0) m.put(l.orderCode(), l.cancelable());
        }
        return m;
    }

    private static boolean shippable(String orderStatus, String payStatus) {
        return ("상품준비중".equals(orderStatus) || "배송중".equals(orderStatus))
                && ("결제완료".equals(payStatus) || "부분취소".equals(payStatus));
    }

    public record Pick(int orderCode, int qty) {
    }

    /** 출고 상자 만들기 (배송준비중). 고객 취소와 같은 순서로 잠금: 결제 → 주문 줄 */
    /** 택배사는 운송장과 함께 넣음 (DB 규칙 UQ_DSP_TRACKING: 택배사만 있고 운송장 없는 상자는 하나만 허용) */
    public long createBox(LoginAdmin a, String orderNo, List<Pick> picks, String ip) {
        a.requireDo("배송");
        return actor.run(a.adminId(), ip, () -> {
            OrderMapper.PayState pay = orders.lockPayment(orderNo);
            if (pay == null) throw new NotFoundException("주문을 찾을 수 없습니다.");
            if (!shippable(pay.orderStatus(), pay.payStatus())) {
                throw bad("BOX_ORDER_STATUS", "결제가 끝난 상품준비중·배송중 주문만 보낼 수 있습니다 (지금 " + pay.orderStatus() + ").");
            }
            Map<Integer, ClaimMapper.CancelLine> lines = new LinkedHashMap<>();
            claims.findCancelLines(orderNo, true).forEach(l -> lines.put(l.orderCode(), l));
            if (picks.isEmpty()) throw bad("BOX_EMPTY", "상자에 담을 상품을 골라 주세요.");
            for (Pick p : picks) {
                ClaimMapper.CancelLine l = lines.get(p.orderCode());
                if (l == null) throw bad("BOX_LINE", "주문에 없는 상품입니다 (" + p.orderCode() + "번 줄).");
                if (p.qty() > l.cancelable()) {
                    throw bad("BOX_QTY", l.productName() + "은(는) " + l.cancelable() + "개까지 담을 수 있습니다 (취소·이미 담은 수량 제외).");
                }
            }
            List<Pick> all = withBonus(picks, lines);
            AdminOrderMapper.Orderer o = mapper.findOrderer(orderNo);
            if (o.shipmentId() == null) throw bad("BOX_NO_SHIPMENT", "배송 정보가 없는 주문입니다.");
            boolean pickup = "방문수령".equals(o.receiptMethod());
            var box = AdminOrderMapper.NewBox.builder().shipmentId(o.shipmentId())
                    .deliveryMethod(pickup ? "방문수령" : "계약택배").by(a.adminId()).build();
            mapper.insertBox(box);
            for (Pick p : all) mapper.insertBoxItem(box.getDispatchId(), orderNo, p.orderCode(), p.qty(), a.adminId());
            admins.insertLog(a.adminId(), "등록", "배송", "발송상자", String.valueOf(box.getDispatchId()), all.size(), ip);
            return box.getDispatchId();
        });
    }

    /**
     * 증정 줄(0원)은 따로 고르지 않아도 같이 담음: 1+1 증정은 원래 상품을 담은 수량만큼, 사은품은 아직 안 담았으면 이번 상자에.
     * 관리자가 증정 줄을 직접 고르면 그 수량 그대로.
     */
    static List<Pick> withBonus(List<Pick> picks, Map<Integer, ClaimMapper.CancelLine> lines) {
        Map<Integer, Integer> picked = new LinkedHashMap<>();
        for (Pick p : picks) picked.merge(p.orderCode(), p.qty(), Integer::sum);
        List<Pick> out = new java.util.ArrayList<>(picks);
        for (ClaimMapper.CancelLine l : lines.values()) {
            if (!l.bonus() || l.cancelable() <= 0 || picked.containsKey(l.orderCode())) continue;
            int q = l.parentOrderCode() != null ? Math.min(picked.getOrDefault(l.parentOrderCode(), 0), l.cancelable()) : l.cancelable();
            if (q > 0) out.add(new Pick(l.orderCode(), q));
        }
        return out;
    }

    /** 운송장 넣기 → 배송대기 (택배사가 가져가기를 기다림). 보내기 전이면 고칠 수 있음 */
    public void setTracking(LoginAdmin a, long dispatchId, String carrierCode, String trackingNo, String ip) {
        a.requireDo("배송");
        String no = trackingNo == null ? "" : trackingNo.replaceAll("[\\s-]", "").toUpperCase();
        if (!no.matches("[0-9A-Z]{8,30}")) throw bad("TRACKING_FORMAT", "운송장번호는 숫자·영문 8~30자입니다.");
        if (carrierCode == null || carrierCode.isBlank()) throw bad("CARRIER_REQUIRED", "택배사를 골라 주세요.");
        actor.run(a.adminId(), ip, () -> {
            AdminOrderMapper.BoxLock b = box(dispatchId);
            if ("방문수령".equals(b.deliveryMethod())) throw bad("BOX_PICKUP", "방문수령 상자에는 운송장이 없습니다.");
            if (!List.of("배송준비중", "배송대기").contains(b.shipmentStatus())) {
                throw bad("BOX_STATUS", b.shipmentStatus() + " 상자의 운송장은 바꿀 수 없습니다.");
            }
            try {
                mapper.setTracking(dispatchId, carrierCode, no, a.adminId());
            } catch (org.springframework.dao.DuplicateKeyException e) {
                throw bad("TRACKING_DUPLICATE", "이 택배사에 이미 쓴 운송장번호입니다 (" + no + ").");
            }
            admins.insertLog(a.adminId(), "수정", "배송", "발송상자", String.valueOf(dispatchId), null, ip);
        });
    }

    /** 택배사에 넘김 (실제로는 택배사 조회로 바뀌지만, 연동 전이라 관리자가 누름) */
    public void ship(LoginAdmin a, long dispatchId, String ip) {
        step(a, dispatchId, ip, "배송대기", "운송장을 넣은 상자만 보낼 수 있습니다.", b -> {
            int n = mapper.markShipped(dispatchId, a.adminId());
            if (n == 1 && "회수".equals(b.shipmentType())) returnAdmin.onPickupShipped(a.adminId(), dispatchId, claimIds(b), b.orderNo(), ip);
            return n;
        });
    }

    /** 고객이 받음. 방문수령은 창고에서 건넸을 때 (배송준비중 → 배송완료, 건넨 관리자) */
    public void deliver(LoginAdmin a, long dispatchId, String ip) {
        a.requireDo("배송");
        actor.run(a.adminId(), ip, () -> {
            AdminOrderMapper.BoxLock b = box(dispatchId);
            boolean pickup = "방문수령".equals(b.deliveryMethod());
            int n = pickup ? mapper.handOver(dispatchId, a.adminId()) : mapper.markDelivered(dispatchId, a.adminId());
            if (n == 0) throw bad("BOX_STATUS", pickup ? "준비중인 방문수령 상자만 건넬 수 있습니다." : "배송중인 상자만 배송완료로 바꿀 수 있습니다.");
            if (!"출고".equals(b.shipmentType())) returnAdmin.onDelivered(a.adminId(), b.shipmentType(), dispatchId, claimIds(b), b.orderNo(), ip);
            admins.insertLog(a.adminId(), "수정", "배송", "발송상자", String.valueOf(dispatchId), null, ip);
        });
    }

    /** 보내기 전 상자 취소 (담았던 수량은 다시 담을 수 있게 됨) */
    public void cancelBox(LoginAdmin a, long dispatchId, String ip) {
        a.requireDo("배송");
        actor.run(a.adminId(), ip, () -> {
            box(dispatchId);
            if (mapper.cancelBox(dispatchId, a.adminId()) == 0) throw bad("BOX_STATUS", "이미 보낸 상자는 취소할 수 없습니다.");
            admins.insertLog(a.adminId(), "취소", "배송", "발송상자", String.valueOf(dispatchId), null, ip);
        });
    }

    private void step(LoginAdmin a, long dispatchId, String ip, String need, String message,
                      java.util.function.ToIntFunction<AdminOrderMapper.BoxLock> work) {
        a.requireDo("배송");
        actor.run(a.adminId(), ip, () -> {
            AdminOrderMapper.BoxLock b = box(dispatchId);
            if (!need.equals(b.shipmentStatus()) || work.applyAsInt(b) == 0) throw bad("BOX_STATUS", message);
            admins.insertLog(a.adminId(), "수정", "배송", "발송상자", String.valueOf(dispatchId), null, ip);
        });
    }

    private AdminOrderMapper.BoxLock box(long dispatchId) {
        AdminOrderMapper.BoxLock b = mapper.lockBox(dispatchId);
        if (b == null) throw new NotFoundException("발송 상자를 찾을 수 없습니다.");
        return b;
    }

    /** 회수·재발송 상자에 든 신청 */
    private List<Long> claimIds(AdminOrderMapper.BoxLock b) {
        return dispatches.findBoxItems(b.orderNo()).stream().filter(i -> i.dispatchId() == b.dispatchId() && i.claimId() != null)
                .map(DispatchMapper.BoxItem::claimId).distinct().toList();
    }

    public record RetryResult(boolean ok, String message) {
    }

    /**
     * 실패한 카드 승인취소를 새 요청(새 중복방지키)으로 다시. 실패 행은 고치지 않음 (DB가 막음: 기록 보존).
     * PG 호출은 트랜잭션 밖. 결과에 따라 결제상태를 맞춤.
     */
    public RetryResult retryRefund(LoginAdmin a, long paymentCancelId, String ip) {
        a.requireDo("결제");
        record Req(long id, String pgTid, long amount, String orderNo) {
        }
        Req req = actor.run(a.adminId(), ip, () -> {
            AdminOrderMapper.RetryRow r = mapper.lockRetryable(paymentCancelId);
            if (r == null) throw bad("REFUND_NOT_RETRYABLE", "다시 할 수 없는 환불입니다 (실패가 아니거나 이미 다시 했음).");
            mapper.insertRetry(r, "retry-" + UUID.randomUUID(), a.adminId());
            long id = mapper.lastInsertId();
            admins.insertLog(a.adminId(), "등록", "결제", "결제취소", String.valueOf(id), null, ip);
            return new Req(id, r.pgTid(), r.amount(), r.orderNo());
        });
        boolean ok;
        try {
            String cancelTid = pg.cancel(req.pgTid(), req.amount(), "관리자 환불 다시");
            tx.executeWithoutResult(st -> claims.refundDone(req.id(), cancelTid));
            ok = true;
        } catch (RuntimeException e) {
            log.error("PG 승인취소 다시 실패 cancelId={}", req.id(), e);
            tx.executeWithoutResult(st -> claims.refundFailed(req.id(), "PG 승인취소 실패: " + DbRuleError.reason(e)));
            ok = false;
        }
        tx.executeWithoutResult(st -> cancels.syncPayStatus(req.orderNo()));
        return new RetryResult(ok, ok ? "카드 승인취소가 완료되었습니다." : "이번에도 실패했습니다. 결제사 상태를 확인해 주세요.");
    }

    public void updateMemo(LoginAdmin a, String orderNo, String memo, String ip) {
        a.requireDo("주문");
        actor.run(a.adminId(), ip, () -> {
            if (mapper.updateAdminMemo(orderNo, blankToNull(memo), a.adminId()) == 0) throw new NotFoundException("주문을 찾을 수 없습니다.");
            admins.insertLog(a.adminId(), "수정", "주문", "주문번호", orderNo, null, ip);
        });
    }

    private static String blankToNull(String s) {
        return s == null || s.isBlank() ? null : s.trim();
    }

    private static AppException bad(String code, String message) {
        return new AppException(HttpStatus.CONFLICT, code, message);
    }
}

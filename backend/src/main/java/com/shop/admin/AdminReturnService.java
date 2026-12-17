package com.shop.admin;

import com.shop.common.AppException;
import com.shop.common.NotFoundException;
import com.shop.config.ShopProperties;
import com.shop.order.CancelService;
import com.shop.order.ClaimExtraMapper;
import com.shop.order.ClaimFeeService;
import com.shop.order.ClaimMapper;
import com.shop.order.OrderMapper;
import com.shop.order.PgClient;
import com.shop.order.ReturnCalc;
import com.shop.order.ReturnMapper;
import com.shop.order.ReturnService;
import com.shop.product.ProductMapper;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.support.TransactionTemplate;

import java.util.List;
import java.util.UUID;

/**
 * 관리자 반품·교환 처리. 화면설계 '관리자 주문관리': 접수 → 승인 → 회수중 → (검수) → 완료, 또는 거절.
 *
 * 승인(주문 처리): 신청 → 승인, 회수 기한. 교환이면 받을 옵션 재고를 미리 뺌 (교환차감)
 * 거절(주문 처리): 사유 필수. 회수 상자가 아직 안 나갔으면 취소, 교환 재고는 되돌림 (교환취소복원)
 * 회수 상자(배송 처리): 받은 출고 상자에서 신청 수량만큼. 운송장·보냄·도착은 출고 상자와 같은 버튼 (AdminOrderService)
 *   - 회수 기사가 가져가면(배송중) 신청 → 회수중, 창고에 도착하면(배송완료) 신청.입고일시 = 도착일시
 * 검수(배송 처리): 도착한 수량을 나눠서 다시팔기(A등급·정상만 → 재고 반품복원) / 격리(비판매재고 반품불량). 귀책을 바꿀 수 있음
 * 반품 완료(결제 처리): 검수가 다 끝나면 금액을 귀책 기준으로 다시 계산 → 줄 반품수량·상태, 적립금·쿠폰 되돌림, 카드 승인취소
 * 교환: 검수가 끝나면 재발송 상자 → 고객이 받으면(배송완료) 자동으로 완료 + 줄 교환수량
 */
@Slf4j
@Service
@RequiredArgsConstructor
public class AdminReturnService {

    private final ReturnMapper returns;
    private final ReturnService returnService;
    private final ClaimMapper claims;
    private final OrderMapper orders;
    private final ProductMapper products;
    private final CancelService cancels;
    private final ClaimFeeService fees;
    private final ClaimExtraMapper extras;
    private final AdminMapper admins;
    private final AdminActor actor;
    private final com.shop.order.RefundRunner refunds;
    private final ShopProperties props;
    private final TransactionTemplate tx;

    // ── 승인·거절

    public void approve(LoginAdmin a, long claimId, String ip) {
        a.requireDo("주문");
        actor.run(a.adminId(), ip, () -> {
            ReturnMapper.ClaimRow c = lock(claimId);
            if (!"접수".equals(c.claimStatus())) throw conflict("CLAIM_STATE", "접수된 신청만 승인할 수 있습니다 (지금 " + c.claimStatus() + ").");
            if (fees.unpaid(claimId)) throw conflict("FEE_UNPAID", "고객이 배송비를 아직 결제하지 않았습니다 (따로 결제하기로 한 신청).");
            // 승인 먼저 (교환차감은 승인된 신청만: DB -20540)
            if (returns.approve(claimId, props.claim().pickupDueDays(), a.adminId()) != 1) throw conflict("CLAIM_STATE", "신청 상태가 바뀌었습니다.");
            if ("교환".equals(c.claimType())) {
                Integer stock = orders.lockStock(c.exchangeProductId(), c.exchangeOptionSeq());
                boolean ok = returns.findExchangeOptions(c.orderNo(), c.orderCode(), c.claimQty()).stream()
                        .anyMatch(o -> o.optionSeq() == c.exchangeOptionSeq());
                if (!ok || stock == null || stock < c.claimQty()) {
                    throw conflict("EXCHANGE_STOCK", "교환할 옵션의 재고가 없습니다 (지금 " + (stock == null ? 0 : stock) + "개). 고객과 상의해 거절하거나 반품으로 안내해 주세요.");
                }
                returns.insertExchangeStock(c.exchangeProductId(), c.exchangeOptionSeq(), -c.claimQty(), stock - c.claimQty(),
                        c.orderNo(), c.orderCode(), c.claimId(), "교환차감", "관리자", a.adminId());
            }
            returns.insertAdminHistory(c.orderNo(), c.orderCode(), claimId, "취소교환반품상태", "접수", "승인", c.claimType() + " 승인", a.adminId(), ip);
            admins.insertLog(a.adminId(), "수정", "주문", "신청", String.valueOf(claimId), null, ip);
        });
    }

    public void reject(LoginAdmin a, long claimId, String reason, String ip) {
        a.requireDo("주문");
        String why = reason == null ? "" : reason.trim();
        if (why.isEmpty()) throw new AppException(HttpStatus.BAD_REQUEST, "REJECT_REASON", "거절 사유를 적어 주세요 (고객에게 보입니다).");
        if (why.length() > 300) throw new AppException(HttpStatus.BAD_REQUEST, "REJECT_REASON", "거절 사유는 300자까지 적을 수 있습니다.");
        actor.run(a.adminId(), ip, () -> {
            ReturnMapper.ClaimRow c = lock(claimId);
            if (!List.of("접수", "승인").contains(c.claimStatus())) {
                throw conflict("CLAIM_STATE", "회수가 시작된 신청은 거절할 수 없습니다. 도착 뒤 검수 결과로 처리해 주세요.");
            }
            returnService.undoApproval(c, a.adminId(), "관리자", a.adminId());
            if (returns.reject(claimId, why, a.adminId()) != 1) throw conflict("CLAIM_STATE", "신청 상태가 바뀌었습니다.");
            fees.refund(claimId, "관리자", a.adminId(), "신청 거절로 반품·교환 배송비 돌려줌");
            returns.insertAdminHistory(c.orderNo(), c.orderCode(), claimId, "취소교환반품상태", c.claimStatus(), "거절", why, a.adminId(), ip);
            admins.insertLog(a.adminId(), "수정", "주문", "신청", String.valueOf(claimId), null, ip);
        });
    }

    // ── 회수·재발송 상자

    /** 회수 상자 (배송준비중). 받은 출고 상자에서 아직 회수하지 않은 수량을 신청 수량만큼 */
    public long createPickup(LoginAdmin a, long claimId, String ip) {
        a.requireDo("배송");
        return actor.run(a.adminId(), ip, () -> {
            ReturnMapper.ClaimRow c = lock(claimId);
            if (!List.of("승인", "회수중").contains(c.claimStatus())) throw conflict("CLAIM_STATE", "승인된 신청만 회수할 수 있습니다.");
            if (hasActive(claimId, "회수")) throw conflict("PICKUP_EXISTS", "이미 회수 상자가 있습니다. 실패·취소된 뒤에만 새로 만들 수 있습니다.");
            ClaimExtraMapper.PickupBox prev = extras.lockLastPickupBox(claimId);   // 다시 회수: 고객이 바꾼 회수지를 이어 씀
            long id = newBox(a, c, "회수", ip);
            if (prev != null) extras.copyPickup(id, prev.dispatchId());
            return id;
        });
    }

    /** 교환 재발송 상자: 회수품이 도착해 검수가 끝난 뒤 */
    public long createResend(LoginAdmin a, long claimId, String ip) {
        a.requireDo("배송");
        return actor.run(a.adminId(), ip, () -> {
            ReturnMapper.ClaimRow c = lock(claimId);
            if (!"교환".equals(c.claimType())) throw conflict("CLAIM_TYPE", "교환 신청만 다시 보냅니다.");
            if (!"회수중".equals(c.claimStatus()) || c.receivedAt() == null) throw conflict("CLAIM_STATE", "회수품이 창고에 도착한 뒤 보낼 수 있습니다.");
            if (returns.sumInspected(claimId) < c.claimQty()) throw conflict("INSPECT_FIRST", "검수를 먼저 끝내 주세요.");
            if (hasActive(claimId, "재발송")) throw conflict("RESEND_EXISTS", "이미 재발송 상자가 있습니다.");
            return newBox(a, c, "재발송", ip);
        });
    }

    private boolean hasActive(long claimId, String type) {
        return returns.findClaimBoxes(claimId).stream().anyMatch(b -> type.equals(b.shipmentType()) && !"배송실패".equals(b.shipmentStatus()));
    }

    private long newBox(LoginAdmin a, ReturnMapper.ClaimRow c, String type, String ip) {
        ReturnMapper.ReturnHead h = returns.findReturnHead(c.orderNo());
        if (h.shipmentId() == null) throw conflict("BOX_NO_SHIPMENT", "배송 정보가 없는 주문입니다.");
        var box = ReturnMapper.NewBox.builder().shipmentId(h.shipmentId()).shipmentType(type).by(a.adminId()).build();
        returns.insertBox(box);
        int need = c.claimQty();
        for (ReturnMapper.Original o : returns.findOriginals(c.orderNo(), c.orderCode(), type)) {
            if (need == 0) break;
            int q = Math.min(need, o.left());
            if (q <= 0) continue;
            returns.insertBoxItem(box.getDispatchId(), c.orderNo(), c.orderCode(), o.dispatchItemId(), c.claimId(), q, a.adminId());
            need -= q;
        }
        if (need > 0) throw conflict("BOX_QTY", "받은 상품보다 많이 " + type + "할 수 없습니다 (" + need + "개 모자람).");
        admins.insertLog(a.adminId(), "등록", "배송", type + "상자", String.valueOf(box.getDispatchId()), 1, ip);
        return box.getDispatchId();
    }

    /** 회수 기사가 가져감 (회수 상자 배송중) → 신청 회수중. AdminOrderService.ship 안 (같은 트랜잭션) */
    void onPickupShipped(String adminId, long dispatchId, List<Long> claimIds, String orderNo, String ip) {
        for (long id : claimIds) {
            ReturnMapper.ClaimRow c = lock(id);
            if ("승인".equals(c.claimStatus())) {
                returns.markCollecting(id, adminId);
                returns.insertAdminHistory(orderNo, c.orderCode(), id, "취소교환반품상태", "승인", "회수중", "회수 기사 인수 (상자 " + dispatchId + ")", adminId, ip);
            }
        }
    }

    /** 회수품 창고 도착 → 신청.입고일시 = 상자 도착일시 / 재발송 받음 → 교환 완료 */
    void onDelivered(String adminId, String shipmentType, long dispatchId, List<Long> claimIds, String orderNo, String ip) {
        for (long id : claimIds) {
            ReturnMapper.ClaimRow c = lock(id);
            var box = returns.findClaimBoxes(id).stream().filter(b -> b.dispatchId() == dispatchId).findFirst().orElseThrow();
            if ("회수".equals(shipmentType)) {
                if ("승인".equals(c.claimStatus())) {   // 보냄을 건너뛴 경우
                    returns.markCollecting(id, adminId);
                    returns.insertAdminHistory(orderNo, c.orderCode(), id, "취소교환반품상태", "승인", "회수중", "회수", adminId, ip);
                }
                returns.setReceived(id, box.deliveredAt(), adminId);
                returns.insertAdminHistory(orderNo, c.orderCode(), id, "회수입고", null, String.valueOf(box.quantity()), "회수품 창고 도착 (상자 " + dispatchId + ")", adminId, ip);
            } else if ("재발송".equals(shipmentType) && "회수중".equals(c.claimStatus())) {
                returns.exchangeLine(orderNo, c.orderCode(), c.claimQty(), adminId);
                if (returns.completeExchange(id, adminId) != 1) throw conflict("CLAIM_STATE", "신청 상태가 바뀌었습니다.");
                returns.insertAdminHistory(orderNo, c.orderCode(), id, "취소교환반품상태", "회수중", "완료", "교환 상품 배송완료", adminId, ip);
            }
        }
    }

    // ── 검수

    /**
     * @param sellerFault null = 귀책 그대로, true = 판매자 잘못(배송비 없음), false = 고객 사정
     */
    public record Inspect(String result, String grade, int restockQty, int quarantineQty, String memo, Boolean sellerFault) {
    }

    public void inspect(LoginAdmin a, long claimId, Inspect in, String ip) {
        a.requireDo("배송");
        if (!List.of("정상", "불량", "오염·훼손", "구성품누락").contains(in.result())) throw badReq("INSPECT_RESULT", "검수 결과를 골라 주세요.");
        if (in.restockQty() < 0 || in.quarantineQty() < 0 || in.restockQty() + in.quarantineQty() < 1) {
            throw badReq("INSPECT_QTY", "다시 팔 수량과 격리 수량을 적어 주세요.");
        }
        if (in.restockQty() > 0 && !"정상".equals(in.result())) throw badReq("INSPECT_RESTOCK", "정상인 상품만 다시 팔 수 있습니다.");
        actor.run(a.adminId(), ip, () -> {
            String restockYn = returns.findGradeRestock(in.grade());
            if (restockYn == null) throw badReq("INSPECT_GRADE", "등급을 골라 주세요.");
            if (in.restockQty() > 0 && !"Y".equals(restockYn)) throw badReq("INSPECT_RESTOCK", in.grade() + "등급은 다시 팔 수 없습니다 (격리로).");
            ReturnMapper.ClaimRow c = lock(claimId);
            if (!"회수중".equals(c.claimStatus()) || c.receivedAt() == null) throw conflict("CLAIM_STATE", "창고에 도착한 회수품만 검수할 수 있습니다.");
            int total = in.restockQty() + in.quarantineQty();
            // 도착한 회수 상자 줄마다 남은 (검수 안 한) 수량에 나눠 담음: 다시팔기 먼저
            List<ReturnMapper.ClaimBox> arrived = returns.findClaimBoxes(claimId).stream()
                    .filter(b -> "회수".equals(b.shipmentType()) && "배송완료".equals(b.shipmentStatus())).toList();
            List<ReturnMapper.InspectionRow> done = returns.findInspections(c.orderNo()).stream().filter(r -> r.claimId() == claimId).toList();
            int left = arrived.stream().mapToInt(ReturnMapper.ClaimBox::quantity).sum() - done.stream().mapToInt(ReturnMapper.InspectionRow::inspectedQty).sum();
            if (total > left) throw conflict("INSPECT_QTY", "검수할 수량이 " + left + "개 남았습니다.");
            if (in.sellerFault() != null) {
                String f = in.sellerFault() ? "판매자" : "고객(단순변심)";
                if (!f.equals(c.faultParty())) {
                    returns.setFault(claimId, f, a.adminId());
                    returns.insertAdminHistory(c.orderNo(), c.orderCode(), claimId, "귀책", c.faultParty(), f, "검수 결과로 귀책 변경", a.adminId(), ip);
                    if (in.sellerFault()) fees.refund(claimId, "관리자", a.adminId(), "판매자 잘못이라 반품·교환 배송비 돌려줌");
                }
            }
            int restock = in.restockQty(), quarantine = in.quarantineQty();
            int no = returns.nextInspectionNo(claimId);
            for (ReturnMapper.ClaimBox b : arrived) {
                int used = done.stream().filter(r -> r.dispatchItemId() == b.dispatchItemId()).mapToInt(ReturnMapper.InspectionRow::inspectedQty).sum();
                int room = b.quantity() - used;
                if (room <= 0 || restock + quarantine == 0) continue;
                int r = Math.min(room, restock);
                int q = Math.min(room - r, quarantine);
                restock -= r;
                quarantine -= q;
                returns.insertInspection(claimId, no, b.dispatchItemId(), r + q, in.result(), in.grade(), r, q, blank(in.memo()), a.adminId());
                if (r > 0) {
                    Integer stock = orders.lockStock(c.productId(), c.optionSeq());
                    returns.insertRestock(c.productId(), c.optionSeq(), r, (stock == null ? 0 : stock) + r, c.orderNo(), c.orderCode(), claimId, no, a.adminId());
                }
                if (q > 0) {
                    var ns = ReturnMapper.NewNonsale.builder().productId(c.productId()).optionSeq(c.optionSeq()).claimId(claimId).inspectionNo(no)
                            .reason(in.result() + " (" + in.grade() + "등급)").by(a.adminId()).build();
                    returns.insertNonsale(ns);
                    returns.insertNonsaleHistory(ns.getNonsaleStockId(), q, "반품 검수 격리", a.adminId());
                }
                no++;
            }
            returns.insertAdminHistory(c.orderNo(), c.orderCode(), claimId, "검수", null, in.result() + " " + in.grade() + "등급",
                    "다시팔기 " + in.restockQty() + " · 격리 " + in.quarantineQty(), a.adminId(), ip);
            admins.insertLog(a.adminId(), "등록", "배송", "검수", String.valueOf(claimId), total, ip);
        });
    }

    // ── 반품 완료 (환불)

    public record CompleteResult(long refundAmount, boolean refunded, String message) {
    }

    public CompleteResult complete(LoginAdmin a, long claimId, String ip) {
        a.requireDo("결제");
        record Done(long cancelId, long amount, String pgTid, String orderNo) {
        }
        Done done = actor.run(a.adminId(), ip, () -> {
            ReturnMapper.ClaimRow c = lock(claimId);
            if (!"반품".equals(c.claimType())) throw conflict("CLAIM_TYPE", "교환은 새 상품이 배송완료되면 자동으로 끝납니다.");
            if (!"회수중".equals(c.claimStatus()) || c.receivedAt() == null) throw conflict("CLAIM_STATE", "회수품이 도착한 반품만 완료할 수 있습니다.");
            if (returns.sumInspected(claimId) < c.claimQty()) throw conflict("INSPECT_FIRST", "검수를 먼저 끝내 주세요.");

            ReturnMapper.ReturnHead h = returns.findReturnHead(c.orderNo());
            List<ReturnMapper.ReturnLine> lines = returns.findReturnLines(c.orderNo(), true);
            ReturnMapper.ReturnLine line = lines.stream().filter(l -> l.orderCode() == c.orderCode()).findFirst().orElseThrow();
            long remaining = 0;
            boolean whole = true;
            for (ReturnMapper.ReturnLine l : lines) {
                if (l.bonus()) continue;   // 주문 전체가 돌아오는지는 증정 줄을 빼고 봄
                int left = l.quantity() - l.refundedQty() - (l.orderCode() == c.orderCode() ? c.claimQty() : 0);
                remaining += l.salePrice() * left;
                if (left > 0) whole = false;
            }
            boolean seller = c.faultParty() != null && c.faultParty().startsWith("판매자");
            if (line.bonus()) whole = false;   // 증정 줄(0원)은 돈·배송비·쿠폰을 건드리지 않음
            ReturnCalc.Result r;
            try {
                r = line.bonus() ? ReturnCalc.Result.NONE : ReturnCalc.of("반품", new ReturnCalc.Line(line.quantity(), line.refundedQty(), line.itemPayAmount(), line.itemUsedPoint()),
                        c.claimQty(), seller, c.feeMethod(), returnService.orderState(h, products.findShipping(), h.priorShippingRefund(),
                                h.priorShippingDeduction(), remaining, whole));
            } catch (ReturnCalc.Invalid e) {
                throw conflict("RETURN_FEE", e.getMessage());
            }
            if (r.feeMethod() == null) fees.refund(claimId, "관리자", a.adminId(), "판매자 잘못이라 반품 배송비 돌려줌");   // 따로 낸 배송비 (없으면 아무것도 안 함)
            // 줄 반품수량·상태 (쿠폰 되돌리기 전에: 줄 상태가 바뀌면 DB가 쿠폰 사용을 다시 확인)
            String before = line.itemStatus() == null ? "정상" : line.itemStatus();
            returns.returnLine(c.orderNo(), c.orderCode(), c.claimQty(), a.adminId());
            boolean lineDone = line.refundedQty() + c.claimQty() >= line.quantity();
            String after = lineDone && line.canceledQty() == 0 ? "반품" : "부분반품";
            if (!before.equals(after)) {
                returns.insertAdminHistory(c.orderNo(), c.orderCode(), claimId, "주문상세상태", before, after, "반품 완료", a.adminId(), ip);
            }
            if (r.point() > 0 && c.memberId() != null) {
                long balance = orders.lockPointBalance(c.memberId());
                claims.insertPointBack(c.memberId(), c.orderNo(), r.point(), "반품 복원", balance + r.point(), claims.findPointBackExpiry(c.orderNo()));
            }
            boolean coupon = false;
            if (lineDone && line.memberCouponId() != null) coupon = couponBack(line.memberCouponId(), a.adminId());
            if (whole && h.orderCouponId() != null) coupon = couponBack(h.orderCouponId(), a.adminId()) || coupon;
            if (returns.completeReturn(claimId, r, coupon, a.adminId()) != 1) throw conflict("CLAIM_STATE", "신청 상태가 바뀌었습니다.");
            returns.insertAdminHistory(c.orderNo(), c.orderCode(), claimId, "취소교환반품상태", "회수중", "완료",
                    "반품 완료 (환불 " + r.refundAmount() + "원)", a.adminId(), ip);
            admins.insertLog(a.adminId(), "수정", "결제", "신청", String.valueOf(claimId), null, ip);
            if (r.refundAmount() <= 0) return new Done(0, 0, null, c.orderNo());
            ClaimMapper.Approved approved = claims.findApproved(c.orderNo());
            if (approved == null) throw new IllegalStateException("환불할 카드 승인이 없음 order=" + c.orderNo());
            ClaimMapper.NewRefund nr = ClaimMapper.NewRefund.builder().paymentDetailId(approved.paymentDetailId()).claimId(claimId)
                    .requestKey("return-" + UUID.randomUUID()).amount(r.refundAmount()).createdBy(a.adminId()).build();
            claims.insertRefund(nr);   // 입고 전 환불(-20027)·과취소(-20002)는 DB가 막음
            return new Done(nr.getPaymentCancelId(), r.refundAmount(), approved.pgTid(), c.orderNo());
        });
        if (done.amount() == 0) return new CompleteResult(0, true, "반품을 완료했습니다 (돌려줄 금액 없음).");
        com.shop.order.RefundRunner.Outcome out = refunds.run(done.cancelId(), done.pgTid(), done.amount(), "반품 환불");
        tx.executeWithoutResult(st -> cancels.syncPayStatus(done.orderNo()));
        return switch (out) {
            case DONE -> new CompleteResult(done.amount(), true, "반품을 완료하고 " + done.amount() + "원을 카드 승인취소했습니다.");
            case WAITING_ACCOUNT -> new CompleteResult(done.amount(), true, "반품을 완료했습니다. 입금으로 결제한 주문이라 "
                    + done.amount() + "원은 고객이 환불 계좌를 인증하면 돌려줍니다 (무통장입금은 결제·환불 > 계좌 환불에서 송금 처리).");
            case FAILED -> new CompleteResult(done.amount(), false, "반품은 완료했지만 카드 승인취소가 실패했습니다. 결제·환불에서 다시 해 주세요.");
        };
    }

    private boolean couponBack(long memberCouponId, String by) {
        if (claims.restoreCoupon(memberCouponId, by) == 1) return true;
        claims.expireCoupon(memberCouponId, by);
        return false;
    }

    // ── 공통

    /** 결제 → 신청 순서로 잠금 (고객 신청과 같은 순서) */
    private ReturnMapper.ClaimRow lock(long claimId) {
        String orderNo = returns.findOrderNo(claimId);
        if (orderNo == null) throw new NotFoundException("신청을 찾을 수 없습니다.");
        orders.lockPayment(orderNo);
        ReturnMapper.ClaimRow c = returns.lockClaim(claimId);
        if (!List.of("반품", "교환").contains(c.claimType())) throw conflict("CLAIM_TYPE", "반품·교환 신청이 아닙니다.");
        return c;
    }

    private static String blank(String s) {
        return s == null || s.isBlank() ? null : s.trim();
    }

    private static AppException conflict(String code, String message) {
        return new AppException(HttpStatus.CONFLICT, code, message);
    }

    private static AppException badReq(String code, String message) {
        return new AppException(HttpStatus.BAD_REQUEST, code, message);
    }
}

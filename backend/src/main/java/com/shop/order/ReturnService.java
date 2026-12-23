package com.shop.order;

import com.shop.common.AppException;
import com.shop.common.NotFoundException;
import com.shop.config.ShopProperties;
import com.shop.product.ProductDetail;
import com.shop.product.ProductMapper;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.support.TransactionTemplate;

import java.time.LocalDateTime;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/**
 * 반품·교환 신청 (고객). 화면설계 '취소·교환·반품 신청': 받은 날부터 N일 안, 구매확정 전, 받은 수량만큼.
 * 신청 단계에서는 주문·재고·적립금·돈이 바뀌지 않음 (신청 행 + 주문이력만). 나머지는 관리자가 승인·회수·검수·완료할 때.
 * 철회는 회수 기사가 가져가기 전까지 (접수, 또는 승인됐지만 회수 상자를 아직 안 보냄).
 */
@Service
@RequiredArgsConstructor
public class ReturnService {

    private final ReturnMapper returns;
    private final ClaimMapper claims;
    private final OrderMapper orders;
    private final ProductMapper products;
    private final ShopProperties props;
    private final TransactionTemplate tx;
    private final ClaimFeeService fees;
    private final ClaimExtraMapper extras;

    public record Pick(int orderCode, int qty, Integer exchangeOptionSeq) {
    }

    /** photos: 첨부 사진 주소 (세션 확인을 마친 것, 3장까지) */
    public record Request(String type, String reasonType, String reasonDetail, String feeMethod, List<Pick> lines, List<String> photos) {
    }

    public record QuoteLine(int orderCode, String productName, String optionName, int qty, String exchangeOptionName,
                            long refund, long point, long returnFee, long remoteReturnFee, long shippingRefund, long shippingDeduction,
                            long refundAmount) {
    }

    public record Quote(String type, String faultParty, List<QuoteLine> lines, long returnFee, long shippingRefund, long shippingDeduction,
                        long refundAmount, long restoredPoint, String feeMethod, Pickup pickup) {

        /** 비회원 조회용: 회수지를 일부만 (실제 회수는 저장된 주소로) */
        Quote masked() {
            return new Quote(type, faultParty, lines, returnFee, shippingRefund, shippingDeduction, refundAmount, restoredPoint, feeMethod,
                    pickup == null ? null : new Pickup(com.shop.common.Masks.name(pickup.name()), com.shop.common.Masks.phone(pickup.phone()), "*****",
                            com.shop.common.Masks.address(pickup.address())));
        }
    }

    /** 회수지 = 배송 받은 곳 (다르면 고객센터로) */
    public record Pickup(String name, String phone, String zipcode, String address) {
    }

    /** 주문 상세에 보여 줄 반품 안내: 줄마다 신청 가능 수량, 배송비, 기한 */
    public record Info(Map<Integer, Integer> returnable, int days, long returnFee, long exchangeFee, long extraReturnFee,
                       String returnAddress, String returnPhone) {
    }

    public Info info(String orderNo, String orderStatus, String payStatus) {
        ProductDetail.Shipping s = products.findShipping();
        Map<Integer, Integer> m = new LinkedHashMap<>();
        long extra = 0;
        if (open(orderStatus, payStatus)) {
            ReturnMapper.ReturnHead h = returns.findReturnHead(orderNo);
            extra = h.extraReturnFee();
            for (ReturnMapper.ReturnLine l : returns.findReturnLines(orderNo, false)) {
                if (l.bonus()) continue;   // 증정 줄은 원래 상품을 반품하면 같이 (따로 신청 안 함)
                int n = returnable(l);
                if (n > 0) m.put(l.orderCode(), n);
            }
        }
        return new Info(m, days(), nz(s.returnFee()), nz(s.exchangeFee()), extra, s.returnAddress(), s.returnPhone());
    }

    public List<ReturnMapper.ExchangeOption> exchangeOptions(Owner owner, String orderNo, int orderCode, int qty) {
        mine(owner, returns.findReturnHead(orderNo));
        return returns.findExchangeOptions(orderNo, orderCode, Math.max(1, qty));
    }

    public Quote preview(Owner owner, String orderNo, Request req) {
        return plan(owner, orderNo, req, false).quote();
    }

    public record Result(Quote quote, List<Long> claimIds, String message) {
    }

    public Result request(Owner owner, String orderNo, Request req, String ip) {
        String by = owner.by();
        return tx.execute(st -> {
            orders.lockPayment(orderNo);
            Plan p = plan(owner, orderNo, req, true);
            List<Long> ids = new ArrayList<>();
            for (Item it : p.items()) {
                ReturnCalc.Result r = it.calc();
                ReturnMapper.NewReturn c = ReturnMapper.NewReturn.builder().orderNo(orderNo).orderCode(it.line().orderCode())
                        .type(p.quote().type()).qty(it.qty()).reasonType(req.reasonType()).reasonDetail(blank(req.reasonDetail()))
                        .faultParty(p.quote().faultParty()).returnFee(r.returnFee()).remoteReturnFee(r.remoteReturnFee()).feeMethod(r.feeMethod())
                        .shippingRefund(r.shippingRefund()).shippingDeduction(r.shippingDeduction()).refundAmount(r.refundAmount())
                        .restoredPoint(r.point())
                        .exchangeProductId(it.option() == null ? null : it.option().productId())
                        .exchangeOptionSeq(it.option() == null ? null : it.option().optionSeq())
                        .createdBy(by).build();
                returns.insertReturn(c);   // 신청수량 합계 초과는 DB가 막음 (-20039)
                List<String> ph = req.photos() == null ? List.of() : req.photos();
                if (!ph.isEmpty()) extras.setPhotos(c.getClaimId(), ph.get(0), ph.size() > 1 ? ph.get(1) : null, ph.size() > 2 ? ph.get(2) : null);
                ids.add(c.getClaimId());
                claims.insertHistory(orderNo, it.line().orderCode(), c.getClaimId(), "취소교환반품상태", null, "접수",
                        "고객 " + p.quote().type() + " 신청 (" + req.reasonType() + ")", ip);
            }
            String msg = p.quote().type() + " 신청을 받았습니다. 판매자가 확인하고 승인하면 회수 기사가 방문합니다"
                    + ("반품".equals(p.quote().type()) ? " (상품이 창고에 도착해 검수가 끝나면 환불됩니다)." : " (검수가 끝나면 새 상품을 보내 드립니다).");
            return new Result(p.quote(), ids, msg);
        });
    }

    /** 신청 철회: 접수, 또는 승인됐지만 회수 상자를 아직 안 보냄. 교환 재고를 뺐으면 돌려놓음 */
    public void withdraw(Owner owner, String orderNo, long claimId, String ip) {
        String by = owner.by();
        tx.executeWithoutResult(st -> {
            ReturnMapper.ClaimRow c = returns.lockClaim(claimId);
            if (c == null || !c.orderNo().equals(orderNo) || !owner.owns(c.memberId(), c.guestId())) {
                throw new NotFoundException("신청을 찾을 수 없습니다.");
            }
            if (!List.of("반품", "교환").contains(c.claimType())) throw conflict("WITHDRAW_TYPE", "취소는 철회할 수 없습니다.");
            if (!List.of("접수", "승인").contains(c.claimStatus())) {
                throw conflict("WITHDRAW_STATE", "회수가 시작된 신청은 철회할 수 없습니다. 고객센터로 문의해 주세요.");
            }
            undoApproval(c, by, "고객", null);
            if (returns.withdraw(claimId, by) != 1) throw conflict("WITHDRAW_STATE", "신청 상태가 바뀌었습니다. 새로고침해 주세요.");
            fees.refund(claimId, "고객", by, "신청 철회로 반품·교환 배송비 돌려줌");
            claims.insertHistory(orderNo, c.orderCode(), claimId, "취소교환반품상태", c.claimStatus(), "철회", "고객이 신청 철회", ip);
        });
    }

    /**
     * 승인으로 생긴 것 되돌리기 (철회·거절 공통): 회수 상자가 이미 나갔으면 막고, 안 나간 상자는 배송취소, 교환 재고는 교환취소복원.
     * @param actor 고객 / 관리자 (상품이력 처리한 사람)
     */
    public void undoApproval(ReturnMapper.ClaimRow c, String by, String actor, String adminId) {
        boolean sent = returns.findClaimBoxes(c.claimId()).stream()
                .anyMatch(b -> "회수".equals(b.shipmentType()) && List.of("배송중", "배송완료").contains(b.shipmentStatus()));
        if (sent) throw conflict("PICKUP_STARTED", "회수 기사가 이미 상품을 가져갔습니다. 도착한 뒤 처리해 주세요.");
        returns.cancelOpenBoxes(c.claimId(), by);
        if ("교환".equals(c.claimType()) && returns.countExchangeTaken(c.claimId()) > 0) {
            Integer stock = orders.lockStock(c.exchangeProductId(), c.exchangeOptionSeq());
            returns.insertExchangeStock(c.exchangeProductId(), c.exchangeOptionSeq(), c.claimQty(), (stock == null ? 0 : stock) + c.claimQty(),
                    c.orderNo(), c.orderCode(), c.claimId(), "교환취소복원", actor, adminId == null ? by : adminId);
        }
    }

    // ── 계산 (미리보기·신청 공통)

    private record Item(ReturnMapper.ReturnLine line, int qty, ReturnMapper.ExchangeOption option, ReturnCalc.Result calc) {
    }

    private record Plan(List<Item> items, Quote quote) {
    }

    private Plan plan(Owner owner, String orderNo, Request req, boolean lock) {
        ReturnMapper.ReturnHead h = mine(owner, returns.findReturnHead(orderNo));
        if (!open(h.orderStatus(), h.payStatus())) {
            String why = switch (h.orderStatus()) {
                case "주문접수", "상품준비중" -> "아직 받지 않은 주문입니다. 발송 전이면 취소를 신청해 주세요.";
                case "구매확정" -> "구매확정한 주문은 반품·교환할 수 없습니다. 고객센터로 문의해 주세요.";
                case "주문취소" -> "취소된 주문입니다.";
                default -> "지금은 반품·교환할 수 없는 주문입니다.";
            };
            throw conflict("RETURN_STATE", why);
        }
        String type = req.type();
        if (!"반품".equals(type) && !"교환".equals(type)) throw bad("RETURN_TYPE", "반품인지 교환인지 골라 주세요.");
        if (!List.of("단순변심", "상품불량", "오배송").contains(req.reasonType())) throw bad("RETURN_REASON", "사유를 골라 주세요.");
        if (req.lines() == null || req.lines().isEmpty()) throw bad("RETURN_PICK", "상품을 골라 주세요.");
        boolean seller = ReturnCalc.sellerFault(req.reasonType());
        if (seller && blank(req.reasonDetail()) == null) throw bad("RETURN_DETAIL", "상품불량·오배송은 어떤 문제인지 적어 주세요.");

        Map<Integer, ReturnMapper.ReturnLine> lines = new LinkedHashMap<>();
        returns.findReturnLines(orderNo, lock).forEach(l -> lines.put(l.orderCode(), l));
        Map<Integer, Pick> picks = new LinkedHashMap<>();
        for (Pick p : req.lines()) {
            if (picks.put(p.orderCode(), p) != null) throw bad("RETURN_PICK", "같은 상품을 두 번 골랐습니다.");
            ReturnMapper.ReturnLine l = lines.get(p.orderCode());
            if (l == null) throw bad("RETURN_PICK", "주문에 없는 상품입니다.");
            if (l.bonus()) throw bad("RETURN_BONUS", "증정 상품은 따로 신청할 수 없습니다. 원래 상품을 반품하면 같이 돌려보내 주세요.");
            int max = returnable(l);
            if (p.qty() < 1 || p.qty() > max) {
                throw conflict("RETURN_QTY", max == 0 ? l.productName() + "은(는) " + (expired(l) ? "받은 지 " + days() + "일이 지나 " : "")
                        + "반품·교환할 수 없습니다." : l.productName() + "은(는) " + max + "개까지 신청할 수 있습니다.");
            }
        }
        // 이번 신청이 다 끝났을 때 남는 상품 금액 / 주문 전체가 돌아오는지 (반품만, 증정 줄은 빼고 봄)
        long remaining = 0;
        boolean whole = "반품".equals(type);
        for (ReturnMapper.ReturnLine l : lines.values()) {
            if (l.bonus()) continue;
            int q = picks.containsKey(l.orderCode()) && "반품".equals(type) ? picks.get(l.orderCode()).qty() : 0;
            int left = l.quantity() - l.refundedQty() - q;
            remaining += l.salePrice() * left;
            if (left > 0) whole = false;
        }
        // 반품이면 증정 줄이 따라옴: 1+1 증정은 같은 수량, 사은품은 주문 전체가 돌아올 때 (교환은 원래 상품만)
        Map<Integer, Integer> followers = new LinkedHashMap<>();
        if ("반품".equals(type)) {
            for (ReturnMapper.ReturnLine l : lines.values()) {
                if (!l.bonus()) continue;
                int max = returnable(l);
                int q = l.parentOrderCode() != null ? (picks.containsKey(l.parentOrderCode()) ? Math.min(picks.get(l.parentOrderCode()).qty(), max) : 0)
                        : whole ? max : 0;
                if (q > 0) followers.put(l.orderCode(), q);
            }
        }
        ProductDetail.Shipping s = products.findShipping();
        long priorRefund = h.priorShippingRefund(), priorDeduction = h.priorShippingDeduction();
        List<Item> items = new ArrayList<>();
        List<QuoteLine> ql = new ArrayList<>();
        int i = 0;
        for (Pick p : picks.values()) {
            i++;
            ReturnMapper.ReturnLine l = lines.get(p.orderCode());
            ReturnMapper.ExchangeOption opt = null;
            if ("교환".equals(type)) {
                if (p.exchangeOptionSeq() == null) throw bad("EXCHANGE_OPTION", l.productName() + "의 교환받을 옵션을 골라 주세요.");
                opt = returns.findExchangeOptions(orderNo, l.orderCode(), p.qty()).stream()
                        .filter(o -> o.optionSeq() == p.exchangeOptionSeq()).findFirst()
                        .orElseThrow(() -> conflict("EXCHANGE_OPTION", "고른 옵션은 지금 교환할 수 없습니다 (품절·가격 다름)."));
            }
            ReturnCalc.Result r;
            try {
                r = ReturnCalc.of(type, new ReturnCalc.Line(l.quantity(), l.refundedQty(), l.itemPayAmount(), l.itemUsedPoint()), p.qty(), seller,
                        req.feeMethod(), orderState(h, s, priorRefund, priorDeduction, remaining, whole && i == picks.size()));
            } catch (ReturnCalc.Invalid e) {
                throw conflict("RETURN_FEE", e.getMessage());
            }
            priorRefund += r.shippingRefund();
            priorDeduction += r.shippingDeduction();
            items.add(new Item(l, p.qty(), opt, r));
            ql.add(new QuoteLine(l.orderCode(), l.productName(), l.optionName(), p.qty(), opt == null ? null : opt.optionName(), r.refund(),
                    r.point(), r.returnFee(), r.remoteReturnFee(), r.shippingRefund(), r.shippingDeduction(), r.refundAmount()));
        }
        for (Map.Entry<Integer, Integer> f : followers.entrySet()) {   // 증정 줄: 돈·배송비 없이 같이 회수
            ReturnMapper.ReturnLine l = lines.get(f.getKey());
            ReturnCalc.Result r = ReturnCalc.Result.NONE;
            items.add(new Item(l, f.getValue(), null, r));
            ql.add(new QuoteLine(l.orderCode(), l.productName() + " (증정)", l.optionName(), f.getValue(), null, 0, 0, 0, 0, 0, 0, 0));
        }
        Quote q = new Quote(type, ReturnCalc.faultParty(req.reasonType()), ql,
                items.stream().mapToLong(it -> it.calc().returnFee() + it.calc().remoteReturnFee()).sum(),
                items.stream().mapToLong(it -> it.calc().shippingRefund()).sum(),
                items.stream().mapToLong(it -> it.calc().shippingDeduction()).sum(),
                items.stream().mapToLong(it -> it.calc().refundAmount()).sum(),
                items.stream().mapToLong(it -> it.calc().point()).sum(),
                items.stream().map(it -> it.calc().feeMethod()).filter(m -> m != null).findFirst().orElse(null),
                new Pickup(h.receiverName(), h.receiverPhone(), h.zipcode(), h.roadAddress() + (h.addressDetail() == null ? "" : " " + h.addressDetail())));
        return new Plan(items, q);
    }

    /** 반품 계산용 주문 값 (관리자 완료 때도 씀) */
    public ReturnCalc.Order orderState(ReturnMapper.ReturnHead h, ProductDetail.Shipping s, long priorRefund, long priorDeduction,
                                       long remainingAfter, boolean whole) {
        return new ReturnCalc.Order(h.deliveryFee(), h.remoteAreaFee(), h.freeShippingReason(), priorRefund, priorDeduction,
                nz(s.baseFee()), nz(s.freeThreshold()), nz(s.returnFee()), nz(s.exchangeFee()), h.extraReturnFee(), remainingAfter, whole);
    }

    private ReturnMapper.ReturnHead mine(Owner owner, ReturnMapper.ReturnHead h) {
        if (h == null || !owner.owns(h.memberId(), h.guestId())) throw new NotFoundException("주문을 찾을 수 없습니다.");
        return h;
    }

    private static boolean open(String orderStatus, String payStatus) {
        return List.of("배송중", "배송완료").contains(orderStatus) && List.of("결제완료", "부분취소").contains(payStatus);
    }

    private int returnable(ReturnMapper.ReturnLine l) {
        if (l.deliveredQty() == 0 || expired(l)) return 0;
        return Math.max(0, Math.min(l.deliveredQty(), l.quantity() - l.refundedQty()) - l.claimedQty());
    }

    private boolean expired(ReturnMapper.ReturnLine l) {
        return l.lastDeliveredAt() != null && l.lastDeliveredAt().plusDays(days()).isBefore(LocalDateTime.now());
    }

    private int days() {
        return props.claim().returnDays();
    }

    private static long nz(Long v) {
        return v == null ? 0 : v;
    }

    private static String blank(String s) {
        return s == null || s.isBlank() ? null : s.trim();
    }

    static AppException conflict(String code, String message) {
        return new AppException(HttpStatus.CONFLICT, code, message);
    }

    static AppException bad(String code, String message) {
        return new AppException(HttpStatus.BAD_REQUEST, code, message);
    }
}

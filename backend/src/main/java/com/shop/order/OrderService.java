package com.shop.order;

import com.shop.auth.PhoneVerification;
import com.shop.cart.CartOwner;
import com.shop.cart.CartService;
import com.shop.common.AppException;
import com.shop.common.CipherBinding;
import com.shop.common.FieldCrypto;
import com.shop.common.NotFoundException;
import com.shop.common.Phones;
import com.shop.common.StockNotice;
import com.shop.config.ShopProperties;
import com.shop.product.ProductDetail;
import com.shop.product.ProductMapper;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.util.ArrayList;
import java.util.List;

import static com.shop.common.Texts.trimToNull;

/**
 * 주문서와 주문 저장 (회원·비회원). 비회원은 등급 할인·적립·쿠폰·적립금 없이, 휴대폰 인증을 마친 번호로 주문마다 비회원 1행. 금액은 OrderPricing 한 곳에서 계산하고, 저장할 때 다시 계산해서 화면 금액과 다르면 막음.
 * 재고·적립금은 주문할 때 빼지 않고 결제완료 때 뺌 (2026-12-02 재고 결정과 같은 기준, PaymentService.complete).
 */
@Service
@RequiredArgsConstructor
public class OrderService {

    private static final int MAX_LINES = 50;

    private final OrderMapper orders;
    private final VirtualAccounts virtualAccounts;
    private final ProductMapper products;
    private final PaymentService payments;
    private final DepositMapper deposits;
    private final RefundAccountService refundAccounts;
    private final CancelService cancels;
    private final ReturnService returns;
    private final ConfirmService confirms;
    private final GuestMapper guests;
    private final ClaimMapper claims;
    private final DispatchMapper dispatches;
    private final FieldCrypto crypto;
    private final ShopProperties props;

    // ── 요청·응답

    /** 장바구니에서 고른 줄(cartIds) 또는 바로구매(items) 중 하나 */
    public record Pick(List<Long> cartIds, List<CartService.AddLine> items) {
        boolean fromCart() {
            return cartIds != null && !cartIds.isEmpty();
        }
    }

    public record SheetLine(long productId, int optionSeq, String productName, String optionName, String imageUrl,
                            long unitPrice, long originalUnitPrice, int quantity, long itemAmount, Integer stockLeft, String problem,
                            /** 진행 중 행사: 1+1 · 특가 (unitPrice가 이미 특가) · 없으면 null */
                            String promoLabel) {
    }

    /** 0원으로 같이 받는 상품. kind: 1+1 (같은 옵션 같은 수량) · 사은품 (상품금액이 기준 이상이면 1개) */
    public record BonusView(String kind, String promotionName, long productId, int optionSeq, String productName, String optionName,
                            String imageUrl, int quantity) {
    }

    public record BuyerView(String name, String phone, String email, String gradeName, java.math.BigDecimal gradeDiscountRate,
                            java.math.BigDecimal pointRate, long pointBalance, boolean minor) {
    }

    /** pickupPlace·pickupPhone: 방문수령 받는 곳 (반품지 창고와 같음) */
    public record Policy(long baseFee, long freeThreshold, int shipWithinDays, int paymentDueHours, String shippingGuide,
                         String pickupPlace, String pickupPhone) {
    }

    /** 고른 쿠폰: 주문쿠폰 1장 + 상품 줄마다 1장 */
    public record CouponChoice(Long orderCouponId, List<LineCoupon> lineCoupons) {
        static final CouponChoice NONE = new CouponChoice(null, List.of());

        List<Long> ids() {
            List<Long> ids = new ArrayList<>();
            if (orderCouponId != null) ids.add(orderCouponId);
            if (lineCoupons != null) lineCoupons.forEach(l -> ids.add(l.memberCouponId()));
            return ids;
        }
    }

    public record LineCoupon(long productId, int optionSeq, long memberCouponId) {
    }

    /** 주문서에 보여 줄 내 쿠폰. lineKeys = 쓸 수 있는 상품 줄 (상품ID-옵션번호), estimate = 이 주문에서 깎일 금액(대략) */
    public record CouponView(long memberCouponId, String couponName, boolean forOrder, boolean stackable, java.time.LocalDateTime expiresAt,
                             String discountType, long discountValue, Long maxDiscountAmount, long minOrderAmount, boolean minOk,
                             List<String> lineKeys, long estimate) {
    }

    public record Sheet(String entryPath, List<SheetLine> lines, boolean orderable, BuyerView buyer,
                        List<OrderMapper.Address> addresses, OrderMapper.Notice notice, OrderPricing.Result pricing, Policy policy,
                        List<CouponView> coupons, CouponChoice appliedCoupons, String couponError,
                        /** 1+1 증정·사은품 (0원). 사은품 기준은 특가 반영 상품금액(쿠폰 전) */
                        List<BonusView> bonuses) {
    }

    public record Receiver(String name, String phone, String zipcode, String roadAddress, String addressDetail, String message,
                           boolean pickup) {
    }

    public record CreateRequest(Pick pick, Receiver receiver, CouponChoice coupons, long usePoint, boolean agreed, long termsId,
                                String requestKey, long expectedFinalAmount, String orderMemo) {
    }

    /** guestId: 비회원 주문이면 그 비회원 (세션에 조회 권한을 남기려고, 화면에는 안 보냄) */
    public record Created(String orderNo, long finalAmount, boolean paid,
                          @com.fasterxml.jackson.annotation.JsonIgnore Long guestId) {
    }

    // ── 주문서

    public Sheet sheet(long memberId, Pick pick, String zipcode, long usePoint, CouponChoice choice, boolean pickup) {
        return sheetFor(buyer(memberId), CartOwner.member(memberId), pick, zipcode, usePoint, choice, pickup);
    }

    /** 비회원 주문서: 등급·적립금·쿠폰·저장 배송지 없음. guestKey = 비회원 장바구니 쿠키 (바로구매면 없어도 됨) */
    public Sheet guestSheet(String guestKey, Pick pick, String zipcode, boolean pickup) {
        return sheetFor(guestBuyer(null, null, null), CartOwner.guest(guestKey), pick, zipcode, 0, CouponChoice.NONE, pickup);
    }

    private Sheet sheetFor(OrderMapper.Buyer buyer, CartOwner cart, Pick pick, String zipcode, long usePoint, CouponChoice choice,
                           boolean pickup) {
        Long memberId = cart.memberId();
        List<Picked> picked = resolve(cart, pick);
        ProductDetail.Shipping policy = products.findShipping();
        long remote = !pickup && zipcode != null && zipcode.matches("\\d{5}") ? orders.remoteFee(zipcode) : 0;
        List<OrderMapper.MyCoupon> mine = memberId == null ? List.of() : orders.findUsableCoupons(memberId);
        long productAmount = picked.stream().mapToLong(p -> p.row().unitPrice() * p.quantity()).sum();
        Applied applied;
        String couponError = null;
        try {
            applied = plan(picked, mine, choice == null ? CouponChoice.NONE : choice, productAmount);
        } catch (AppException e) {   // 미리보기에서는 막지 않고 쿠폰 없이 계산해 이유를 보여 줌
            applied = Applied.none(picked.size());
            couponError = e.getMessage();
        }
        OrderPricing.Result pricing = price(picked, buyer, applied, Math.max(0, usePoint), remote, policy, pickup);
        if (usePoint > pricing.maxUsablePoint()) {
            pricing = price(picked, buyer, applied, pricing.maxUsablePoint(), remote, policy, pickup);   // 미리보기는 쓸 수 있는 만큼으로 맞춰 보여 줌
        }
        List<SheetLine> lines = picked.stream().map(Picked::view).toList();
        return new Sheet(pick.fromCart() ? "장바구니" : "바로구매", lines, lines.stream().allMatch(l -> l.problem() == null),
                new BuyerView(buyer.memberName(), buyer.memberPhone(), buyer.memberEmail(), buyer.gradeName(),
                        buyer.discountRate(), buyer.pointRate(), buyer.totalPoint(), buyer.minor()),
                memberId == null ? List.of() : orders.findAddresses(memberId), orders.findOrderNotice(), pricing,
                new Policy(policy.baseFee(), policy.freeThreshold(), props.order().shipWithinDays(),
                        props.order().paymentDueHours(), policy.shippingGuide(), policy.returnAddress(), policy.returnPhone()),
                couponViews(mine, picked, productAmount), applied.choice(picked), couponError,
                bonuses(picked, productAmount).stream().map(Bonus::view).toList());
    }

    // ── 주문 저장 (주문접수 + 상품 줄 + 결제 미결제). 0원이면 같은 트랜잭션에서 결제완료 처리까지

    @Transactional
    public Created create(long memberId, CreateRequest req, String channel, String ip) {
        String existing = orders.findOrderNoByRequestKey(req.requestKey(), memberId);
        if (existing != null) return already(existing);
        return place(buyer(memberId), CartOwner.member(memberId), null, req, channel, ip);
    }

    /** 비회원 주문자 (휴대폰은 인증을 마친 번호) */
    public record GuestOrderer(String name, String phone, String email) {
    }

    /**
     * 비회원 주문: 비회원 1행(휴대폰 인증 Y) + 비회원휴대전화인증이력(주문전·성공) + 주문을 한 트랜잭션.
     * 등급 할인·적립·쿠폰·적립금 없음. 장바구니에서 주문했으면 그 줄을 바로 지움 (비회원은 결제 때 장바구니 쿠키를 모를 수 있어서).
     */
    @Transactional
    public Created createGuest(GuestOrderer o, PhoneVerification.Attempt verified, String guestKey, CreateRequest req, String channel, String ip) {
        String existing = guests.findOrderNoByRequestKey(req.requestKey(), verified.phone());
        if (existing != null) return already(existing);
        if (req.usePoint() != 0 || (req.coupons() != null && !req.coupons().ids().isEmpty())) {
            throw new AppException(HttpStatus.BAD_REQUEST, "GUEST_BENEFIT", "쿠폰·적립금은 회원만 쓸 수 있습니다.");
        }
        String name = o.name() == null ? "" : o.name().trim();
        if (name.isEmpty() || name.length() > 50) throw new AppException(HttpStatus.BAD_REQUEST, "VALIDATION", "주문하시는 분 이름을 확인해 주세요.");
        String email = trimToNull(o.email());
        if (email != null && (email.length() > 100 || !email.matches("[^@\\s]+@[^@\\s]+\\.[^@\\s]+"))) {
            throw new AppException(HttpStatus.BAD_REQUEST, "VALIDATION", "이메일 주소를 확인해 주세요.");
        }
        GuestMapper.NewGuest g = GuestMapper.NewGuest.builder().name(name).phone(verified.phone()).email(email)
                .verifiedAt(verified.verifiedAt()).txId(verified.txId()).privacyYears(props.guest().privacyYears()).build();
        guests.insertGuest(g);
        guests.insertAuth(g.getGuestId(), "주문전", true, verified.sentAt(), verified.verifiedAt(), verified.expiresAt(),
                verified.tries(), verified.txId(), ip);
        Created c = place(guestBuyer(name, verified.phone(), email), CartOwner.guest(guestKey), g.getGuestId(), req, channel, ip);
        if (req.pick().fromCart()) orders.deleteGuestCartLines(guestKey, req.pick().cartIds());
        return new Created(c.orderNo(), c.finalAmount(), c.paid(), g.getGuestId());
    }

    private Created already(String orderNo) {
        OrderMapper.PayState s = orders.lockPayment(orderNo);
        return new Created(orderNo, s.finalAmount(), "결제완료".equals(s.payStatus()), s.guestId());
    }

    /** 회원·비회원 공통: 주문접수 + 상품 줄 + 결제(미결제). 0원이면 같은 트랜잭션에서 결제완료 처리까지 */
    private Created place(OrderMapper.Buyer buyer, CartOwner cart, Long guestId, CreateRequest req, String channel, String ip) {
        Long memberId = cart.memberId();
        if (!req.agreed()) {
            throw new AppException(HttpStatus.BAD_REQUEST, "ORDER_AGREE", "주문 내용 확인에 동의해 주세요.");
        }
        OrderMapper.Notice notice = orders.findOrderNotice();
        if (notice == null || notice.termsId() != req.termsId()) {
            throw new AppException(HttpStatus.CONFLICT, "ORDER_NOTICE_CHANGED", "주문 안내 내용이 바뀌었습니다. 다시 확인해 주세요.");
        }
        Receiver r = req.receiver();
        String phone = Phones.normalize(r.phone());
        if (phone == null) throw new AppException(HttpStatus.BAD_REQUEST, "VALIDATION", "받는 분 휴대폰 번호를 확인해 주세요.");
        if (!r.pickup()) {   // 택배는 주소 필수 (방문수령은 창고에서 받아 주소가 없음)
            if (r.zipcode() == null || !r.zipcode().matches("\\d{5}")) throw new AppException(HttpStatus.BAD_REQUEST, "VALIDATION", "우편번호는 숫자 5자리입니다.");
            if (r.roadAddress() == null || r.roadAddress().isBlank()) throw new AppException(HttpStatus.BAD_REQUEST, "VALIDATION", "주소를 입력해 주세요.");
        }

        List<Picked> picked = resolve(cart, req.pick());
        for (Picked p : picked) {
            if (p.problem() != null) {
                throw new AppException(HttpStatus.CONFLICT, "ORDER_LINE", p.row().productName() + " (" + p.row().optionName() + "): " + p.problem());
            }
        }
        ProductDetail.Shipping policy = products.findShipping();
        CouponChoice choice = req.coupons() == null ? CouponChoice.NONE : req.coupons();
        List<Long> couponIds = choice.ids();
        List<OrderMapper.MyCoupon> locked = couponIds.isEmpty() || memberId == null ? List.of() : orders.lockCoupons(memberId, couponIds);
        long productAmount = picked.stream().mapToLong(p -> p.row().unitPrice() * p.quantity()).sum();
        Applied applied = plan(picked, locked, choice, productAmount);
        OrderPricing.Result pr = price(picked, buyer, applied, req.usePoint(), r.pickup() ? 0 : orders.remoteFee(r.zipcode()), policy, r.pickup());
        if (req.usePoint() < 0 || req.usePoint() > pr.maxUsablePoint()) {
            throw new AppException(HttpStatus.CONFLICT, "ORDER_POINT",
                    "적립금은 " + String.format("%,d", pr.maxUsablePoint()) + "원까지 쓸 수 있습니다.");
        }
        if (pr.finalAmount() != req.expectedFinalAmount()) {
            throw new AppException(HttpStatus.CONFLICT, "ORDER_PRICE_CHANGED", "가격이나 배송비가 바뀌었습니다. 금액을 다시 확인해 주세요.");
        }

        String orderNo = orders.nextOrderNo();
        orders.insertOrder(NewOrder.builder()
                .orderNo(orderNo).requestKey(req.requestKey()).entryPath(req.pick().fromCart() ? "장바구니" : "바로구매")
                .channel(channel).ip(ip).memberId(memberId).guestId(guestId).by(memberId != null ? "member:" + memberId : "GUEST")
                .ordererName(buyer.memberName())
                .ordererPhoneEnc(crypto.encrypt(buyer.memberPhone(), CipherBinding.orderPhone(orderNo))).ordererPhoneHash(crypto.phoneHash(buyer.memberPhone()))
                .ordererEmailEnc(crypto.encrypt(buyer.memberEmail(), CipherBinding.orderEmail(orderNo))).ordererEmailHash(crypto.emailHash(buyer.memberEmail()))
                // 비회원은 등급·할인율·적립률을 비워 둠 (설계: 비회원은 NULL)
                .gradeName(buyer.gradeName()).gradeDiscountRate(memberId == null ? null : buyer.discountRate())
                .pointRate(memberId == null ? null : buyer.pointRate())
                .productAmount(pr.productAmount()).orderCouponId(applied.order() == null ? null : applied.order().memberCouponId())
                .couponDiscount(pr.couponDiscount()).gradeDiscount(pr.gradeDiscount())
                .usedPoint(pr.usedPoint()).deliveryFee(pr.deliveryFee()).freeShippingReason(pr.freeShippingReason())
                .remoteAreaFee(pr.remoteAreaFee()).finalAmount(pr.finalAmount()).expectedPoint(pr.expectedPoint())
                .receiverName(r.name().trim()).receiverPhone(phone).receiptMethod(r.pickup() ? "방문수령" : "택배")
                .zipcode(r.pickup() ? null : r.zipcode()).roadAddress(r.pickup() ? null : r.roadAddress().trim())
                .addressDetail(r.pickup() ? null : trimToNull(r.addressDetail())).deliveryMessage(trimToNull(r.message()))
                .paymentDueHours(props.order().paymentDueHours()).termsId(notice.termsId())
                .minorYn(buyer.minor() ? "Y" : "N").orderMemo(trimToNull(req.orderMemo()))
                .build());
        for (int i = 0; i < picked.size(); i++) {
            OrderMapper.OptionRow o = picked.get(i).row();
            OrderPricing.LineResult lr = pr.lines().get(i);
            int qty = picked.get(i).quantity();
            boolean special = o.specialPromotionId() != null;
            orders.insertOrderLine(NewOrderLine.builder()
                    .specialPromotionId(o.specialPromotionId()).specialDiscount(special ? o.specialUnitDiscount() * qty : null)
                    .orderNo(orderNo).orderCode(i + 1).productId(o.productId()).optionSeq(o.optionSeq())
                    .productName(o.productName()).optionName(o.optionName()).optionCode(o.optionCode()).imageUrl(o.imageUrl())
                    .originalPrice(o.originalUnitPrice()).optionAddPrice(o.addPrice()).salePrice(o.unitPrice()).unitCost(o.unitCost())
                    .quantity(qty).itemAmount(o.unitPrice() * qty)
                    .memberCouponId(applied.lines()[i] == null ? null : applied.lines()[i].memberCouponId())
                    .productCouponDiscount(lr.productCouponDiscount()).itemCouponDiscount(lr.itemCouponDiscount())
                    .itemGradeDiscount(lr.gradeDiscount()).itemUsedPoint(lr.usedPoint()).itemPayAmount(lr.payAmount()).itemPoint(lr.point())
                    .build());
        }
        // 1+1 증정·사은품: 0원 줄 (재고는 결제완료 때 다른 줄과 같이 뺌, 취소·반품은 원래 상품을 따라감)
        int code = picked.size();
        for (Bonus b : bonuses(picked, productAmount)) {
            OrderMapper.OptionRow o = b.row();
            code++;
            orders.insertOrderLine(NewOrderLine.builder()
                    .orderNo(orderNo).orderCode(code).productId(o.productId()).optionSeq(o.optionSeq())
                    .productName(o.productName()).optionName(o.optionName()).optionCode(o.optionCode()).imageUrl(o.imageUrl())
                    .originalPrice(o.originalUnitPrice()).optionAddPrice(o.addPrice()).salePrice(0).unitCost(o.unitCost())
                    .quantity(b.quantity()).itemAmount(0).bonusYn("Y").promotionId(b.promotionId())
                    .parentOrderCode(b.parent() == null ? null : b.parent() + 1)
                    .build());
        }
        orders.insertPayment(orderNo);
        // 쿠폰을 이 주문에 잡아 둠 (결제기한까지). 주문이 취소되면 DB가 바로 풀어 줌 (TRG_ORDERS_CANCEL_COUPON)
        for (Long id : couponIds) {
            if (orders.reserveCoupon(id, memberId, orderNo) != 1) {
                throw new AppException(HttpStatus.CONFLICT, "ORDER_COUPON", "쿠폰을 쓸 수 없습니다. 주문서를 다시 열어 주세요.");
            }
        }

        boolean paid = false;
        if (pr.finalAmount() == 0) {   // 적립금으로 전부 낸 주문: PG 없이 바로 결제완료
            payments.complete(orders.lockPayment(orderNo));
            paid = true;
        }
        return new Created(orderNo, pr.finalAmount(), paid, guestId);
    }

    // ── 고객이 결제 전에 취소

    @Transactional
    public void cancelUnpaid(Owner owner, String orderNo, String ip) {
        OrderMapper.PayState s = orders.lockPayment(orderNo);
        if (s == null || !owner.owns(s.memberId(), s.guestId())) throw new NotFoundException("주문을 찾을 수 없습니다.");
        if ("주문취소".equals(s.orderStatus())) return;
        if (!"미결제".equals(s.payStatus()) || !"주문접수".equals(s.orderStatus())) {
            throw new AppException(HttpStatus.CONFLICT, "ORDER_PAID", "결제한 주문은 주문 상세에서 취소 신청을 해 주세요.");
        }
        if (s.pendingCount() > 0) {
            throw new AppException(HttpStatus.CONFLICT, "PAY_PENDING", "결제를 확인하고 있습니다. 잠시 뒤 다시 시도해 주세요.");
        }
        virtualAccounts.close(s.paymentId(), "결제 전 주문 취소");   // 입금 대기 중이던 가상계좌·무통장도 접음
        orders.cancelOrder(orderNo, "고객취소");
        orders.insertOrderHistory(orderNo, "주문접수", "주문취소", "고객", "결제 전 고객 취소", ip);
    }

    // ── 조회

    public List<OrderMapper.CardCompany> cardCompanies() {
        return orders.cardCompanies();
    }

    public List<OrderMapper.OrderSummary> myOrders(long memberId) {
        return orders.findMyOrders(memberId);
    }

    /** cancelable: 줄번호 → 지금 바로 취소할 수 있는 수량 (발송 전 결제된 주문만), claims: 취소·반품 기록, returns: 반품·교환 신청 가능 수량·배송비·기한 */
    public record OrderView(OrderMapper.OrderHead head, List<OrderMapper.OrderLineView> lines,
                            java.util.Map<Integer, Integer> cancelable, List<ClaimMapper.ClaimView> claims,
                            List<DispatchMapper.CustomerBox> boxes, ReturnService.Info returns,
                            ConfirmService.Info confirm,
                            /** 입금 대기면 입금할 곳 (가상계좌·무통장입금), 아니면 null */
                            DepositMapper.DepositInfo deposit,
                            /** 계좌로 돌려줄 환불이 있으면 (환불 계좌 1원 인증), 아니면 null */
                            RefundAccountService.Info refund,
                            /** 결제사 결과를 확인하는 중 (새 결제·취소를 막고 기다리게 함) */
                            boolean payChecking) {

        /** 비회원 조회용 (보안 기준서 6.8): 휴대폰 인증을 했어도 화면이 남에게 보일 수 있어 개인정보는 일부만. 금액·배송 상태는 그대로 */
        OrderView masked() {
            return new OrderView(head.masked(), lines, cancelable, claims.stream().map(ClaimMapper.ClaimView::masked).toList(), boxes, returns, confirm,
                    deposit, refund, payChecking);
        }
    }

    public OrderView detail(Owner owner, String orderNo) {
        OrderMapper.OrderHead head = orders.findOrderHead(orderNo, owner.memberId(), owner.guestId());
        if (head == null) throw new NotFoundException("주문을 찾을 수 없습니다.");
        return new OrderView(head, orders.findOrderLines(orderNo), cancels.cancelable(orderNo, head.orderStatus(), head.payStatus()),
                claims.findClaims(orderNo), dispatches.customerBoxes(orderNo),
                returns.info(orderNo, head.orderStatus(), head.payStatus()), confirms.info(orderNo),
                "주문접수".equals(head.orderStatus()) ? deposits.findDepositInfo(orderNo) : null, refundAccounts.info(orderNo),
                orders.isPayChecking(orderNo));
    }

    // ── 안쪽

    private record Picked(OrderMapper.OptionRow row, int quantity, String problem) {
        SheetLine view() {
            return new SheetLine(row.productId(), row.optionSeq(), row.productName(), row.optionName(), row.imageUrl(),
                    row.unitPrice(), row.originalUnitPrice(), quantity, row.unitPrice() * quantity, StockNotice.left(row.stockQty()), problem,
                    row.bogoPromotionId() != null ? "1+1" : row.specialPromotionId() != null ? "특가" : null);
        }
    }

    /** 0원 증정 줄. parent = 1+1이면 원래 줄 순서(0부터), 사은품은 null */
    private record Bonus(OrderMapper.OptionRow row, int quantity, long promotionId, String kind, String promotionName, Integer parent) {
        BonusView view() {
            return new BonusView(kind, promotionName, row.productId(), row.optionSeq(), row.productName(), row.optionName(), row.imageUrl(), quantity);
        }
    }

    /**
     * 1+1: 진행 중인 상품은 같은 옵션을 같은 수량만큼 0원으로 더 줌 (재고는 두 배가 필요, resolve에서 확인).
     * 사은품: 상품금액(특가 반영, 쿠폰·등급할인 전)이 기준 이상인 행사마다 1개. 사은품이 다 나갔으면 조용히 빠짐.
     */
    private List<Bonus> bonuses(List<Picked> picked, long productAmount) {
        List<Bonus> out = new ArrayList<>();
        for (int i = 0; i < picked.size(); i++) {
            OrderMapper.OptionRow r = picked.get(i).row();
            if (r.bogoPromotionId() != null) {
                out.add(new Bonus(r, picked.get(i).quantity(), r.bogoPromotionId(), "1+1", orders.findPromotionName(r.bogoPromotionId()), i));
            }
        }
        for (OrderMapper.GiftPromo g : orders.findActiveGifts()) {
            if (productAmount < g.minOrderAmount()) continue;
            OrderMapper.OptionRow gift = orders.findOption(g.giftProductId(), g.giftOptionSeq());
            if (gift == null || !gift.giftable()) continue;
            out.add(new Bonus(gift, 1, g.promotionId(), "사은품", g.promotionName(), null));
        }
        return out;
    }

    /** 비회원 주문자: 등급·할인·적립·적립금 없음, 미성년 여부는 알 수 없어 N */
    private static OrderMapper.Buyer guestBuyer(String name, String phone, String email) {
        return new OrderMapper.Buyer(0, name, phone, email, null, "정상", null, java.math.BigDecimal.ZERO, java.math.BigDecimal.ZERO,
                "N", 0, java.time.LocalDate.now());
    }

    private OrderMapper.Buyer buyer(long memberId) {
        OrderMapper.Buyer b = orders.findBuyer(memberId);
        if (b == null) throw new NotFoundException("회원 정보를 찾을 수 없습니다.");
        if (!"정상".equals(b.memberStatus())) {
            throw new AppException(HttpStatus.FORBIDDEN, "MEMBER_STATUS", "지금 회원 상태(" + b.memberStatus() + ")로는 주문할 수 없습니다.");
        }
        return b;
    }

    /** 고른 줄을 지금 상품 값으로. 같은 옵션이 두 번 오면 합침 */
    private List<Picked> resolve(CartOwner cart, Pick pick) {
        List<long[]> wanted = new ArrayList<>();   // productId, optionSeq, qty
        if (pick == null || (!pick.fromCart() && (pick.items() == null || pick.items().isEmpty()))) {
            throw new AppException(HttpStatus.BAD_REQUEST, "ORDER_EMPTY", "주문할 상품을 골라 주세요.");
        }
        if (pick.fromCart()) {
            List<OrderMapper.CartPick> cp = cart.memberId() == null && cart.guestKey() == null ? List.of()
                    : orders.findCartPicks(cart.memberId(), cart.guestKey(), pick.cartIds());
            if (cp.size() != pick.cartIds().size()) {
                throw new AppException(HttpStatus.CONFLICT, "ORDER_CART_CHANGED", "장바구니가 바뀌었습니다. 장바구니에서 다시 주문해 주세요.");
            }
            cp.forEach(c -> wanted.add(new long[]{c.productId(), c.optionSeq(), c.quantity()}));
        } else {
            for (CartService.AddLine l : pick.items()) {
                if (l.quantity() < 1 || l.quantity() > props.cart().maxQuantity()) {
                    throw new AppException(HttpStatus.BAD_REQUEST, "ORDER_QTY", "수량은 1~" + props.cart().maxQuantity() + "개입니다.");
                }
                long[] same = wanted.stream().filter(w -> w[0] == l.productId() && w[1] == l.optionSeq()).findFirst().orElse(null);
                if (same != null) same[2] += l.quantity();
                else wanted.add(new long[]{l.productId(), l.optionSeq(), l.quantity()});
            }
        }
        if (wanted.size() > MAX_LINES) {
            throw new AppException(HttpStatus.BAD_REQUEST, "ORDER_TOO_MANY", "한 번에 " + MAX_LINES + "가지까지 주문할 수 있습니다.");
        }
        List<Picked> out = new ArrayList<>();
        for (long[] w : wanted) {
            OrderMapper.OptionRow row = orders.findOption(w[0], (int) w[1]);
            if (row == null) throw new AppException(HttpStatus.CONFLICT, "ORDER_LINE", "판매하지 않는 상품이 있습니다.");
            int qty = (int) w[2];
            int need = row.bogoPromotionId() == null ? qty : qty * 2;   // 1+1은 증정분까지
            String problem = !row.buyable() ? "품절되었거나 판매가 중지되었습니다."
                    : need > row.stockQty() ? (row.bogoPromotionId() == null ? StockNotice.shortMessage(row.stockQty())
                    : "1+1 증정분까지 " + need + "개가 필요합니다. " + StockNotice.shortMessage(row.stockQty())) : null;
            out.add(new Picked(row, qty, problem));
        }
        return out;
    }

    private static OrderPricing.Result price(List<Picked> picked, OrderMapper.Buyer b, Applied applied, long usePoint, long remote,
                                             ProductDetail.Shipping policy, boolean pickup) {
        List<OrderPricing.Line> lines = new ArrayList<>();
        for (int i = 0; i < picked.size(); i++) {
            Picked p = picked.get(i);
            long amount = p.row().unitPrice() * p.quantity();
            OrderMapper.MyCoupon c = applied.lines()[i];
            long pc = c == null ? 0 : OrderPricing.couponDiscount(amount, c.discountType(), c.discountValue(), c.maxDiscountAmount());
            lines.add(new OrderPricing.Line(amount, "Y".equals(p.row().freeShippingYn()), pc));
        }
        return OrderPricing.of(lines, applied.order() == null ? null : applied.order().rule(), b.discountRate(), b.pointRate(),
                b.gradeFree(), usePoint, b.totalPoint(), remote, policy.baseFee(), policy.freeThreshold(), pickup);
    }

    // ── 쿠폰 고르기 규칙 (DB PR_CHECK_COUPON_USE와 같은 기준 + 같이 쓰기). 어기면 이유를 담아 409

    record Applied(OrderMapper.MyCoupon order, OrderMapper.MyCoupon[] lines) {
        static Applied none(int n) {
            return new Applied(null, new OrderMapper.MyCoupon[n]);
        }

        CouponChoice choice(List<Picked> picked) {
            List<LineCoupon> lc = new ArrayList<>();
            for (int i = 0; i < lines.length; i++) {
                if (lines[i] != null) lc.add(new LineCoupon(picked.get(i).row().productId(), picked.get(i).row().optionSeq(), lines[i].memberCouponId()));
            }
            return new CouponChoice(order == null ? null : order.memberCouponId(), lc);
        }
    }

    private static Applied plan(List<Picked> picked, List<OrderMapper.MyCoupon> mine, CouponChoice choice, long productAmount) {
        Applied a = Applied.none(picked.size());
        java.util.Map<Long, OrderMapper.MyCoupon> byId = new java.util.HashMap<>();
        mine.forEach(c -> byId.put(c.memberCouponId(), c));
        java.util.Set<Long> used = new java.util.HashSet<>();
        List<OrderMapper.MyCoupon> all = new ArrayList<>();
        OrderMapper.MyCoupon oc = null;
        if (choice.orderCouponId() != null) {
            oc = usable(byId, choice.orderCouponId(), used, productAmount);
            if (!oc.forOrder()) throw couponError("'" + oc.couponName() + "'은 상품 쿠폰입니다. 상품에 적용해 주세요.");
            all.add(oc);
        }
        if (choice.lineCoupons() != null) {
            for (LineCoupon l : choice.lineCoupons()) {
                int i = indexOf(picked, l.productId(), l.optionSeq());
                if (i < 0) throw couponError("주문하지 않는 상품에 쿠폰을 골랐습니다.");
                if (a.lines()[i] != null) throw couponError("한 상품에는 쿠폰을 1장만 쓸 수 있습니다.");
                OrderMapper.MyCoupon c = usable(byId, l.memberCouponId(), used, productAmount);
                if (c.forOrder()) throw couponError("'" + c.couponName() + "'은 주문 전체에 쓰는 쿠폰입니다.");
                if (!c.fits(picked.get(i).row())) throw couponError("'" + c.couponName() + "'은 " + picked.get(i).row().productName() + "에 쓸 수 없는 쿠폰입니다.");
                a.lines()[i] = c;
                all.add(c);
            }
        }
        if (all.size() > 1) {
            for (OrderMapper.MyCoupon c : all) {
                if (!c.stackable()) throw couponError("'" + c.couponName() + "'은 다른 쿠폰과 같이 쓸 수 없습니다.");
            }
        }
        return new Applied(oc, a.lines());
    }

    private static OrderMapper.MyCoupon usable(java.util.Map<Long, OrderMapper.MyCoupon> byId, long id, java.util.Set<Long> used, long productAmount) {
        OrderMapper.MyCoupon c = byId.get(id);
        if (c == null || !c.usable()) throw couponError("쓸 수 없는 쿠폰입니다 (이미 썼거나 기간이 지났습니다).");
        if (!used.add(id)) throw couponError("같은 쿠폰을 두 번 쓸 수 없습니다.");
        if (productAmount < c.minOrderAmount()) {
            throw couponError("'" + c.couponName() + "'은 " + String.format("%,d", c.minOrderAmount()) + "원 이상 주문할 때 쓸 수 있습니다.");
        }
        return c;
    }

    private static AppException couponError(String message) {
        return new AppException(HttpStatus.CONFLICT, "ORDER_COUPON", message);
    }

    private static int indexOf(List<Picked> picked, long productId, int optionSeq) {
        for (int i = 0; i < picked.size(); i++) {
            if (picked.get(i).row().productId() == productId && picked.get(i).row().optionSeq() == optionSeq) return i;
        }
        return -1;
    }

    private static List<CouponView> couponViews(List<OrderMapper.MyCoupon> mine, List<Picked> picked, long productAmount) {
        List<CouponView> out = new ArrayList<>();
        for (OrderMapper.MyCoupon c : mine) {
            List<String> keys = new ArrayList<>();
            long est = 0;
            if (c.forOrder()) {
                est = OrderPricing.couponDiscount(productAmount, c.discountType(), c.discountValue(), c.maxDiscountAmount());
            } else {
                for (Picked p : picked) {
                    if (!c.fits(p.row())) continue;
                    keys.add(p.row().productId() + "-" + p.row().optionSeq());
                    est = Math.max(est, OrderPricing.couponDiscount(p.row().unitPrice() * p.quantity(), c.discountType(), c.discountValue(), c.maxDiscountAmount()));
                }
            }
            out.add(new CouponView(c.memberCouponId(), c.couponName(), c.forOrder(), c.stackable(), c.expiresAt(), c.discountType(),
                    c.discountValue(), c.maxDiscountAmount(), c.minOrderAmount(), productAmount >= c.minOrderAmount(), keys, est));
        }
        return out;
    }
}

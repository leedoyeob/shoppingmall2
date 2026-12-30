package com.shop.order;

import com.shop.auth.LoginMember;
import com.shop.cart.CartService;
import com.shop.common.ClientInfo;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.validation.Valid;
import jakarta.validation.constraints.*;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

import java.util.List;

/** 주문서·주문·결제·주문내역 (회원 전용, SecurityConfig: 로그인 필요) */
@RestController
@RequestMapping("/api/orders")
@RequiredArgsConstructor
public class OrderController {

    private final OrderService orders;
    private final PaymentService payments;
    private final CancelService cancels;
    private final ReturnService returns;
    private final ClaimPhotos claimPhotos;
    private final ConfirmService confirms;
    private final DepositPayService depositPay;
    private final RefundAccountService refundAccounts;

    /** receiptMethod: 택배(기본) / 방문수령 — 방문수령이면 배송비·도서산간 없음 */
    public record SheetRequest(List<Long> cartIds, List<CartService.@NotNull(message = "빈 항목이 있습니다.") @Valid AddLine> items, String zipcode, Long usePoint,
                               Long orderCouponId, List<OrderService.@NotNull(message = "빈 항목이 있습니다.") LineCoupon> lineCoupons, String receiptMethod) {
        boolean pickup() {
            return "방문수령".equals(receiptMethod);
        }
    }

    public record ReceiverBody(
            @NotBlank(message = "받는 분 이름을 입력해 주세요.") @Size(max = 50, message = "받는 분 이름이 너무 깁니다.") String name,
            @NotBlank(message = "받는 분 휴대폰 번호를 입력해 주세요.") String phone,
            @Pattern(regexp = "(\\d{5})?", message = "우편번호는 숫자 5자리입니다.") String zipcode,   // 택배면 필수 (OrderService)
            @Size(max = 200, message = "주소가 너무 깁니다.") String roadAddress,
            @Size(max = 200, message = "상세주소가 너무 깁니다.") String addressDetail,
            @Size(max = 300, message = "배송 메모는 300자까지입니다.") String message,
            @Pattern(regexp = "택배|방문수령", message = "받는 방법은 택배·방문수령 중에서 골라 주세요.") String receiptMethod) {
        boolean pickup() {
            return "방문수령".equals(receiptMethod);
        }
    }

    public record CreateBody(List<Long> cartIds, List<CartService.@NotNull(message = "빈 항목이 있습니다.") @Valid AddLine> items,
                             @NotNull @Valid ReceiverBody receiver,
                             Long orderCouponId, List<OrderService.@NotNull(message = "빈 항목이 있습니다.") LineCoupon> lineCoupons,
                             @PositiveOrZero(message = "적립금을 확인해 주세요.") long usePoint,
                             boolean agreed, long termsId,
                             @NotBlank @Size(max = 64) String requestKey,
                             long expectedFinalAmount,
                             @Size(max = 500, message = "요청 사항은 500자까지입니다.") String orderMemo) {
    }

    /** 카드면 cardCompanyCode, 간편결제면 easyPayProvider(네이버페이·카카오페이·토스페이) */
    public record PayBody(@Size(max = 10) String cardCompanyCode,
                          @Min(0) @Max(12) int installmentMonths,
                          @NotBlank @Size(max = 64) String idempotencyKey,
                          boolean simulateDecline,
                          @Size(max = 30) String easyPayProvider,
                          @Size(max = 300) String windowToken) {

        PaymentService.PayRequest toRequest() {
            return new PaymentService.PayRequest(cardCompanyCode, installmentMonths, idempotencyKey, simulateDecline, easyPayProvider, windowToken);
        }
    }

    @PostMapping("/sheet")
    public OrderService.Sheet sheet(@AuthenticationPrincipal LoginMember m, @RequestBody SheetRequest body) {
        return orders.sheet(m.memberId(), new OrderService.Pick(body.cartIds(), body.items()), body.zipcode(),
                body.usePoint() == null ? 0 : body.usePoint(), new OrderService.CouponChoice(body.orderCouponId(), body.lineCoupons()), body.pickup());
    }

    @PostMapping
    @ResponseStatus(HttpStatus.CREATED)
    public OrderService.Created create(@AuthenticationPrincipal LoginMember m, @Valid @RequestBody CreateBody b, HttpServletRequest req) {
        ReceiverBody r = b.receiver();
        return orders.create(m.memberId(), new OrderService.CreateRequest(
                        new OrderService.Pick(b.cartIds(), b.items()),
                        new OrderService.Receiver(r.name(), r.phone(), r.zipcode(), r.roadAddress(), r.addressDetail(), r.message(), r.pickup()),
                        new OrderService.CouponChoice(b.orderCouponId(), b.lineCoupons()),
                        b.usePoint(), b.agreed(), b.termsId(), b.requestKey(), b.expectedFinalAmount(), b.orderMemo()),
                ClientInfo.channel(req), ClientInfo.ip(req));
    }

    @PostMapping("/{orderNo}/pay")
    public PaymentService.PayResult pay(@AuthenticationPrincipal LoginMember m, @PathVariable String orderNo,
                                        @Valid @RequestBody PayBody b, HttpServletRequest req) {
        return payments.payByCard(Owner.member(m.memberId()), orderNo,
                b.toRequest(),
                ClientInfo.ip(req));
    }

    public record CancelBody(@NotEmpty(message = "취소할 상품을 골라 주세요.") List<@NotNull(message = "빈 항목이 있습니다.") @Valid PickBody> lines,
                             @Size(max = 1000, message = "취소 이유는 1,000자까지입니다.") String reasonDetail) {
    }

    public record PickBody(@Min(1) int orderCode, @Min(value = 1, message = "수량을 확인해 주세요.") int qty) {
    }

    static List<CancelService.Pick> picks(CancelBody b) {
        return b.lines().stream().map(p -> new CancelService.Pick(p.orderCode(), p.qty())).toList();
    }

    /** 결제 뒤 발송 전 취소: 환불 미리보기 */
    @PostMapping("/{orderNo}/cancel-request/preview")
    public CancelService.Quote cancelPreview(@AuthenticationPrincipal LoginMember m, @PathVariable String orderNo, @Valid @RequestBody CancelBody b) {
        return cancels.preview(Owner.member(m.memberId()), orderNo, picks(b));
    }

    /** 결제 뒤 발송 전 취소: 바로 완료 + 카드 승인취소 */
    @PostMapping("/{orderNo}/cancel-request")
    public CancelService.Result cancelRequest(@AuthenticationPrincipal LoginMember m, @PathVariable String orderNo,
                                              @Valid @RequestBody CancelBody b, HttpServletRequest req) {
        return cancels.cancel(Owner.member(m.memberId()), orderNo, picks(b), b.reasonDetail(), ClientInfo.ip(req));
    }

    @PostMapping("/{orderNo}/cancel")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void cancel(@AuthenticationPrincipal LoginMember m, @PathVariable String orderNo, HttpServletRequest req) {
        orders.cancelUnpaid(Owner.member(m.memberId()), orderNo, ClientInfo.ip(req));
    }

    // ── 반품·교환 (받은 뒤)

    public record ReturnPickBody(@Min(1) int orderCode, @Min(value = 1, message = "수량을 확인해 주세요.") int qty, Integer exchangeOptionSeq) {
    }

    public record ReturnBody(@NotBlank(message = "반품인지 교환인지 골라 주세요.") String type,
                             @NotBlank(message = "사유를 골라 주세요.") String reasonType,
                             @Size(max = 500, message = "자세한 사유는 500자까지 적을 수 있습니다.") String reasonDetail,
                             String feeMethod,
                             @NotEmpty(message = "상품을 골라 주세요.") List<@NotNull(message = "빈 항목이 있습니다.") @Valid ReturnPickBody> lines,
                             List<String> photos) {
        ReturnService.Request toRequest() {
            return toRequest(List.of());
        }

        /** @param checkedPhotos 이 세션이 올린 사진인지 확인한 주소 (ClaimPhotos.check) */
        ReturnService.Request toRequest(List<String> checkedPhotos) {
            return new ReturnService.Request(type, reasonType, reasonDetail, feeMethod,
                    lines.stream().map(p -> new ReturnService.Pick(p.orderCode(), p.qty(), p.exchangeOptionSeq())).toList(), checkedPhotos);
        }
    }

    /** 교환으로 받을 수 있는 옵션 (같은 상품·같은 가격·재고 있음) */
    @GetMapping("/{orderNo}/lines/{orderCode}/exchange-options")
    public List<ReturnMapper.ExchangeOption> exchangeOptions(@AuthenticationPrincipal LoginMember m, @PathVariable String orderNo,
                                                             @PathVariable int orderCode, @RequestParam(defaultValue = "1") int qty) {
        return returns.exchangeOptions(Owner.member(m.memberId()), orderNo, orderCode, qty);
    }

    /** 반품·교환 신청: 환불 예상·배송비 미리보기 */
    @PostMapping("/{orderNo}/return-request/preview")
    public ReturnService.Quote returnPreview(@AuthenticationPrincipal LoginMember m, @PathVariable String orderNo, @Valid @RequestBody ReturnBody b) {
        return returns.preview(Owner.member(m.memberId()), orderNo, b.toRequest());
    }

    /** 반품·교환 신청 (접수만, 돈·재고는 관리자 처리 때) */
    @PostMapping("/{orderNo}/return-request")
    public ReturnService.Result returnRequest(@AuthenticationPrincipal LoginMember m, @PathVariable String orderNo,
                                              @Valid @RequestBody ReturnBody b, HttpServletRequest req) {
        return returns.request(Owner.member(m.memberId()), orderNo, b.toRequest(claimPhotos.check(req.getSession(), b.photos())), ClientInfo.ip(req));
    }

    /** 반품·교환 신청 철회 (회수 기사가 가져가기 전) */
    @PostMapping("/{orderNo}/claims/{claimId}/withdraw")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void withdraw(@AuthenticationPrincipal LoginMember m, @PathVariable String orderNo, @PathVariable long claimId, HttpServletRequest req) {
        returns.withdraw(Owner.member(m.memberId()), orderNo, claimId, ClientInfo.ip(req));
    }

    // ── 구매확정

    /** 구매확정: 받은 상품을 확정하고 적립금을 받음 (그 뒤로는 반품·교환 안 됨) */
    @PostMapping("/{orderNo}/confirm")
    public ConfirmService.Result confirm(@AuthenticationPrincipal LoginMember m, @PathVariable String orderNo, HttpServletRequest req) {
        return confirms.confirm(Owner.member(m.memberId()), orderNo, ClientInfo.ip(req));
    }

    @GetMapping
    public List<OrderMapper.OrderSummary> list(@AuthenticationPrincipal LoginMember m) {
        return orders.myOrders(m.memberId());
    }

    @GetMapping("/{orderNo}")
    public OrderService.OrderView detail(@AuthenticationPrincipal LoginMember m, @PathVariable String orderNo) {
        return orders.detail(Owner.member(m.memberId()), orderNo);
    }

    // ── 가상계좌·무통장입금 (입금 대기 → 입금 확인 때 결제완료)

    /** method: 가상계좌(bankCode 필수) · 무통장입금. receiptType: 소득공제·지출증빙 (없으면 현금영수증 안 받음) */
    public record DepositBody(@NotBlank(message = "결제수단을 골라 주세요.") String method, @Size(max = 10) String bankCode,
                              @Size(max = 50) String depositorName, @Size(max = 10) String receiptType, @Size(max = 20) String receiptNo,
                              @NotBlank @Size(max = 64) String idempotencyKey) {

        DepositPayService.DepositRequest toRequest() {
            return new DepositPayService.DepositRequest(method, bankCode, depositorName, receiptType, receiptNo, idempotencyKey);
        }
    }

    @PostMapping("/{orderNo}/pay/deposit")
    public DepositPayService.Issued payDeposit(@AuthenticationPrincipal LoginMember m, @PathVariable String orderNo,
                                               @Valid @RequestBody DepositBody b, HttpServletRequest req) {
        return depositPay.issue(Owner.member(m.memberId()), orderNo, b.toRequest(), ClientInfo.ip(req));
    }

    @PostMapping("/{orderNo}/pay/change-method")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void changeMethod(@AuthenticationPrincipal LoginMember m, @PathVariable String orderNo) {
        depositPay.changeMethod(Owner.member(m.memberId()), orderNo);
    }

    /** 가짜 PG: 가상계좌에 입금한 것처럼 (시험 결제) */
    @PostMapping("/{orderNo}/pay/fake-deposit")
    public DepositPayService.Handled fakeDeposit(@AuthenticationPrincipal LoginMember m, @PathVariable String orderNo) {
        return depositPay.fakeDeposit(Owner.member(m.memberId()), orderNo);
    }

    // ── 환불 계좌 (입금으로 낸 돈을 돌려받을 계좌, 1원 인증)

    public record RefundAccountBody(@NotBlank(message = "은행을 골라 주세요.") @Size(max = 10) String bankCode,
                                    @NotBlank(message = "계좌번호를 적어 주세요.") @Size(max = 30) String accountNo,
                                    @NotBlank(message = "예금주를 적어 주세요.") @Size(max = 50) String holderName) {
    }

    public record CodeBody(@NotBlank(message = "확인 코드를 적어 주세요.") @Size(max = 10) String code) {
    }

    @PostMapping("/{orderNo}/refund-account")
    public RefundAccountService.Requested refundAccount(@AuthenticationPrincipal LoginMember m, @PathVariable String orderNo,
                                                        @Valid @RequestBody RefundAccountBody b, HttpServletRequest req) {
        return refundAccounts.request(Owner.member(m.memberId()), orderNo, b.bankCode(), b.accountNo(), b.holderName(), ClientInfo.ip(req));
    }

    @PostMapping("/{orderNo}/refund-account/verify")
    public RefundAccountService.Verified refundAccountVerify(@AuthenticationPrincipal LoginMember m, @PathVariable String orderNo,
                                                             @Valid @RequestBody CodeBody b, HttpServletRequest req) {
        return refundAccounts.verify(Owner.member(m.memberId()), orderNo, b.code(), ClientInfo.ip(req));
    }

    /** 결제창·환불 계좌의 은행 목록 */
    @GetMapping("/banks")
    public java.util.Map<String, Object> banks() {
        DepositMapper.ShopAccount a = depositPay.shopAccount();
        java.util.Map<String, Object> m = new java.util.LinkedHashMap<>();
        m.put("banks", depositPay.banks());
        m.put("shopAccount", a);
        m.put("virtualAccount", depositPay.virtualAccounts());
        m.put("tossClientKey", depositPay.windowClientKey());
        return m;
    }

    /** 결제 화면의 카드사 목록 */
    @GetMapping("/card-companies")
    public List<OrderMapper.CardCompany> cardCompanies() {
        return orders.cardCompanies();
    }
}

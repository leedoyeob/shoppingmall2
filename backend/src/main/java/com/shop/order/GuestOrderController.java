package com.shop.order;

import com.shop.auth.LoginMember;
import com.shop.auth.PhoneVerification;
import com.shop.cart.CartOwnerResolver;
import com.shop.common.AppException;
import com.shop.common.ClientInfo;
import com.shop.common.Phones;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpSession;
import jakarta.validation.Valid;
import jakarta.validation.constraints.*;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.web.bind.annotation.*;

import java.util.HashMap;
import java.util.List;
import java.util.Map;

/**
 * 비회원 주문 (로그인 없이, SecurityConfig: /api/guest/** 누구나).
 * 주문: 주문자 휴대폰 인증 → 주문서 → 주문 (비회원 1행 + 인증이력 + 주문) → 이 브라우저에 조회 권한.
 * 조회: 주문번호 + 휴대폰 인증 → 조회 권한 (GuestAccess) → 상세·결제·취소·반품·교환·구매확정 (회원과 같은 서비스, 주인만 비회원).
 */
@RestController
@RequestMapping("/api/guest")
@RequiredArgsConstructor
public class GuestOrderController {

    private final OrderService orders;
    private final PaymentService payments;
    private final CancelService cancels;
    private final ReturnService returns;
    private final ClaimPhotos claimPhotos;
    private final ConfirmService confirms;
    private final DepositPayService depositPay;
    private final RefundAccountService refundAccounts;
    private final GuestOrderService lookup;
    private final GuestAccess access;
    private final PhoneVerification phone;
    private final CartOwnerResolver carts;

    // ── 주문자 휴대폰 인증 (주문 전)

    public record PhoneBody(@NotBlank(message = "휴대폰 번호를 입력해 주세요.") String phone) {
    }

    public record PhoneCodeBody(@NotBlank(message = "휴대폰 번호를 입력해 주세요.") String phone,
                                @NotBlank(message = "인증번호를 입력해 주세요.") String code) {
    }

    @PostMapping("/phone/send")
    public Map<String, Object> sendCode(@Valid @RequestBody PhoneBody b, HttpServletRequest req) {
        notMember();
        return devCode(phone.send(req.getSession(), PhoneVerification.GUEST_ORDER, b.phone(), null));
    }

    @PostMapping("/phone/verify")
    public Map<String, Object> verifyCode(@Valid @RequestBody PhoneCodeBody b, HttpServletRequest req) {
        phone.verify(req.getSession(), PhoneVerification.GUEST_ORDER, b.phone(), null, b.code());
        return Map.of("verified", true);
    }

    // ── 주문서·주문

    @PostMapping("/orders/sheet")
    public OrderService.Sheet sheet(@RequestBody OrderController.SheetRequest body, HttpServletRequest req) {
        notMember();
        return orders.guestSheet(carts.guestKey(req), new OrderService.Pick(body.cartIds(), body.items()), body.zipcode(), body.pickup());
    }

    public record OrdererBody(@NotBlank(message = "주문하시는 분 이름을 입력해 주세요.") @Size(max = 50, message = "이름이 너무 깁니다.") String name,
                              @NotBlank(message = "주문하시는 분 휴대폰 번호를 입력해 주세요.") String phone,
                              @Size(max = 100, message = "이메일이 너무 깁니다.") String email) {
    }

    public record CreateBody(List<Long> cartIds, List<com.shop.cart.CartService.@NotNull(message = "빈 항목이 있습니다.") @Valid AddLine> items,
                             @NotNull(message = "주문하시는 분을 입력해 주세요.") @Valid OrdererBody orderer,
                             @NotNull @Valid OrderController.ReceiverBody receiver,
                             boolean agreed, long termsId,
                             @NotBlank @Size(max = 64) String requestKey,
                             long expectedFinalAmount,
                             @Size(max = 500, message = "요청 사항은 500자까지입니다.") String orderMemo) {
    }

    @PostMapping("/orders")
    @ResponseStatus(HttpStatus.CREATED)
    public OrderService.Created create(@Valid @RequestBody CreateBody b, HttpServletRequest req) {
        notMember();
        HttpSession session = req.getSession();
        String p = Phones.normalize(b.orderer().phone());
        PhoneVerification.Attempt verified = phone.requireVerified(session, PhoneVerification.GUEST_ORDER, p);
        OrderController.ReceiverBody r = b.receiver();
        OrderService.Created c = orders.createGuest(
                new OrderService.GuestOrderer(b.orderer().name(), p, b.orderer().email()), verified, carts.guestKey(req),
                new OrderService.CreateRequest(new OrderService.Pick(b.cartIds(), b.items()),
                        new OrderService.Receiver(r.name(), r.phone(), r.zipcode(), r.roadAddress(), r.addressDetail(), r.message(), r.pickup()),
                        OrderService.CouponChoice.NONE, 0, b.agreed(), b.termsId(), b.requestKey(), b.expectedFinalAmount(), b.orderMemo()),
                ClientInfo.channel(req), ClientInfo.ip(req));
        if (c.guestId() != null) access.grant(session, c.orderNo(), c.guestId());   // 방금 주문한 브라우저는 바로 볼 수 있음
        return c;
    }

    // ── 주문 조회 인증

    public record LookupBody(@NotBlank(message = "주문번호를 입력해 주세요.") String orderNo,
                             @NotBlank(message = "휴대폰 번호를 입력해 주세요.") String phone) {
    }

    public record LookupVerifyBody(@NotBlank(message = "주문번호를 입력해 주세요.") String orderNo,
                                   @NotBlank(message = "휴대폰 번호를 입력해 주세요.") String phone,
                                   @NotBlank(message = "인증번호를 입력해 주세요.") String code) {
    }

    @PostMapping("/lookup/send")
    public Map<String, Object> lookupSend(@Valid @RequestBody LookupBody b, HttpServletRequest req) {
        return devCode(lookup.sendLookupCode(req.getSession(), b.orderNo(), b.phone()));
    }

    @PostMapping("/lookup/verify")
    public Map<String, Object> lookupVerify(@Valid @RequestBody LookupVerifyBody b, HttpServletRequest req) {
        return Map.of("orderNo", lookup.verifyLookup(req.getSession(), b.orderNo(), b.phone(), b.code(), ClientInfo.ip(req)));
    }

    /** 조회 끝내기 (공용 PC에서) */
    @PostMapping("/lookup/end")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void lookupEnd(HttpServletRequest req) {
        access.end(req.getSession());
    }

    // ── 조회한 주문 (회원 화면과 같은 기능)

    @GetMapping("/orders/{orderNo}")
    public OrderService.OrderView detail(@PathVariable String orderNo, HttpServletRequest req) {
        return orders.detail(owner(req, orderNo), orderNo).masked();
    }

    @PostMapping("/orders/{orderNo}/pay")
    public PaymentService.PayResult pay(@PathVariable String orderNo, @Valid @RequestBody OrderController.PayBody b, HttpServletRequest req) {
        return payments.payByCard(owner(req, orderNo), orderNo,
                b.toRequest(),
                ClientInfo.ip(req));
    }

    @PostMapping("/orders/{orderNo}/cancel")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void cancel(@PathVariable String orderNo, HttpServletRequest req) {
        orders.cancelUnpaid(owner(req, orderNo), orderNo, ClientInfo.ip(req));
    }

    @PostMapping("/orders/{orderNo}/cancel-request/preview")
    public CancelService.Quote cancelPreview(@PathVariable String orderNo, @Valid @RequestBody OrderController.CancelBody b, HttpServletRequest req) {
        return cancels.preview(owner(req, orderNo), orderNo, OrderController.picks(b));
    }

    @PostMapping("/orders/{orderNo}/cancel-request")
    public CancelService.Result cancelRequest(@PathVariable String orderNo, @Valid @RequestBody OrderController.CancelBody b, HttpServletRequest req) {
        return cancels.cancel(owner(req, orderNo), orderNo, OrderController.picks(b), b.reasonDetail(), ClientInfo.ip(req));
    }

    @GetMapping("/orders/{orderNo}/lines/{orderCode}/exchange-options")
    public List<ReturnMapper.ExchangeOption> exchangeOptions(@PathVariable String orderNo, @PathVariable int orderCode,
                                                             @RequestParam(defaultValue = "1") int qty, HttpServletRequest req) {
        return returns.exchangeOptions(owner(req, orderNo), orderNo, orderCode, qty);
    }

    @PostMapping("/orders/{orderNo}/return-request/preview")
    public ReturnService.Quote returnPreview(@PathVariable String orderNo, @Valid @RequestBody OrderController.ReturnBody b, HttpServletRequest req) {
        return returns.preview(owner(req, orderNo), orderNo, b.toRequest()).masked();
    }

    @PostMapping("/orders/{orderNo}/return-request")
    public ReturnService.Result returnRequest(@PathVariable String orderNo, @Valid @RequestBody OrderController.ReturnBody b, HttpServletRequest req) {
        return returns.request(owner(req, orderNo), orderNo, b.toRequest(claimPhotos.check(req.getSession(), b.photos())), ClientInfo.ip(req));
    }

    @PostMapping("/orders/{orderNo}/claims/{claimId}/withdraw")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void withdraw(@PathVariable String orderNo, @PathVariable long claimId, HttpServletRequest req) {
        returns.withdraw(owner(req, orderNo), orderNo, claimId, ClientInfo.ip(req));
    }

    @PostMapping("/orders/{orderNo}/confirm")
    public ConfirmService.Result confirm(@PathVariable String orderNo, HttpServletRequest req) {
        return confirms.confirm(owner(req, orderNo), orderNo, ClientInfo.ip(req));
    }

    // ── 가상계좌·무통장입금 · 환불 계좌 (회원 화면과 같은 기능)

    @PostMapping("/orders/{orderNo}/pay/deposit")
    public DepositPayService.Issued payDeposit(@PathVariable String orderNo, @Valid @RequestBody OrderController.DepositBody b, HttpServletRequest req) {
        return depositPay.issue(owner(req, orderNo), orderNo, b.toRequest(), ClientInfo.ip(req));
    }

    @PostMapping("/orders/{orderNo}/pay/change-method")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void changeMethod(@PathVariable String orderNo, HttpServletRequest req) {
        depositPay.changeMethod(owner(req, orderNo), orderNo);
    }

    @PostMapping("/orders/{orderNo}/pay/fake-deposit")
    public DepositPayService.Handled fakeDeposit(@PathVariable String orderNo, HttpServletRequest req) {
        return depositPay.fakeDeposit(owner(req, orderNo), orderNo);
    }

    @PostMapping("/orders/{orderNo}/refund-account")
    public RefundAccountService.Requested refundAccount(@PathVariable String orderNo, @Valid @RequestBody OrderController.RefundAccountBody b,
                                                        HttpServletRequest req) {
        return refundAccounts.request(owner(req, orderNo), orderNo, b.bankCode(), b.accountNo(), b.holderName(), ClientInfo.ip(req));
    }

    @PostMapping("/orders/{orderNo}/refund-account/verify")
    public RefundAccountService.Verified refundAccountVerify(@PathVariable String orderNo, @Valid @RequestBody OrderController.CodeBody b,
                                                             HttpServletRequest req) {
        return refundAccounts.verify(owner(req, orderNo), orderNo, b.code(), ClientInfo.ip(req));
    }

    // ── 안쪽

    private Owner owner(HttpServletRequest req, String orderNo) {
        return access.require(req.getSession(), orderNo);
    }

    /** 회원으로 로그인한 채 비회원 주문을 하면 적립·쿠폰을 놓치므로 막음 */
    private static void notMember() {
        Authentication a = SecurityContextHolder.getContext().getAuthentication();
        if (a != null && a.getPrincipal() instanceof LoginMember) {
            throw new AppException(HttpStatus.CONFLICT, "GUEST_LOGGED_IN", "회원으로 로그인되어 있습니다. 회원 주문서에서 주문해 주세요.");
        }
    }

    private static Map<String, Object> devCode(String code) {
        Map<String, Object> body = new HashMap<>();
        body.put("sent", true);
        if (code != null) body.put("devCode", code);   // 개발 프로필에서만
        return body;
    }
}

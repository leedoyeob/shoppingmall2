package com.shop.admin;

import com.shop.common.ClientInfo;
import com.shop.order.DepositMapper;
import com.shop.order.DepositPayService;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.validation.Valid;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

import java.time.LocalDateTime;
import java.util.List;

/** 관리자 '결제' 메뉴: 무통장 입금 확인 · 계좌 환불 송금 · PG 알림 */
@RestController
@RequestMapping("/api/admin/payments")
@RequiredArgsConstructor
public class AdminPaymentController {

    private final AdminDepositService service;

    @GetMapping("/deposits")
    public List<DepositMapper.WaitingRow> deposits(@AuthenticationPrincipal LoginAdmin a) {
        return service.waiting(a);
    }

    public record ConfirmBody(@Min(value = 1, message = "입금 금액을 확인해 주세요.") long amount,
                              @NotBlank(message = "통장에 찍힌 입금자 이름을 적어 주세요.") @Size(max = 50) String depositorName,
                              LocalDateTime depositedAt) {
    }

    @PostMapping("/deposits/{orderNo}/confirm")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void confirm(@AuthenticationPrincipal LoginAdmin a, @PathVariable String orderNo, @Valid @RequestBody ConfirmBody b,
                        HttpServletRequest http) {
        service.confirm(a, orderNo, b.amount(), b.depositorName(), b.depositedAt(), ClientInfo.ip(http));
    }

    @GetMapping("/refund-transfers")
    public List<AdminDepositService.TransferView> transfers(@AuthenticationPrincipal LoginAdmin a, HttpServletRequest http) {
        return service.transfers(a, ClientInfo.ip(http));
    }

    public record TransferBody(@NotBlank(message = "은행 송금번호를 적어 주세요.") @Size(max = 50) String transferNo) {
    }

    @StepUp
    @PostMapping("/refund-transfers/{paymentCancelId}/done")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void transferDone(@AuthenticationPrincipal LoginAdmin a, @PathVariable long paymentCancelId, @Valid @RequestBody TransferBody b,
                             HttpServletRequest http) {
        service.transferDone(a, paymentCancelId, b.transferNo(), ClientInfo.ip(http));
    }

    @GetMapping("/recon")
    public AdminDepositService.ReconView recon(@AuthenticationPrincipal LoginAdmin a, @RequestParam(required = false) String status) {
        return service.recon(a, status);
    }

    @PostMapping("/recon/run")
    public com.shop.order.PgReconcileService.Summary runRecon(@AuthenticationPrincipal LoginAdmin a, HttpServletRequest http) {
        return service.runRecon(a, ClientInfo.ip(http));
    }

    public record ResolveBody(@NotBlank(message = "어떻게 확인·조치했는지 적어 주세요.") @Size(max = 500) String memo) {
    }

    @PostMapping("/recon/{id}/resolve")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void resolveRecon(@AuthenticationPrincipal LoginAdmin a, @PathVariable long id, @Valid @RequestBody ResolveBody b, HttpServletRequest http) {
        service.resolveRecon(a, id, b.memo(), ClientInfo.ip(http));
    }

    @GetMapping("/webhooks")
    public List<DepositMapper.WebhookRow> webhooks(@AuthenticationPrincipal LoginAdmin a, @RequestParam(required = false) String status) {
        return service.webhooks(a, status);
    }

    @PostMapping("/webhooks/{id}/retry")
    public DepositPayService.Handled retry(@AuthenticationPrincipal LoginAdmin a, @PathVariable long id, HttpServletRequest http) {
        return service.retryWebhook(a, id, ClientInfo.ip(http));
    }
}

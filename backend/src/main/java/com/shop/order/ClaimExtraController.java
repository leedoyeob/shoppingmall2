package com.shop.order;

import com.shop.admin.LoginAdmin;
import com.shop.auth.LoginMember;
import com.shop.common.ClientInfo;
import com.shop.common.ImageStore;
import com.shop.common.NotFoundException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpSession;
import jakarta.validation.Valid;
import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;
import lombok.RequiredArgsConstructor;
import org.springframework.core.io.FileSystemResource;
import org.springframework.http.CacheControl;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.multipart.MultipartFile;

import java.nio.file.Path;
import java.util.Map;

/**
 * 반품·교환 더하기 (2026-12-12): 사진 올리기, 회수지 바꾸기, 배송비 따로 결제. 회원은 /api/orders/..., 비회원은 /api/guest/orders/... (GuestAccess)
 * 사진 보기 /api/files/claims/{이름}: 올린 세션 · 그 주문의 회원 · 조회 인증한 비회원 · 관리자만
 */
@RestController
@RequiredArgsConstructor
public class ClaimExtraController {

    private final ClaimPhotos photos;
    private final ClaimExtraMapper extras;
    private final ClaimPickupService pickups;
    private final ClaimFeeService fees;
    private final GuestAccess access;

    public record PickupBody(@NotBlank(message = "이름을 입력해 주세요.") @Size(max = 50) String name,
                             @NotBlank(message = "연락처를 입력해 주세요.") String phone,
                             @NotBlank(message = "우편번호를 입력해 주세요.") String zipcode,
                             @NotBlank(message = "주소를 입력해 주세요.") @Size(max = 200) String roadAddress,
                             @Size(max = 200) String addressDetail,
                             @Size(max = 300, message = "요청사항은 300자까지입니다.") String memo) {
        ClaimPickupService.PickupInput in() {
            return new ClaimPickupService.PickupInput(name, phone, zipcode, roadAddress, addressDetail, memo);
        }
    }

    public record FeePayBody(@Size(max = 10) String cardCompanyCode, @Min(0) @Max(12) int installmentMonths,
                             @NotBlank @Size(max = 64) String idempotencyKey, boolean simulateDecline, @Size(max = 30) String easyPayProvider,
                             @Size(max = 300) String windowToken) {
        PaymentService.PayRequest req() {
            return new PaymentService.PayRequest(cardCompanyCode, installmentMonths, idempotencyKey, simulateDecline, easyPayProvider, windowToken);
        }
    }

    // ── 회원

    @PostMapping(path = "/api/orders/{orderNo}/claim-photos", consumes = MediaType.MULTIPART_FORM_DATA_VALUE)
    @ResponseStatus(HttpStatus.CREATED)
    public Map<String, String> upload(@AuthenticationPrincipal LoginMember m, @PathVariable String orderNo,
                                      @RequestParam("file") MultipartFile file, HttpServletRequest req) {
        return Map.of("url", photos.save(req.getSession(), file));
    }

    @PutMapping("/api/orders/{orderNo}/claims/{claimId}/pickup")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void pickup(@AuthenticationPrincipal LoginMember m, @PathVariable String orderNo, @PathVariable long claimId,
                       @Valid @RequestBody PickupBody b, HttpServletRequest req) {
        pickups.change(Owner.member(m.memberId()), orderNo, claimId, b.in(), ClientInfo.ip(req));
    }

    @PostMapping("/api/orders/{orderNo}/claims/{claimId}/fee-pay")
    public ClaimFeeService.FeeResult feePay(@AuthenticationPrincipal LoginMember m, @PathVariable String orderNo, @PathVariable long claimId,
                                            @Valid @RequestBody FeePayBody b, HttpServletRequest req) {
        return fees.pay(Owner.member(m.memberId()), orderNo, claimId, b.req(), ClientInfo.ip(req));
    }

    // ── 비회원 (주문 조회 인증한 세션)

    @PostMapping(path = "/api/guest/orders/{orderNo}/claim-photos", consumes = MediaType.MULTIPART_FORM_DATA_VALUE)
    @ResponseStatus(HttpStatus.CREATED)
    public Map<String, String> guestUpload(@PathVariable String orderNo, @RequestParam("file") MultipartFile file, HttpServletRequest req) {
        access.require(req.getSession(), orderNo);
        return Map.of("url", photos.save(req.getSession(), file));
    }

    @PutMapping("/api/guest/orders/{orderNo}/claims/{claimId}/pickup")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void guestPickup(@PathVariable String orderNo, @PathVariable long claimId, @Valid @RequestBody PickupBody b, HttpServletRequest req) {
        pickups.change(access.require(req.getSession(), orderNo), orderNo, claimId, b.in(), ClientInfo.ip(req));
    }

    @PostMapping("/api/guest/orders/{orderNo}/claims/{claimId}/fee-pay")
    public ClaimFeeService.FeeResult guestFeePay(@PathVariable String orderNo, @PathVariable long claimId,
                                                 @Valid @RequestBody FeePayBody b, HttpServletRequest req) {
        return fees.pay(access.require(req.getSession(), orderNo), orderNo, claimId, b.req(), ClientInfo.ip(req));
    }

    // ── 사진 보기

    @GetMapping("/api/files/claims/{name}")
    public ResponseEntity<FileSystemResource> file(@PathVariable String name, HttpServletRequest req) {
        Path p = photos.file(name);
        if (p == null || !canView(name, req.getSession(false))) throw new NotFoundException("사진이 없습니다.");
        return ResponseEntity.ok().contentType(ImageStore.mediaType(name)).cacheControl(CacheControl.noStore())
                .header("X-Content-Type-Options", "nosniff").body(new FileSystemResource(p));
    }

    private boolean canView(String name, HttpSession session) {
        if (photos.uploadedHere(session, name)) return true;
        Authentication a = SecurityContextHolder.getContext().getAuthentication();
        Object who = a == null ? null : a.getPrincipal();
        // 관리자: 반품·교환을 다루는 메뉴('주문' 또는 '배송')를 볼 수 있을 때만 (2026-12-22, 다른 메뉴만 가진 관리자는 못 봄)
        if (who instanceof LoginAdmin ad) return ad.canView("주문") || ad.canView("배송");
        ClaimExtraMapper.PhotoOwner o = extras.findPhotoOwner(ClaimPhotos.URL_PREFIX + name);
        if (o == null) return false;
        if (who instanceof LoginMember m) return o.memberId() != null && o.memberId() == m.memberId();
        if (session == null || o.guestId() == null) return false;
        try {
            return access.require(session, o.orderNo()).owns(null, o.guestId());
        } catch (RuntimeException e) {
            return false;
        }
    }
}

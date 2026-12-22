package com.shop.admin;

import com.shop.admin.delivery.DeliveryProblemMapper;
import com.shop.inquiry.InquiryMapper;
import com.shop.order.DepositMapper;
import com.shop.order.ReconMapper;
import lombok.RequiredArgsConstructor;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/**
 * 관리자 왼쪽 메뉴·탭의 "처리 대기" 숫자 (2026-12-22). 화면은 1분마다 다시 부름.
 * 숫자만 돌려줌 (개인정보 없음 → 조회 기록 안 남김). 볼 수 있는 메뉴의 숫자만 넣음.
 * 각 숫자는 그 화면 목록과 같은 조건: 주문관리 '발송대기' · '반품교환' 탭, 배송 문제 '처리 안 끝남', 문의 '대기', 결제 탭 4개.
 */
@RestController
@RequestMapping("/api/admin/badges")
@RequiredArgsConstructor
public class AdminBadgeController {

    private final AdminOrderMapper orders;
    private final DeliveryProblemMapper problems;
    private final InquiryMapper inquiries;
    private final DepositMapper deposits;
    private final ReconMapper recons;

    @GetMapping
    public Map<String, Long> badges(@AuthenticationPrincipal LoginAdmin a) {
        Map<String, Long> m = new LinkedHashMap<>();
        if (a.canView("주문")) {
            AdminOrderMapper.Counts c = orders.findCounts();
            m.put("orders", c.toShip());
            m.put("claims", c.openClaims());
        }
        if (a.canView("배송")) m.put("deliveryProblems", (long) problems.summary().open());
        List<String> types = new ArrayList<>();
        if (a.canView("주문")) types.addAll(AdminInquiryController.ORDER_TYPES);
        if (a.canView("상품")) types.add("상품문의");
        if (!types.isEmpty()) m.put("inquiries", inquiries.counts(types).waiting());
        if (a.canView("결제")) {
            DepositMapper.WorkCounts w = deposits.workCounts();
            long recon = recons.counts().unresolved();
            m.put("deposits", w.deposits());
            m.put("transfers", w.transfers());
            m.put("webhooks", w.webhooks());
            m.put("recon", recon);
            m.put("payments", w.deposits() + w.transfers() + w.webhooks() + recon);
        }
        return m;
    }
}

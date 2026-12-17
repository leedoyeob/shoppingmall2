package com.shop.order;

import com.shop.common.AppException;
import com.shop.common.NotFoundException;
import com.shop.config.ShopProperties;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.support.TransactionTemplate;

import java.time.LocalDate;
import java.time.LocalDateTime;
import java.util.List;

/**
 * 구매확정 (고객이 누르거나, 받은 날부터 반품 기간이 지나면 자동). 주문 설계 '배송완료 → 구매확정'.
 *
 * 한 트랜잭션: 결제 행 → 주문 행 잠금 (취소·반품과 같은 순서) → 배송완료·진행 중인 반품·교환 없음 확인
 *   → 남은 줄 줄구매확정일시 → 주문 구매확정 → 주문이력 → 적립금 '적립' 1행 (남은 수량 몫, 만료일 = 오늘 + shop.point.valid-days)
 * 구매확정한 뒤에는 반품·교환을 받지 않음 (ReturnService가 주문상태로 막음), 후기를 쓸 수 있음 (DB -20509).
 */
@Slf4j
@Service
@RequiredArgsConstructor
public class ConfirmService {

    private final OrderMapper orders;
    private final ConfirmMapper confirms;
    private final ShopProperties props;
    private final TransactionTemplate tx;

    /** 주문 상세 화면용. confirmable: 지금 누를 수 있는지 / why: 못 누르는 이유 / autoAt: 자동 구매확정 예정 시각 */
    public record Info(boolean confirmable, String why, long earnPoint, LocalDateTime autoAt, LocalDateTime confirmedAt, long earnedPoint) {
    }

    public record Result(String orderNo, long earnedPoint, LocalDate expireDate, String message) {
    }

    public Info info(String orderNo) {
        ConfirmMapper.State s = confirms.findState(orderNo);
        if (s == null) return new Info(false, null, 0, null, null, 0);
        String why = blocked(s);
        LocalDateTime autoAt = "배송완료".equals(s.orderStatus()) && s.lastDeliveredAt() != null && props.point().autoConfirm()
                ? s.lastDeliveredAt().plusDays(props.claim().returnDays()) : null;
        return new Info(why == null, why, s.earnPoint(), autoAt, s.confirmedAt(), s.earnedPoint());
    }

    /** 고객 구매확정 */
    public Result confirm(Owner owner, String orderNo, String ip) {
        return tx.execute(st -> {
            orders.lockPayment(orderNo);
            ConfirmMapper.State s = confirms.findState(orderNo);
            if (s == null || !owner.owns(s.memberId(), s.guestId())) throw new NotFoundException("주문을 찾을 수 없습니다.");
            String why = blocked(s);
            if (why != null) throw new AppException(HttpStatus.CONFLICT, "CONFIRM_STATE", why);
            return apply(s, "고객", owner.by(), "고객 구매확정", ip);
        });
    }

    /** 자동 구매확정 (OrderJobs). 받은 날부터 반품 기간(shop.claim.return-days)이 지난 주문 */
    public int autoConfirm() {
        return props.point().autoConfirm() ? autoConfirm(props.claim().returnDays()) : 0;
    }

    /** 받은 날부터 days일이 지난 주문을 구매확정. 주문마다 자기 트랜잭션, 하나가 실패해도 나머지는 계속 (days를 바꾸는 건 개발 시험용) */
    public int autoConfirm(int days) {
        List<String> targets = confirms.findAutoTargets(days, 200);
        int done = 0;
        for (String orderNo : targets) {
            try {
                Boolean ok = tx.execute(st -> {
                    orders.lockPayment(orderNo);
                    ConfirmMapper.State s = confirms.findState(orderNo);
                    // 잠근 뒤 다시 확인 (그사이 고객이 확정했거나 반품을 신청했으면 건너뜀)
                    if (s == null || blocked(s) != null || !due(s, days)) return false;
                    apply(s, "시스템", "SYSTEM", "받은 날부터 " + days + "일이 지나 자동 구매확정", null);
                    return true;
                });
                if (Boolean.TRUE.equals(ok)) done++;
            } catch (RuntimeException e) {
                log.error("자동 구매확정 실패 {}", orderNo, e);
            }
        }
        return done;
    }

    // ── 안쪽

    private Result apply(ConfirmMapper.State s, String actor, String by, String reason, String ip) {
        String orderNo = s.orderNo();
        confirms.confirmLines(orderNo, by);
        if (confirms.confirmOrder(orderNo, by) == 0) {
            throw new AppException(HttpStatus.CONFLICT, "CONFIRM_STATE", "그사이 주문 상태가 바뀌었습니다. 화면을 새로 고쳐 주세요.");
        }
        orders.insertOrderHistory(orderNo, "배송완료", "구매확정", actor, reason, ip);
        long earn = s.earnPoint();
        LocalDate expire = null;
        if (earn > 0 && s.memberId() != null) {
            long balance = orders.lockPointBalance(s.memberId());
            expire = LocalDate.now().plusDays(props.point().validDays());
            confirms.insertEarn(s.memberId(), orderNo, earn, balance + earn, expire, by);
        }
        String message = earn > 0 ? "구매확정했습니다. 적립금 " + String.format("%,d", earn) + "원이 들어왔어요." : "구매확정했습니다.";
        return new Result(orderNo, earn, expire, message);
    }

    /** 구매확정할 수 없는 이유 (할 수 있으면 null) */
    private static String blocked(ConfirmMapper.State s) {
        return switch (s.orderStatus()) {
            case "구매확정" -> "이미 구매확정한 주문입니다.";
            case "주문취소" -> "취소된 주문입니다.";
            case "배송완료" -> s.openClaims() > 0 ? "진행 중인 반품·교환이 있어요. 끝난 뒤에 구매확정할 수 있습니다."
                    : s.keptLines() == 0 ? "모두 반품된 주문이라 구매확정할 상품이 없습니다." : null;
            default -> "상품을 모두 받은 뒤에 구매확정할 수 있습니다.";
        };
    }

    private static boolean due(ConfirmMapper.State s, int days) {
        return s.lastDeliveredAt() != null && !s.lastDeliveredAt().plusDays(days).isAfter(LocalDateTime.now());
    }
}

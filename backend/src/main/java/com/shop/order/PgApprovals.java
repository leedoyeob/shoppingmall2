package com.shop.order;

import com.shop.common.AppException;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Component;
import org.springframework.transaction.support.TransactionTemplate;

import static com.shop.common.AppException.conflict;

/**
 * 결제사 승인 요청 한 번과 그 결과 정리 (주문 결제·반품 배송비가 같이 씀). DB 트랜잭션 밖에서 부름.
 *  - 거절·보내지도 못함 → 돈이 안 나간 것이 확실 → '실패' (다시 결제할 수 있음)
 *  - 응답이 끊김 → 돈이 나갔는지 모름 → 같은 번호로 결제사에 물어봄. 그래도 모르면 '승인요청' 그대로 둠
 *    (새 결제·주문 취소가 막힘 = 두 번 결제되지 않음). PgRecovery가 몇 분 뒤 다시 물어 정리함
 */
@Slf4j
@Component
@RequiredArgsConstructor
public class PgApprovals {

    /** 화면이 '결과 확인'으로 바꾸는 코드 */
    static final String CHECKING = "PAY_CHECKING";
    static final String CHECKING_MESSAGE = "결제 결과를 확인하고 있습니다. 두 번 결제되지 않게 잠시 새 결제를 막았습니다. 몇 분 안에 주문 상세에 결과가 나옵니다.";

    private final PgClient pg;
    private final OrderMapper orders;
    private final TransactionTemplate tx;

    /** 승인된 결과만 돌려줌. 나머지는 AppException */
    public PgClient.Approval approve(long detailId, PgClient.ApproveRequest r) {
        PgClient.Approval ok;
        try {
            ok = pg.approve(r);
        } catch (PgClient.Declined e) {
            fail(detailId, e.failType(), e.getMessage(), e.pgTid(), e.resultCode());
            throw conflict("PAY_DECLINED", e.getMessage());
        } catch (PgClient.NotSent e) {
            log.error("결제사에 연결하지 못함 order={}", r.orderNo(), e);
            fail(detailId, "PG오류", "결제대행사에 연결하지 못함", null, null);
            throw new AppException(HttpStatus.BAD_GATEWAY, "PAY_PG_ERROR", "결제대행사와 연결하지 못했습니다. 결제되지 않았으니 잠시 뒤 다시 시도해 주세요.");
        } catch (RuntimeException e) {
            log.error("결제사 승인 응답을 받지 못함 → 조회 order={} detail={}", r.orderNo(), detailId, e);
            ok = lookup(r.key());
            if (ok == null) throw conflict(CHECKING, CHECKING_MESSAGE);
        }
        if (!sameAmount(detailId, r.key(), r.amount(), ok)) {
            throw conflict("PAY_AMOUNT", "결제 금액이 주문 금액과 달라 결제를 취소했습니다. 다시 시도해 주세요.");
        }
        return ok;
    }

    /** 승인 금액이 우리 금액과 다르면 돌려주고 실패로 (화면에서 금액을 바꿔 보낸 경우 등) */
    boolean sameAmount(long detailId, String key, long amount, PgClient.Approval ok) {
        if (ok.amount() == amount) return true;
        log.error("승인 금액이 다름 detail={} 우리={} 결제사={} tid={}", detailId, amount, ok.amount(), ok.pgTid());
        fail(detailId, "금액불일치", "승인 " + ok.amount() + "원, 결제할 금액 " + amount + "원", ok.pgTid(), ok.resultCode());
        undo(key, ok, "승인 금액 불일치");
        return false;
    }

    /** 승인 뒤 우리 처리가 안 됨 → 돌려줌. 이것도 실패하면 PG 대사가 같은 번호로 다시 취소 (두 번 돌려주지 않음) */
    void undo(String key, PgClient.Approval ok, String reason) {
        try {
            pg.cancel(new PgClient.CancelRequest(undoKey(key), ok.pgTid(), ok.amount(), reason));
        } catch (RuntimeException e) {
            log.error("승인취소 실패 → PG 대사가 다시 취소 tid={} amount={}", ok.pgTid(), ok.amount(), e);
        }
    }

    static String undoKey(String key) {
        return "undo-" + key;
    }

    /** 승인된 거래가 있으면 그것. 없거나 물어볼 수 없으면 null (방금 보낸 요청이라 '없음'도 아직 믿지 않음) */
    private PgClient.Approval lookup(String key) {
        try {
            return pg.findApproval(key).orElse(null);
        } catch (RuntimeException e) {
            log.warn("결제사 조회도 실패 key={}", key, e);
            return null;
        }
    }

    void fail(long detailId, String type, String reason, String tid, String code) {
        tx.executeWithoutResult(st -> orders.failDetail(detailId, type, reason, tid, code));
    }
}

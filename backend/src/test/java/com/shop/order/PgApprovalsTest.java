package com.shop.order;

import com.shop.common.AppException;
import org.junit.jupiter.api.Test;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.support.TransactionTemplate;

import java.util.Optional;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyLong;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

/** 두 번 결제 막기: 결과를 모르는 승인을 '실패'로 적으면 손님이 다시 결제해 두 번 나감 */
class PgApprovalsTest {

    static final PgClient.ApproveRequest REQ = new PgClient.ApproveRequest("K1", "O1", 1000, "11", 0, false, null);

    PgClient pg = mock(PgClient.class);
    OrderMapper orders = mock(OrderMapper.class);
    PgApprovals approvals = new PgApprovals(pg, orders, new TransactionTemplate(mock(PlatformTransactionManager.class)));

    static PgClient.Approval approval(long amount) {
        return new PgClient.Approval("T1", "1", null, null, null, "0000", amount);
    }

    private void neverFailed() {
        verify(orders, never()).failDetail(anyLong(), any(), any(), any(), any());
    }

    private void throwsCode(String code) {
        assertThatThrownBy(() -> approvals.approve(7, REQ)).isInstanceOfSatisfying(AppException.class, e -> assertThat(e.code()).isEqualTo(code));
    }

    @Test
    void 응답이_끊겼지만_조회하니_승인됨() {
        when(pg.approve(REQ)).thenThrow(new IllegalStateException("시간 초과"));
        when(pg.findApproval("K1")).thenReturn(Optional.of(approval(1000)));
        assertThat(approvals.approve(7, REQ).pgTid()).isEqualTo("T1");
        neverFailed();
    }

    @Test
    void 응답이_끊기고_조회에_없어도_아직_실패로_적지_않음() {
        when(pg.approve(REQ)).thenThrow(new IllegalStateException("시간 초과"));
        when(pg.findApproval("K1")).thenReturn(Optional.empty());
        throwsCode("PAY_CHECKING");
        neverFailed();
    }

    @Test
    void 조회까지_안_되면_확인_중() {
        when(pg.approve(REQ)).thenThrow(new IllegalStateException("시간 초과"));
        when(pg.findApproval("K1")).thenThrow(new IllegalStateException("조회도 안 됨"));
        throwsCode("PAY_CHECKING");
        neverFailed();
    }

    @Test
    void 보내지도_못했으면_실패로_적고_다시_결제할_수_있음() {
        when(pg.approve(REQ)).thenThrow(new PgClient.NotSent("연결 안 됨", null));
        throwsCode("PAY_PG_ERROR");
        verify(orders).failDetail(eq(7L), eq("PG오류"), any(), any(), any());
    }

    @Test
    void 승인_금액이_다르면_돌려주고_실패() {
        when(pg.approve(REQ)).thenReturn(approval(100));
        throwsCode("PAY_AMOUNT");
        verify(orders).failDetail(eq(7L), eq("금액불일치"), any(), eq("T1"), any());
        verify(pg).cancel(new PgClient.CancelRequest("undo-K1", "T1", 100, "승인 금액 불일치"));
    }
}

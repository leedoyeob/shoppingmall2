package com.shop.order;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.dao.DataAccessResourceFailureException;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.support.TransactionTemplate;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyLong;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.doThrow;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.times;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

/** 환불: 돈이 돌아간 뒤 우리 기록만 실패했을 때 '실패'로 남기면 관리자가 다시 눌러 두 번 돌려주게 됨 → 절대 '실패'로 남기지 않음 */
class RefundRunnerTest {

    static final PgClient.CancelRequest REQ = new PgClient.CancelRequest("RK7", "T1", 1000, "환불");

    ClaimMapper claims = mock(ClaimMapper.class);
    PgClient pg = mock(PgClient.class);
    RefundRunner runner;

    @BeforeEach
    void setUp() {
        runner = new RefundRunner(claims, mock(DepositMapper.class), pg, new TransactionTemplate(mock(PlatformTransactionManager.class)));
        when(claims.findCancelKey(7L)).thenReturn("RK7");
        when(pg.cancel(REQ)).thenReturn("C1");
    }

    @Test
    void 결제사가_거절하면_실패로_남김() {
        when(pg.cancel(REQ)).thenThrow(new PgClient.CancelRejected("한도 초과"));
        assertThat(runner.pgCancel(7, "T1", 1000, "환불")).isEqualTo(RefundRunner.Outcome.FAILED);
        verify(claims).refundFailed(7L, "PG 승인취소 실패: 한도 초과");
        verify(claims, never()).refundDone(anyLong(), any());
    }

    @Test
    void 돈은_돌아갔는데_기록이_한번_실패하면_다시_적음() {
        doThrow(new DataAccessResourceFailureException("끊김")).doReturn(1).when(claims).refundDone(7L, "C1");
        assertThat(runner.pgCancel(7, "T1", 1000, "환불")).isEqualTo(RefundRunner.Outcome.DONE);
        verify(claims, times(2)).refundDone(7L, "C1");
        verify(claims, never()).refundFailed(anyLong(), anyString());
    }

    @Test
    void 기록이_끝내_안_돼도_실패로_남기지_않고_결제사는_한_번만_부름() {
        doThrow(new DataAccessResourceFailureException("끊김")).when(claims).refundDone(7L, "C1");
        assertThat(runner.pgCancel(7, "T1", 1000, "환불")).isEqualTo(RefundRunner.Outcome.DONE);
        verify(claims, never()).refundFailed(anyLong(), anyString());
        verify(pg, times(1)).cancel(REQ);
    }

    @Test
    void 응답이_끊겼지만_조회하니_취소됨_완료로_적음() {
        when(pg.cancel(REQ)).thenThrow(new IllegalStateException("시간 초과"));
        when(pg.findCancel("RK7", "T1")).thenReturn(java.util.Optional.of("C1"));
        assertThat(runner.pgCancel(7, "T1", 1000, "환불")).isEqualTo(RefundRunner.Outcome.DONE);
        verify(claims).refundDone(7L, "C1");
    }

    @Test
    void 응답이_끊기고_결과도_모르면_실패로_적지_않음() {
        when(pg.cancel(REQ)).thenThrow(new IllegalStateException("시간 초과"));
        when(pg.findCancel("RK7", "T1")).thenThrow(new IllegalStateException("조회도 안 됨"));
        assertThat(runner.pgCancel(7, "T1", 1000, "환불")).isEqualTo(RefundRunner.Outcome.CHECKING);
        verify(claims, never()).refundFailed(anyLong(), anyString());
        verify(claims, never()).refundDone(anyLong(), any());
    }
}

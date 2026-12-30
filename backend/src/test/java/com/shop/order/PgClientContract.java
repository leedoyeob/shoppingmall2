package com.shop.order;

import org.junit.jupiter.api.Test;

import java.time.LocalDateTime;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

/**
 * 결제사 구현이 꼭 지켜야 할 약속. 진짜 결제사를 붙이면 이 클래스를 상속해 그 회사의 시험(샌드박스) 키로 돌림.
 * 여기를 통과하지 못하면 두 번 결제·두 번 환불될 수 있으므로 붙이지 않음
 */
abstract class PgClientContract {

    /** 시험할 구현 */
    abstract PgClient client();

    /** 승인될 요청 (결제창 값이 필요한 회사는 여기서 채움) */
    PgClient.ApproveRequest request(String key, long amount) {
        return new PgClient.ApproveRequest(key, "T" + key.substring(0, 12), amount, "11", 0, false, null);
    }

    static String newKey() {
        return UUID.randomUUID().toString();
    }

    @Test
    void 같은_번호로_두_번_승인해도_한_번만_결제됨() {
        PgClient pg = client();
        String key = newKey();
        LocalDateTime from = LocalDateTime.now().minusMinutes(1);
        PgClient.Approval a = pg.approve(request(key, 1000)), b = pg.approve(request(key, 1000));
        assertThat(b.pgTid()).isEqualTo(a.pgTid());
        assertThat(a.amount()).isEqualTo(1000);
        assertThat(pg.transactions(from, LocalDateTime.now().plusMinutes(1)).stream().filter(t -> a.pgTid().equals(t.tid()))).hasSize(1);
    }

    @Test
    void 승인한_것은_번호로_찾아지고_없는_번호는_빈_값() {
        PgClient pg = client();
        String key = newKey();
        PgClient.Approval a = pg.approve(request(key, 1000));
        assertThat(pg.findApproval(key)).get().extracting(PgClient.Approval::pgTid, PgClient.Approval::amount).containsExactly(a.pgTid(), 1000L);
        assertThat(pg.findApproval(newKey())).isEmpty();
    }

    @Test
    void 같은_번호로_두_번_취소해도_한_번만_돌려줌() {
        PgClient pg = client();
        PgClient.Approval a = pg.approve(request(newKey(), 1000));
        PgClient.CancelRequest c = new PgClient.CancelRequest(newKey(), a.pgTid(), 1000, "시험");
        LocalDateTime from = LocalDateTime.now().minusMinutes(1);
        String t1 = pg.cancel(c), t2 = pg.cancel(c);
        assertThat(t2).isEqualTo(t1);
        assertThat(pg.findCancel(c.key(), a.pgTid())).contains(t1);
        assertThat(pg.findCancel(newKey(), a.pgTid())).isEmpty();
        assertThat(pg.transactions(from, LocalDateTime.now().plusMinutes(1)).stream().filter(t -> a.pgTid().equals(t.originalTid()))).hasSize(1);
    }

    @Test
    void 전부_취소한_승인은_승인으로_찾아지지_않음() {
        PgClient pg = client();
        String key = newKey();
        PgClient.Approval a = pg.approve(request(key, 1000));
        pg.cancel(new PgClient.CancelRequest(newKey(), a.pgTid(), 1000, "시험"));
        assertThat(pg.findApproval(key)).isEmpty();
    }

    @Test
    void 승인한_금액보다_많이_돌려주지_않음() {
        PgClient pg = client();
        PgClient.Approval a = pg.approve(request(newKey(), 1000));
        pg.cancel(new PgClient.CancelRequest(newKey(), a.pgTid(), 700, "일부"));
        assertThatThrownBy(() -> pg.cancel(new PgClient.CancelRequest(newKey(), a.pgTid(), 700, "넘침"))).isInstanceOf(PgClient.CancelRejected.class);
    }
}

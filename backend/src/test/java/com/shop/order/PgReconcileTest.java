package com.shop.order;

import org.junit.jupiter.api.Test;

import java.time.LocalDateTime;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.concurrent.ConcurrentHashMap;

import static org.assertj.core.api.Assertions.assertThat;

/**
 * PG 대사 판단 (DB 없이): 결제 회사 거래 목록 ↔ 우리 기록 → 어떤 대조 줄을 남기고 무엇을 자동 취소하나.
 * DB가 다시 막는 규칙(일치는 같은 금액만 등)은 recon_smoke·DB 사례가 봄
 */
class PgReconcileTest {

    static final LocalDateTime NOW = LocalDateTime.now();

    /** 결제 회사 쪽: 거래 목록 + 취소 요청 기록 */
    static class Pg implements PgClient {
        final List<PgTx> txs = new ArrayList<>();
        final List<String> canceled = new ArrayList<>();
        boolean failCancel;

        public String provider() {
            return "FAKEPG";
        }

        public Approval approve(ApproveRequest r) {
            throw new UnsupportedOperationException();
        }

        public String cancel(CancelRequest r) {
            if (failCancel) throw new IllegalStateException("결제사 응답 없음");
            canceled.add(r.pgTid() + ":" + r.amount());
            return "C-" + r.pgTid();
        }

        public Optional<Approval> findApproval(String key) {
            return Optional.empty();
        }

        public Optional<String> findCancel(String key, String pgTid) {
            return Optional.empty();
        }

        public VirtualAccount issueVirtualAccount(String k, String o, long a, String b) {
            throw new UnsupportedOperationException();
        }

        public List<PgTx> transactions(LocalDateTime from, LocalDateTime to) {
            return txs;
        }
    }

    /** 우리 쪽: 결제상세·결제취소 몇 개 + 남긴 대조 줄 */
    static class Db implements ReconMapper {
        final Map<String, DetailRef> details = new ConcurrentHashMap<>();
        final Map<String, CancelRef> cancels = new ConcurrentHashMap<>();
        final List<OurApproval> ours = new ArrayList<>();
        final List<NewRecon> rows = new ArrayList<>();

        public DetailRef findDetailByTid(String tid) {
            return tid == null ? null : details.get(tid);
        }

        public CancelRef findCancelByTid(String tid) {
            return cancels.get(tid);
        }

        public int countRecon(String p, String type, String tid) {
            return (int) rows.stream().filter(r -> r.txType().equals(type) && r.pgTid().equals(tid)).count();
        }

        public List<OurApproval> ourApprovals(String p, LocalDateTime f, LocalDateTime t) {
            return ours.stream().filter(a -> countRecon(p, "승인", a.pgTid()) == 0).toList();
        }

        public List<OurCancel> ourCancels(String p, LocalDateTime f, LocalDateTime t) {
            return List.of();
        }

        public int insert(NewRecon r) {
            rows.add(r);
            return 1;
        }

        public List<ReconRow> list(String s) {
            return List.of();
        }

        public Counts counts() {
            return new Counts(0, 0);
        }

        public int resolve(long id, String memo, String by) {
            return 0;
        }

        NewRecon row(String tid) {
            return rows.stream().filter(r -> r.pgTid().equals(tid)).findFirst().orElseThrow();
        }
    }

    final Pg pg = new Pg();
    final Db db = new Db();
    final PgRecoveryMapper pending = org.mockito.Mockito.mock(PgRecoveryMapper.class);
    final PgReconcileService service = new PgReconcileService(pg, db, pending, 10);

    static PgClient.PgTx approval(String tid, long amount, int minutesAgo) {
        return new PgClient.PgTx("승인", tid, null, "12345678", "ORD-" + tid, amount, NOW.minusMinutes(minutesAgo), "K-" + tid);
    }

    @Test
    void sameAmountMatches_differentAmountNeedsCheck() {
        pg.txs.add(approval("T1", 10000, 30));
        pg.txs.add(approval("T2", 10000, 30));
        db.details.put("T1", new ReconMapper.DetailRef(1, "승인", 10000, "O1"));
        db.details.put("T2", new ReconMapper.DetailRef(2, "승인", 9000, "O2"));

        var s = service.run("SYSTEM");

        assertThat(s.matched()).isEqualTo(1);
        assertThat(s.mismatched()).isEqualTo(1);
        assertThat(db.row("T1").result()).isEqualTo("일치");
        assertThat(db.row("T1").status()).isEqualTo("처리완료");
        assertThat(db.row("T2").result()).isEqualTo("금액불일치");
        assertThat(db.row("T2").status()).isEqualTo("미처리");
        assertThat(pg.canceled).isEmpty();
    }

    @Test
    void 결과를_확인하는_중인_결제는_대사가_취소하지_않음() {
        pg.txs.add(approval("P1", 45000, 15));
        org.mockito.Mockito.when(pending.countPending("K-P1")).thenReturn(1);

        var s = service.run("SYSTEM");

        assertThat(s.waiting()).isEqualTo(1);
        assertThat(pg.canceled).isEmpty();
        assertThat(db.rows).isEmpty();
    }

    @Test
    void approvalOnlyAtPg_isCanceledAfterGrace_notBefore() {
        pg.txs.add(approval("OLD", 45000, 15));   // 승인 뒤 15분: 우리 서버가 기록 못 한 것
        pg.txs.add(approval("NEW", 12000, 1));    // 방금: 아직 기록 중일 수 있음

        var s = service.run("SYSTEM");

        assertThat(s.autoCanceled()).isEqualTo(1);
        assertThat(s.waiting()).isEqualTo(1);
        assertThat(pg.canceled).containsExactly("OLD:45000");
        assertThat(db.row("OLD").result()).isEqualTo("우리에없음");
        assertThat(db.row("OLD").status()).isEqualTo("처리완료");
        assertThat(db.rows).noneMatch(r -> r.pgTid().equals("NEW"));
    }

    @Test
    void failedAfterApprovalAndAlreadyCanceled_isNormal_noDoubleCancel() {
        pg.txs.add(approval("LOSER", 20000, 30));
        pg.txs.add(new PgClient.PgTx("취소", "C-LOSER", "LOSER", null, null, 20000, NOW.minusMinutes(30), null));
        db.details.put("LOSER", new ReconMapper.DetailRef(3, "실패", 20000, "O3"));   // 품절로 진 결제

        var s = service.run("SYSTEM");

        assertThat(s.normal()).isEqualTo(2);   // 승인 줄 + 그 취소 줄
        assertThat(s.needCheck()).isZero();
        assertThat(pg.canceled).isEmpty();
    }

    @Test
    void cancelFails_leavesItForAdmin() {
        pg.failCancel = true;
        pg.txs.add(approval("STUCK", 30000, 20));

        var s = service.run("SYSTEM");

        assertThat(s.autoCanceled()).isZero();
        assertThat(s.needCheck()).isEqualTo(1);
        assertThat(db.row("STUCK").status()).isEqualTo("미처리");
        assertThat(db.row("STUCK").memo()).contains("자동 취소 실패");
    }

    @Test
    void ourApprovalMissingAtPg_needsCheck() {
        db.ours.add(new ReconMapper.OurApproval(9, "GHOST", 50000, NOW.minusMinutes(40)));

        var s = service.run("SYSTEM");

        assertThat(s.needCheck()).isEqualTo(1);
        assertThat(db.row("GHOST").result()).isEqualTo("PG에없음");
        assertThat(db.row("GHOST").paymentDetailId()).isEqualTo(9L);
    }

    @Test
    void secondRunAddsNothing() {
        pg.txs.add(approval("T1", 10000, 30));
        db.details.put("T1", new ReconMapper.DetailRef(1, "승인", 10000, "O1"));
        service.run("SYSTEM");
        int before = db.rows.size();

        var s = service.run("SYSTEM");

        assertThat(db.rows).hasSize(before);
        assertThat(s.matched()).isZero();
    }
}

package com.shop.order;

import com.shop.common.DbRuleError;
import lombok.extern.slf4j.Slf4j;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.stereotype.Service;

import java.time.LocalDateTime;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;

/**
 * PG 대사 (2026-12-21): 결제 회사 쪽 거래 목록과 우리 결제·취소 기록을 한 줄씩 맞춰 PG대조(PG_RECONCILIATION)에 남김.
 *
 *   결제 회사 승인 ↔ 우리 결제상세(승인, 같은 거래번호)
 *     같은 금액이면 일치 / 다르면 금액불일치(관리자 확인)
 *     우리 승인이 없음 (서버가 승인 받고 기록 전에 죽음 · 승인 뒤 처리 실패했는데 승인취소도 실패):
 *        같은 거래가 이미 전액 취소됐으면 정상 (승인 뒤 처리 실패 → 승인취소, PaymentService ④)
 *        아니면 승인 뒤 grace분이 지나도 그대로일 때 → 남은 금액 승인 자동 취소 + 우리에없음(처리완료). 취소도 실패하면 미처리
 *   결제 회사 취소 ↔ 우리 결제취소(완료, 같은 취소번호)
 *     우리 기록이 없으면: 승인 뒤 처리 실패의 승인취소·대사가 한 자동 취소는 정상, 그 밖은 우리에없음(관리자 확인: 결제 회사 화면에서 직접 취소했는지)
 *   우리 승인·취소인데 결제 회사에 없음 → PG에없음 (돈을 받은 줄 알았는데 결제 회사엔 없음, 관리자 확인)
 *
 * 같은 거래는 한 번만 (UQ_RECON_TX, 들어간 것은 건너뜀). 처리완료된 줄은 DB가 못 고치게 막음 (-20031).
 * 판단 규칙(일치는 승인된 같은 번호·같은 금액만 등)은 DB 트리거가 다시 봄 (TRG_RECON_GUARD_I -20036).
 */
@Slf4j
@Service
public class PgReconcileService {

    private final PgClient pg;
    private final ReconMapper recon;
    private final PgRecoveryMapper pending;
    private final int graceMinutes;
    private volatile Summary last;

    public PgReconcileService(PgClient pg, ReconMapper recon, PgRecoveryMapper pending, @Value("${shop.pg.reconcile-grace-minutes:10}") int graceMinutes) {
        this.pg = pg;
        this.recon = recon;
        this.pending = pending;
        this.graceMinutes = Math.max(0, graceMinutes);
    }

    /**
     * matched 일치 · mismatched 금액불일치 · autoCanceled 우리에없음→자동 취소 · needCheck 관리자 확인 줄 · normal 승인 뒤 바로 취소(정상, 처리완료로 남김) ·
     * waiting 아직 처리 중일 수 있어 다음 차례로 미룸
     */
    public record Summary(LocalDateTime ranAt, String by, LocalDateTime from, int pgTx, int matched, int mismatched, int autoCanceled,
                          int needCheck, int normal, int waiting) {
    }

    public Summary last() {
        return last;
    }

    public synchronized Summary run(String by) {
        LocalDateTime now = LocalDateTime.now();
        // 결제 회사 목록은 이틀 치, 우리 쪽은 결제 회사가 기억하는 범위만 (그 앞을 '결제 회사에 없음'으로 잘못 잡지 않게)
        LocalDateTime pgFrom = now.minusDays(2);
        LocalDateTime from = pg.ledgerSince() != null && pg.ledgerSince().isAfter(pgFrom) ? pg.ledgerSince() : pgFrom;
        LocalDateTime settled = now.minusMinutes(graceMinutes);
        String prov = pg.provider();
        List<PgClient.PgTx> txs = pg.transactions(pgFrom, now);

        Set<String> pgApprovals = new HashSet<>(), pgCancels = new HashSet<>();
        Map<String, Long> canceledOf = new HashMap<>();
        for (var t : txs) {
            if ("승인".equals(t.type())) pgApprovals.add(t.tid());
            else {
                pgCancels.add(t.tid());
                canceledOf.merge(t.originalTid(), t.amount(), Long::sum);
            }
        }
        int[] c = new int[6];   // matched, mismatched, autoCanceled, needCheck, normal, waiting
        for (var t : txs) {
            if (recon.countRecon(prov, t.type(), t.tid()) > 0) continue;
            if ("승인".equals(t.type())) approval(t, prov, by, settled, canceledOf, c);
            else cancel(t, prov, by, settled, c);
        }
        // 우리 쪽에만 있는 것
        for (var a : recon.ourApprovals(prov, from, now)) {
            if (pgApprovals.contains(a.pgTid())) continue;
            if (save(new ReconMapper.NewRecon(a.paymentDetailId(), null, prov, a.approvedAt(), "승인", a.pgTid(), null, null,
                    "PG에없음", "미처리", "우리는 승인 " + a.payAmount() + "원으로 아는데 결제 회사 거래 목록에 없음 — 결제 회사에 확인", by))) c[3]++;
        }
        for (var x : recon.ourCancels(prov, from, now)) {
            if (pgCancels.contains(x.pgCancelTid())) continue;
            if (save(new ReconMapper.NewRecon(null, x.paymentCancelId(), prov, x.canceledAt(), "취소", x.pgCancelTid(), null, null,
                    "PG에없음", "미처리", "우리는 환불 " + x.cancelAmount() + "원 완료로 아는데 결제 회사 거래 목록에 없음 — 고객에게 돈이 안 갔을 수 있음", by))) c[3]++;
        }
        Summary s = new Summary(now, by, from, txs.size(), c[0], c[1], c[2], c[3], c[4], c[5]);
        last = s;
        if (c[1] + c[2] + c[3] > 0) log.warn("PG 대사: {}", s);
        else log.info("PG 대사: {}", s);
        return s;
    }

    private void approval(PgClient.PgTx t, String prov, String by, LocalDateTime settled, Map<String, Long> canceledOf, int[] c) {
        ReconMapper.DetailRef d = recon.findDetailByTid(t.tid());
        if (d != null && "승인".equals(d.approvalStatus())) {
            boolean same = d.payAmount() == t.amount();
            if (save(new ReconMapper.NewRecon(d.paymentDetailId(), null, prov, t.at(), "승인", t.tid(), t.approvalNo(), t.amount(),
                    same ? "일치" : "금액불일치", same ? "처리완료" : "미처리",
                    same ? null : "결제 회사 승인 " + t.amount() + "원, 우리 결제 " + d.payAmount() + "원", by))) c[same ? 0 : 1]++;
            return;
        }
        long left = t.amount() - canceledOf.getOrDefault(t.tid(), 0L);
        if (left <= 0) {   // 승인 뒤 처리 실패 → 승인취소까지 끝남 (정상, 기록만)
            String why = d == null ? "우리 결제 기록 없음" : "결제상세 " + d.paymentDetailId() + " " + d.approvalStatus();
            if (save(new ReconMapper.NewRecon(null, null, prov, t.at(), "승인", t.tid(), t.approvalNo(), t.amount(), "우리에없음", "처리완료",
                    "정상: 승인 뒤 우리 처리 실패(" + why + "), 같은 금액 승인취소 확인", by))) c[4]++;
            return;
        }
        if (t.at().isAfter(settled)) {   // 방금 승인: 우리 서버가 아직 기록 중일 수 있음
            c[5]++;
            return;
        }
        if (t.key() != null && pending.countPending(t.key()) > 0) {   // 결과 확인 중인 결제: PgRecovery가 결제완료로 마저 처리함 (여기서 취소하면 안 됨)
            c[5]++;
            return;
        }
        String what = d == null ? "우리 결제 기록 없음" : "우리 결제상세 " + d.paymentDetailId() + "은 " + d.approvalStatus() + "인데 승인이 살아 있음";
        String order = t.orderNo() == null ? "" : "주문 " + t.orderNo() + " ";
        try {
            String cancelTid = pg.cancel(new PgClient.CancelRequest(PgApprovals.undoKey(t.key() != null ? t.key() : t.tid()), t.tid(), left, "대사: 우리 기록 없는 승인 자동 취소"));
            if (save(new ReconMapper.NewRecon(null, null, prov, t.at(), "승인", t.tid(), t.approvalNo(), t.amount(), "우리에없음", "처리완료",
                    order + "결제 회사 승인 " + t.amount() + "원 — " + what + ", " + left + "원 승인 자동 취소 (취소번호 " + cancelTid + ")", by))) c[2]++;
        } catch (RuntimeException e) {
            log.error("대사 자동 취소 실패 tid={}", t.tid(), e);
            if (save(new ReconMapper.NewRecon(null, null, prov, t.at(), "승인", t.tid(), t.approvalNo(), t.amount(), "우리에없음", "미처리",
                    order + "결제 회사 승인 " + t.amount() + "원 — " + what + ", 자동 취소 실패 (" + DbRuleError.reason(e) + "), 결제 회사에서 직접 취소", by))) c[3]++;
        }
    }

    private void cancel(PgClient.PgTx t, String prov, String by, LocalDateTime settled, int[] c) {
        ReconMapper.CancelRef x = recon.findCancelByTid(t.tid());
        if (x != null) {
            boolean same = "완료".equals(x.cancelStatus()) && x.cancelAmount() == t.amount();
            if (save(new ReconMapper.NewRecon(null, x.paymentCancelId(), prov, t.at(), "취소", t.tid(), null, t.amount(),
                    same ? "일치" : "금액불일치", same ? "처리완료" : "미처리",
                    same ? null : "결제 회사 취소 " + t.amount() + "원, 우리 환불 " + x.cancelAmount() + "원 (" + x.cancelStatus() + ")", by))) c[same ? 0 : 1]++;
            return;
        }
        ReconMapper.DetailRef d = recon.findDetailByTid(t.originalTid());
        boolean ours = d != null && !"승인".equals(d.approvalStatus());   // 승인 뒤 처리 실패 → 승인취소 (PaymentService ④)
        if (ours || recon.countRecon(prov, "승인", t.originalTid()) > 0 && d == null) {   // 대사가 한 자동 취소 (정상, 기록만)
            if (save(new ReconMapper.NewRecon(null, null, prov, t.at(), "취소", t.tid(), null, t.amount(), "우리에없음", "처리완료",
                    "정상: " + (ours ? "승인 뒤 우리 처리 실패의 승인취소" : "대사가 한 자동 취소") + " (원 거래 " + t.originalTid() + ")", by))) c[4]++;
            return;
        }
        if (t.at().isAfter(settled) || t.key() != null && pending.countPending(t.key()) > 0) {   // 환불 처리 중 (결제 회사 취소 → 우리 기록 사이)
            c[5]++;
            return;
        }
        if (save(new ReconMapper.NewRecon(null, null, prov, t.at(), "취소", t.tid(), null, t.amount(), "우리에없음", "미처리",
                "결제 회사 취소 " + t.amount() + "원 (원 거래 " + t.originalTid() + ") — 우리 환불 기록 없음. 결제 회사 화면에서 직접 취소했는지 확인", by))) c[3]++;
    }

    private boolean save(ReconMapper.NewRecon r) {
        try {
            return recon.insert(r) == 1;
        } catch (DuplicateKeyException dup) {
            return false;   // 다른 차례가 먼저 넣음
        }
    }
}

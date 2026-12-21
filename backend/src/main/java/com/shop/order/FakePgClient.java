package com.shop.order;

import lombok.extern.slf4j.Slf4j;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;

import java.time.LocalDateTime;
import java.util.List;
import java.util.UUID;
import java.util.concurrent.CopyOnWriteArrayList;
import java.util.concurrent.ThreadLocalRandom;

/**
 * 포트폴리오용 가짜 PG. 실제 돈이 오가지 않음. 카드 번호를 받지 않고, 승인번호·거래번호만 만들어 돌려줌.
 * simulateDecline = true면 "한도초과"로 거절 (결제 실패 흐름을 시험하려고).
 * shop.pg.fake-approve-millis: 승인 응답까지 걸리는 시간 (실제 PG는 1~2초). 기본 0. 데모는 실제처럼 늦춤 →
 *   마지막 재고를 두 사람이 동시에 결제하면 둘 다 승인을 받고, 늦은 쪽은 재고 잠금에서 막혀 승인취소·품절취소 (PaymentService ④)
 */
@Slf4j
@Component
public class FakePgClient implements PgClient {

    /** 가짜 PG가 기억하는 거래 (대사용). 메모리라 서버를 다시 켜면 비고, ledgerSince도 그때로 */
    private final List<PgTx> ledger = new CopyOnWriteArrayList<>();
    private final LocalDateTime startedAt = LocalDateTime.now();

    private final java.util.concurrent.atomic.AtomicLong approveMillis = new java.util.concurrent.atomic.AtomicLong();

    public FakePgClient(@Value("${shop.pg.fake-approve-millis:0}") long approveMillis) {
        this.approveMillis.set(Math.max(0, approveMillis));
    }

    /** 시험용: 승인 응답 시간 바꾸기 (DevPgController, local에서만) */
    public void setApproveMillis(long millis) {
        approveMillis.set(Math.max(0, Math.min(millis, 10_000)));
    }

    /** 시험용: 남은 실패 횟수 (DevPgController, local에서만) */
    private final java.util.concurrent.atomic.AtomicInteger failCancels = new java.util.concurrent.atomic.AtomicInteger();

    public void failNextCancels(int count) {
        failCancels.set(Math.max(0, count));
    }

    @Override
    public String provider() {
        return "테스트PG";
    }

    @Override
    public Approval approve(String orderNo, long amount, String cardCompanyCode, int installmentMonths, boolean simulateDecline) {
        String tid = "FAKE-" + UUID.randomUUID().toString().replace("-", "").substring(0, 20);
        long wait = approveMillis.get();
        if (wait > 0) {
            try {
                Thread.sleep(wait);   // 실제 PG 응답 시간 흉내 (DB 트랜잭션 밖: PaymentService ②)
            } catch (InterruptedException e) {
                Thread.currentThread().interrupt();
            }
        }
        if (simulateDecline) {
            log.info("가짜 PG 거절 order={} amount={}", orderNo, amount);
            if (cardCompanyCode == null) throw new Declined("한도초과", "간편결제 한도를 넘어 승인되지 않았습니다. (테스트 거절)", "LIMIT_EXCEEDED", tid);
            throw new Declined("한도초과", "카드 한도를 초과했습니다. (테스트 거절)", "LIMIT_EXCEEDED", tid);
        }
        String approvalNo = String.format("%08d", ThreadLocalRandom.current().nextInt(100_000_000));
        log.info("가짜 PG 승인 order={} amount={} tid={}", orderNo, amount, tid);
        ledger.add(new PgTx("승인", tid, null, approvalNo, orderNo, amount, LocalDateTime.now()));
        if (cardCompanyCode == null) return new Approval(tid, approvalNo, null, null, null, "0000");   // 간편결제: 카드 정보 없음
        String masked = "9410" + "********" + String.format("%04d", ThreadLocalRandom.current().nextInt(10_000));
        return new Approval(tid, approvalNo, masked, "신용", null, "0000");
    }

    @Override
    public VirtualAccount issueVirtualAccount(String orderNo, long amount, String bankCode) {
        String tid = "FAKEV-" + UUID.randomUUID().toString().replace("-", "").substring(0, 20);
        String no = "79" + String.format("%012d", ThreadLocalRandom.current().nextLong(1_000_000_000_000L));
        log.info("가짜 PG 가상계좌 발급 order={} amount={} bank={} no={}", orderNo, amount, bankCode, no);
        return new VirtualAccount(tid, no);
    }

    @Override
    public String cancel(String pgTid, long amount, String reason) {
        if (failCancels.getAndUpdate(n -> Math.max(0, n - 1)) > 0) {
            log.info("가짜 PG 승인취소 실패(시험) tid={} amount={}", pgTid, amount);
            throw new IllegalStateException("결제사 응답 없음 (테스트 실패)");
        }
        String cancelTid = "FAKEC-" + UUID.randomUUID().toString().replace("-", "").substring(0, 20);
        log.info("가짜 PG 승인취소 tid={} amount={} reason={} cancelTid={}", pgTid, amount, reason, cancelTid);
        ledger.add(new PgTx("취소", cancelTid, pgTid, null, null, amount, LocalDateTime.now()));
        return cancelTid;
    }

    @Override
    public List<PgTx> transactions(LocalDateTime from, LocalDateTime to) {
        return ledger.stream().filter(t -> !t.at().isBefore(from) && t.at().isBefore(to)).toList();
    }

    @Override
    public LocalDateTime ledgerSince() {
        return startedAt;
    }

    // ── 시험용 (DevPgController, local에서만): 대사가 잡아야 할 사고를 만들어 냄

    /** 승인은 됐는데 우리 서버가 기록하기 전에 죽은 것처럼: PG 쪽에만 승인을 남김 (minutesAgo 전 시각으로) */
    public String orphanApproval(String orderNo, long amount, int minutesAgo) {
        String tid = "FAKE-" + UUID.randomUUID().toString().replace("-", "").substring(0, 20);
        LocalDateTime at = LocalDateTime.now().minusMinutes(Math.max(0, minutesAgo));
        ledger.add(new PgTx("승인", tid, null, String.format("%08d", ThreadLocalRandom.current().nextInt(100_000_000)), orderNo, amount, at));
        log.info("가짜 PG: 우리 기록 없는 승인 만듦 (시험) order={} amount={} tid={}", orderNo, amount, tid);
        return tid;
    }

    /** 우리는 승인으로 아는데 PG에는 없는 것처럼: PG 쪽 기록에서 그 거래를 지움 */
    public boolean forget(String tid) {
        return ledger.removeIf(t -> t.tid().equals(tid));
    }
}

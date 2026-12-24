package com.shop.admin.audit;

import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;
import org.springframework.transaction.support.TransactionTemplate;

import java.time.LocalDateTime;
import java.util.ArrayList;
import java.util.List;

/**
 * 관리자기록 봉인 작업 (2026-12-24, 보안 기준서 9.1). 기록 수정·삭제는 DB 트리거가 막지만 DB 관리자(root)는 트리거를 끌 수 있음
 * → 막을 수 없는 사람이 고쳐도 반드시 드러나게.
 *  - 5초마다: 새 기록을 앞 봉인에 이어 봉인 (앱이 남긴 것·DB 트리거가 남긴 것 모두). 마지막 봉인은 DB 밖 파일에도 적음
 *  - 시작 30초 뒤·매일 새벽 4시 20분·관리자가 누를 때: 처음부터 끝까지 다시 계산해 확인. 어긋나면 대시보드 '운영 확인' 경보
 *  - DB의 끝이 파일에 적어 둔 것과 다르면 더 잇지 않음 (이어 버리면 잘린 흔적이 덮임)
 * 못 하는 것: 봉인되기 전 5초 안에 고친 것, 없던 기록을 새로 끼워 넣은 것, 앱 서버까지 뚫려 봉인 키가 샌 경우.
 */
@Slf4j
@Component
@RequiredArgsConstructor
public class AuditSealer {

    private static final int BATCH = 500;

    private final AuditMapper mapper;
    private final AuditChain chain;
    private final AuditAnchor anchor;
    private final TransactionTemplate tx;

    /** ok = 어긋난 곳도 밀린 것도 없음 */
    public record Report(LocalDateTime checkedAt, boolean ok, long sealed, long late, long problemCount, List<AuditChain.Problem> problems) {
    }

    private volatile Report last;

    public Report last() {
        return last;
    }

    @Scheduled(fixedDelayString = "${shop.audit.seal-ms:5000}", initialDelay = 5000)
    public void tick() {
        try {
            sealNew();
        } catch (DuplicateKeyException e) {
            log.debug("다른 서버가 먼저 봉인함");
        }
    }

    /** 봉인한 수. 끝이 잘려 있으면 아무것도 안 함(0) */
    public synchronized int sealNew() {
        int total = 0;
        while (true) {
            Integer n = tx.execute(st -> sealBatch());
            if (n == null || n == 0) return total;
            total += n;
        }
    }

    private int sealBatch() {
        AuditAnchor.Point end = mapper.lockLast();
        AuditAnchor.Point outside = anchor.read();
        if (outside != null && !AuditChain.anchorHolds(outside, mapper.sealAt(outside.sealNo()))) {
            if (last == null || last.ok()) {
                log.error("관리자기록 봉인이 DB 밖에 적어 둔 것({}번)과 다름: 기록이 잘렸거나 옛 백업으로 되돌아감 → docs/사고_대응.md", outside.sealNo());
                verify();
            }
            return 0;
        }
        List<AuditMapper.LogRow> rows = mapper.unsealed(BATCH);
        long no = end == null ? 0 : end.sealNo();
        String prev = end == null ? AuditChain.FIRST : end.seal();
        List<AuditMapper.NewSeal> seals = new ArrayList<>(rows.size());
        for (AuditMapper.LogRow r : rows) {
            String seal = chain.seal(++no, prev, r);
            seals.add(new AuditMapper.NewSeal(no, Long.parseLong(r.adminLogId()), prev, seal));
            prev = seal;
        }
        if (!seals.isEmpty()) mapper.insertSeals(seals);
        // 앞 차례에 커밋된 끝을 적음 (지금 넣은 것은 아직 커밋 전이라, 되돌려지면 파일만 앞서가 거짓 경보가 남)
        if (end != null && (outside == null || outside.sealNo() < end.sealNo())) anchor.write(end);
        return seals.size();
    }

    @Scheduled(initialDelay = 30_000)
    public void afterStart() {
        verify();
    }

    @Scheduled(cron = "${shop.audit.verify-cron:0 20 4 * * *}", zone = "Asia/Seoul")
    public void nightly() {
        verify();
    }

    /** 처음부터 끝까지 다시 계산 */
    public Report verify() {
        AuditAnchor.Point outside = anchor.read();   // 먼저 읽음: 확인하는 동안 이어진 봉인 때문에 어긋나 보이지 않게
        AuditChain.Walker w = chain.new Walker();
        long after = 0;
        while (true) {
            List<AuditMapper.SealRow> page = mapper.page(after, BATCH);
            if (page.isEmpty()) break;
            page.forEach(w::next);
            after = page.getLast().sealNo();
        }
        if (outside != null && !AuditChain.anchorHolds(outside, mapper.sealAt(outside.sealNo()))) w.add(new AuditChain.Problem("끝잘림", outside.sealNo(), null));
        long late = mapper.lateUnsealed();
        Report r = new Report(LocalDateTime.now(), w.problemCount() == 0 && late == 0, w.count(), late, w.problemCount(), w.problems());
        if (!r.ok()) log.error("관리자기록 확인: 어긋남 {}곳 · 봉인 밀림 {}건 {}", r.problemCount(), late, r.problems());
        last = r;
        return r;
    }
}

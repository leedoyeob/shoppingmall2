package com.shop.admin.audit;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

import java.util.ArrayList;
import java.util.List;

import static org.junit.jupiter.api.Assertions.*;

/** 관리자기록 봉인: 고치기·지우기·끼우기·순서 바꾸기·끝 자르기가 각각 드러나는지 */
class AuditChainTest {

    private final AuditChain chain = new AuditChain("bG9jYWwtZGV2LWF1ZGl0LWtleS1ub3QtZm9yLXByb2Q=");
    private final List<AuditMapper.SealRow> rows = new ArrayList<>();

    static AuditMapper.LogRow log(long id, String key, String reason) {
        return new AuditMapper.LogRow("" + id, "admin02", "수정", "결제", null, "결제취소", key, null, null, null, reason, "10.0.0.2",
                "2026-12-24 10:00:00", "admin02", "2026-12-24 10:00:00");
    }

    @BeforeEach
    void five() {
        String prev = AuditChain.FIRST;
        for (int i = 1; i <= 5; i++) {
            AuditMapper.LogRow l = log(100 + i, "K" + i, null);
            String seal = chain.seal(i, prev, l);
            rows.add(new AuditMapper.SealRow(i, 100 + i, prev, seal, l));
            prev = seal;
        }
    }

    private List<String> kinds() {
        AuditChain.Walker w = chain.new Walker();
        rows.forEach(w::next);
        return w.problems().stream().map(p -> p.kind() + p.sealNo()).toList();
    }

    @Test
    void untouched() {
        assertEquals(List.of(), kinds());
    }

    @Test
    void editedLog() {
        AuditMapper.SealRow r = rows.get(2);
        rows.set(2, new AuditMapper.SealRow(3, 103, r.prevSeal(), r.seal(), log(103, "K9", null)));
        assertEquals(List.of("기록바뀜3"), kinds());
    }

    @Test
    void deletedLog() {
        AuditMapper.SealRow r = rows.get(2);
        rows.set(2, new AuditMapper.SealRow(3, 103, r.prevSeal(), r.seal(), null));
        assertEquals(List.of("기록지워짐3"), kinds());
    }

    @Test
    void deletedLogAndSeal() {
        rows.remove(2);
        assertEquals(List.of("봉인지워짐3"), kinds());
    }

    @Test
    void renumberedToHideDeletion() {   // 지운 뒤 번호까지 당겨도 봉인값에 번호가 들어 있어 어긋남
        rows.remove(2);
        for (int i = 2; i < rows.size(); i++) {
            AuditMapper.SealRow r = rows.get(i);
            rows.set(i, new AuditMapper.SealRow(i + 1, r.adminLogId(), r.prevSeal(), r.seal(), r.log()));
        }
        assertTrue(kinds().contains("이어짐끊김3"), kinds().toString());
    }

    @Test
    void otherKeyCannotForge() {
        AuditChain attacker = new AuditChain("AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=");
        AuditMapper.LogRow l = log(105, "K9", null);
        rows.set(4, new AuditMapper.SealRow(5, 105, rows.get(3).seal(), attacker.seal(5, rows.get(3).seal(), l), l));
        assertEquals(List.of("기록바뀜5"), kinds());
    }

    @Test
    void cutTailOnlyShowsAgainstAnchor() {
        AuditAnchor.Point outside = new AuditAnchor.Point(5, rows.get(4).seal());
        rows.remove(4);
        assertEquals(List.of(), kinds(), "체인만으로는 끝이 잘린 것을 모름");
        assertFalse(AuditChain.anchorHolds(outside, null));
        assertTrue(AuditChain.anchorHolds(outside, outside.seal()));
    }

    @Test
    void columnBoundariesAndNullsDiffer() {
        assertNotEquals(chain.seal(1, AuditChain.FIRST, log(1, "ab", "c")), chain.seal(1, AuditChain.FIRST, log(1, "a", "bc")));
        assertNotEquals(chain.seal(1, AuditChain.FIRST, log(1, "a", null)), chain.seal(1, AuditChain.FIRST, log(1, "a", "")));
    }
}

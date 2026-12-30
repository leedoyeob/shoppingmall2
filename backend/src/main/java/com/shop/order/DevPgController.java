package com.shop.order;

import lombok.RequiredArgsConstructor;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.context.annotation.Profile;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.*;

/** 개발(local)에서만: 가짜 PG의 다음 승인취소 N건을 실패시킴 (환불 지연·다시 하기 흐름 시험용) · 승인 응답 시간 바꾸기 (동시 결제 시험용) */
@RestController
@Profile("local")
@ConditionalOnProperty(name = "shop.pg.provider", havingValue = "fake", matchIfMissing = true)
@RequestMapping("/api/dev/fake-pg")
@RequiredArgsConstructor
public class DevPgController {

    private final FakePgClient pg;
    private final PgRecovery recovery;

    /** 다음 응답 N건을 잃어버림: 결제사는 처리했는데 우리는 결과를 모르는 상황 (두 번 결제·환불 시험용) */
    @PostMapping("/lose-response")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void loseResponse(@RequestParam(defaultValue = "0") int approve, @RequestParam(defaultValue = "0") int cancel,
                             @RequestParam(defaultValue = "0") int lookup) {
        pg.loseResponses(approve, cancel, lookup);
    }

    /** 결과를 모르는 결제·환불 정리를 지금 바로 (평소에는 1분마다) */
    @PostMapping("/recover")
    public PgRecovery.Run recover() {
        return recovery.runOnce(0);
    }

    @PostMapping("/fail-next-cancel")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void failNextCancel(@RequestParam(defaultValue = "1") int count) {
        pg.failNextCancels(count);
    }

    public record Orphan(String tid) {
    }

    /** 대사 시험: PG에만 있는 승인 (우리 서버가 기록 전에 죽은 것처럼) */
    @PostMapping("/orphan-approval")
    public Orphan orphanApproval(@RequestParam String orderNo, @RequestParam long amount, @RequestParam(defaultValue = "15") int minutesAgo) {
        return new Orphan(pg.orphanApproval(orderNo, amount, minutesAgo));
    }

    /** 대사 시험: PG 기록에서 거래를 지움 (우리만 승인으로 아는 것처럼) */
    @PostMapping("/forget")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void forget(@RequestParam String tid) {
        pg.forget(tid);
    }

    /** 승인 응답까지 걸리는 시간 (0 = 바로). 마지막 재고 동시 결제 시험(race_smoke)·화면 녹화용 */
    @PostMapping("/approve-delay")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void approveDelay(@RequestParam(defaultValue = "0") long millis) {
        pg.setApproveMillis(millis);
    }

    /** 결제사 쪽에서 이 주문의 승인 건수·취소 건수 (두 번 결제·환불됐는지 확인용) */
    @GetMapping("/count")
    public java.util.Map<String, Long> count(@RequestParam String orderNo) {
        return pg.count(orderNo);
    }
}

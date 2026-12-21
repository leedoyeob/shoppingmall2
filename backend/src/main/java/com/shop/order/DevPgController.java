package com.shop.order;

import lombok.RequiredArgsConstructor;
import org.springframework.context.annotation.Profile;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.*;

/** 개발(local)에서만: 가짜 PG의 다음 승인취소 N건을 실패시킴 (환불 지연·다시 하기 흐름 시험용) · 승인 응답 시간 바꾸기 (동시 결제 시험용) */
@RestController
@Profile("local")
@RequestMapping("/api/dev/fake-pg")
@RequiredArgsConstructor
public class DevPgController {

    private final FakePgClient pg;

    @PostMapping("/fail-next-cancel")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void failNextCancel(@RequestParam(defaultValue = "1") int count) {
        pg.failNextCancels(count);
    }

    /** 승인 응답까지 걸리는 시간 (0 = 바로). 마지막 재고 동시 결제 시험(race_smoke)·화면 녹화용 */
    @PostMapping("/approve-delay")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void approveDelay(@RequestParam(defaultValue = "0") long millis) {
        pg.setApproveMillis(millis);
    }
}

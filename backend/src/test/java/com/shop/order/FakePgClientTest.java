package com.shop.order;

import org.junit.jupiter.api.Test;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

/** 가짜 결제사도 진짜와 같은 약속을 지킴 + 응답을 잃어버리는 시험 기능 */
class FakePgClientTest extends PgClientContract {

    private final FakePgClient fake = new FakePgClient(0);

    @Override
    PgClient client() {
        return fake;
    }

    @Test
    void 응답을_잃어버려도_결제사는_승인한_상태() {
        String key = newKey();
        fake.loseResponses(1, 0, 0);
        assertThatThrownBy(() -> fake.approve(request(key, 1000)))
                .isNotInstanceOf(PgClient.Declined.class).isNotInstanceOf(PgClient.NotSent.class);
        assertThat(fake.findApproval(key)).isPresent();
    }
}

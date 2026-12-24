package com.shop;

import org.junit.jupiter.api.Test;
import org.springframework.boot.test.context.SpringBootTest;

@SpringBootTest(properties = {"shop.crypto.key=dGVzdC1vbmx5LWtleS10ZXN0LW9ubHkta2V5LTMyYiE=", "shop.audit.key=dGVzdC1vbmx5LWtleS10ZXN0LW9ubHkta2V5LTMyYiE="})   // 시험 전용 키
class BackendApplicationTests {

	@Test
	void contextLoads() {
	}

}

package com.shop.common;

import org.junit.jupiter.api.Test;

import java.nio.charset.Charset;
import java.nio.charset.StandardCharsets;

import static org.junit.jupiter.api.Assertions.*;

/** 깨진 글자 검사: '�', UTF-8이 아닌 바이트(EUC-KR로 보낸 한글), JSON의 \ufffd */
class BrokenTextFilterTest {

    @Test
    void okText() {
        assertFalse(BrokenTextFilter.broken("{\"name\":\"홍길동\",\"memo\":\"문 앞 😀\"}".getBytes(StandardCharsets.UTF_8)));
        assertFalse(BrokenTextFilter.broken("홍길동"));
        assertFalse(BrokenTextFilter.broken((String) null));
    }

    @Test
    void brokenText() {
        assertTrue(BrokenTextFilter.broken("홍�동"));
        assertTrue(BrokenTextFilter.broken("{\"name\":\"홍�동\"}".getBytes(StandardCharsets.UTF_8)));
        assertTrue(BrokenTextFilter.broken("{\"name\":\"홍\\uFFFD동\"}".getBytes(StandardCharsets.UTF_8)));
        assertTrue(BrokenTextFilter.broken("{\"name\":\"홍길동\"}".getBytes(Charset.forName("MS949"))));
    }
}

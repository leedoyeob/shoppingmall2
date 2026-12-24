package com.shop.common;

import static org.junit.jupiter.api.Assertions.*;

import java.sql.SQLException;

import org.junit.jupiter.api.Test;
import org.springframework.dao.DataAccessException;
import org.springframework.jdbc.UncategorizedSQLException;
import org.springframework.mock.web.MockHttpServletRequest;

/** 고객에게 나가는 말에 내부 정보(규칙 번호·제약 이름·정확한 재고)가 없는지 */
class CustomerFacingTest {

    private final GlobalExceptionHandler handler = new GlobalExceptionHandler();   // expose-rule 꺼짐 = 운영

    private ApiError at(String uri, DataAccessException e) {
        return handler.db(e, new MockHttpServletRequest("POST", uri)).getBody();
    }

    private static DataAccessException db(String state, int code, String msg) {
        return new UncategorizedSQLException("t", "sql", new SQLException(msg, state, code));
    }

    private static final DataAccessException TRIGGER = db("45000", 1644, "-20303 TRG_MEMBER_STATUS 휴면은 정상 회원만");

    @Test
    void customerGetsPlainSentence() {
        ApiError e = at("/api/orders", TRIGGER);
        assertEquals("NOT_ALLOWED", e.code());
        assertNull(e.rule());
        assertFalse(e.message().contains("휴면") || e.message().contains("TRG_"));
        ApiError c = at("/api/cart/items", db("HY000", 3819, "Check constraint 'CK_CART_QTY' is violated."));
        assertEquals("NOT_ALLOWED", c.code());
        assertNull(c.rule());
    }

    @Test
    void knownDuplicatesStayHelpful() {
        ApiError e = at("/api/members", db("23000", 1062, "Duplicate entry 'a' for key 'MEMBER.UQ_MEMBER_LOGIN'"));
        assertEquals("LOGIN_ID_TAKEN", e.code());
        assertEquals("이미 사용 중인 아이디입니다.", e.message());
    }

    @Test
    void adminStillSeesTheRule() {
        ApiError e = at("/api/admin/members/1/status", TRIGGER);
        assertEquals("-20303", e.code());
        assertEquals("휴면은 정상 회원만", e.message());
    }

    @Test
    void exactStockOnlyWhenLow() {
        assertEquals(10, StockNotice.left(10));
        assertNull(StockNotice.left(11));
        assertEquals("재고가 3개 남았습니다.", StockNotice.shortMessage(3));
        assertFalse(StockNotice.shortMessage(57).contains("57"));
    }
}

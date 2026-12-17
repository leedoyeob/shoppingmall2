package com.shop.common;

import org.junit.jupiter.api.Test;

import java.sql.SQLException;

import static org.junit.jupiter.api.Assertions.*;

/** DB가 실제로 내는 오류 문장(MySQL 8.4)을 규칙 번호·이름으로 나누는지 */
class DbRuleErrorTest {

    @Test
    void trigger() {
        var r = DbRuleError.from(new SQLException("-20423 TRG_IMAGE_COLOR 사진 색상(블렉)이 이 상품 옵션에 없음", "45000", 1644));
        assertEquals("-20423", r.code());
        assertEquals("TRG_IMAGE_COLOR", r.rule());
        assertEquals("사진 색상(블렉)이 이 상품 옵션에 없음", r.detail());
    }

    @Test
    void checkUniqueFk() {
        assertEquals("CK_ORDERS_DUE", DbRuleError.from(new SQLException("Check constraint 'CK_ORDERS_DUE' is violated.", "HY000", 3819)).code());
        assertEquals("UQ_ORDERS_REQUEST_KEY", DbRuleError.from(new SQLException("Duplicate entry 'k1' for key 'ORDERS.UQ_ORDERS_REQUEST_KEY'", "23000", 1062)).code());
        assertEquals("FK_PAYMENT_ORDER", DbRuleError.from(new SQLException(
                "Cannot add or update a child row: a foreign key constraint fails (`shop`.`PAYMENT`, CONSTRAINT `FK_PAYMENT_ORDER` FOREIGN KEY ...)", "23000", 1452)).code());
    }

    @Test
    void wrappedAndUnknown() {
        assertEquals("-20042", DbRuleError.from(new RuntimeException(new SQLException("-20042 상태를 건너뛸 수 없음", "45000", 1644))).code());
        assertNull(DbRuleError.from(new SQLException("Communications link failure", "08S01", 0)));
        assertNull(DbRuleError.from(new IllegalStateException("x")));
    }
}

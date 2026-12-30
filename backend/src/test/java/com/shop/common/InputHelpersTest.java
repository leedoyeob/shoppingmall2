package com.shop.common;

import org.junit.jupiter.api.Test;

import java.sql.SQLException;

import static org.assertj.core.api.Assertions.assertThat;

/** 이상한 입력에도 500이 나지 않게 하는 도우미 */
class InputHelpersTest {

    @Test
    void 아주_큰_쪽_번호도_시작_위치가_음수가_되지_않음() {
        for (int page : new int[]{Integer.MIN_VALUE, -1, 0, 1, 2, Integer.MAX_VALUE}) {
            assertThat(Paging.offset(page, 1000)).isNotNegative();
            assertThat(Paging.fromZero(page) * 1000).isNotNegative();
        }
        assertThat(Paging.offset(1, 20)).isZero();
        assertThat(Paging.offset(3, 20)).isEqualTo(40);
        assertThat(Paging.fromZero(3)).isEqualTo(3);
    }

    @Test
    void 고를_값이_비어도_오류가_아니라_아님() {
        assertThat(Texts.oneOf(null, "Y", "N")).isFalse();
        assertThat(Texts.oneOf("Y", "Y", "N")).isTrue();
        assertThat(Texts.oneOf("y", "Y", "N")).isFalse();
    }

    @Test
    void 빈칸만_있으면_null() {
        assertThat(Texts.trimToNull("  ")).isNull();
        assertThat(Texts.trimToNull(null)).isNull();
        assertThat(Texts.trimToNull(" 가 ")).isEqualTo("가");
    }

    @Test
    void 칸에_안_맞는_값만_골라냄() {
        assertThat(DbRuleError.isBadValue(new RuntimeException(new SQLException("날짜", "22001", 1292)))).isTrue();
        assertThat(DbRuleError.isBadValue(new RuntimeException(new SQLException("날짜", "HY000", 1525)))).isTrue();
        assertThat(DbRuleError.isBadValue(new RuntimeException(new SQLException("중복", "23000", 1062)))).isFalse();
    }
}

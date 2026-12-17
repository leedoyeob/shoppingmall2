package com.shop.common;

import java.sql.SQLException;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * DB가 막은 오류를 읽어 규칙 번호·이름·문장으로 나눔.
 * 규칙은 DB(트리거·CHECK·UNIQUE·FK)에 있고 앱은 다시 만들지 않음 → 오류만 사용자 말로 바꿔 보여 줌.
 *
 *   트리거:  SQLSTATE 45000, "-20423 TRG_IMAGE_COLOR 사진 색상(블렉)이 이 상품 옵션에 없음"
 *   CHECK:   3819 "Check constraint 'CK_ORDERS_DUE' is violated."
 *   UNIQUE:  1062 "Duplicate entry 'x' for key 'ORDERS.UQ_ORDERS_REQUEST_KEY'"
 *   FK:      1451(지울 수 없음) / 1452(없는 대상) "... CONSTRAINT `FK_PAYMENT_ORDER` ..."
 */
public record DbRuleError(String code, String rule, String detail) {

    private static final Pattern RULE = Pattern.compile("^(-20\\d{3})\\s+(?:([A-Z][A-Z0-9_]+)\\s+)?(.*)$", Pattern.DOTALL);
    private static final Pattern CHECK = Pattern.compile("constraint '([^']+)'");
    private static final Pattern UNIQUE = Pattern.compile("for key '(?:[^.']+\\.)?([^']+)'");
    private static final Pattern FK = Pattern.compile("CONSTRAINT `([^`]+)`");

    /** DB 규칙 오류면 나눈 결과, 아니면 null */
    public static DbRuleError from(Throwable t) {
        SQLException e = findSql(t);
        if (e == null) return null;
        String msg = e.getMessage() == null ? "" : e.getMessage();
        if ("45000".equals(e.getSQLState())) {
            Matcher m = RULE.matcher(msg);
            if (m.matches()) return new DbRuleError(m.group(1), m.group(2), m.group(3));
            return new DbRuleError("DB_RULE", null, msg);
        }
        return switch (e.getErrorCode()) {
            case 3819 -> named("CHECK", CHECK, msg);
            case 1062 -> named("DUPLICATE", UNIQUE, msg);
            case 1451 -> named("IN_USE", FK, msg);
            case 1452 -> named("NOT_FOUND_REF", FK, msg);
            case 1048, 1364 -> new DbRuleError("REQUIRED", null, msg);
            case 1406 -> new DbRuleError("TOO_LONG", null, msg);
            default -> null;
        };
    }

    private static DbRuleError named(String kind, Pattern p, String msg) {
        Matcher m = p.matcher(msg);
        String name = m.find() ? m.group(1) : null;
        // PRIMARY는 같은 번호가 이미 있음 (보통 앱 버그거나 두 번 누름)
        return new DbRuleError(name != null ? name : kind, kind, msg);
    }

    private static SQLException findSql(Throwable t) {
        for (Throwable c = t; c != null; c = c.getCause()) {
            if (c instanceof SQLException s) return s;
        }
        return null;
    }
}

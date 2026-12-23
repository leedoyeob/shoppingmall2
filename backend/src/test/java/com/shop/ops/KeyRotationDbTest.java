package com.shop.ops;

import com.shop.common.FieldCrypto;
import org.junit.jupiter.api.*;
import org.junit.jupiter.api.condition.EnabledIfEnvironmentVariable;

import java.io.ByteArrayOutputStream;
import java.io.PrintStream;
import java.nio.charset.StandardCharsets;
import java.sql.*;
import java.util.*;

import static com.shop.ops.KeyRotationTest.K1;
import static com.shop.ops.KeyRotationTest.K2;
import static org.junit.jupiter.api.Assertions.*;

/**
 * 키 교체를 진짜 스키마(트리거 포함)에서. 쓰고 버리는 DB가 있어야 함 → bash tests/mysql/key_rotation.sh
 * 순서대로: 멈춰야 하는 경우(아무것도 안 바뀜) → 성공 → 두 번 하면 멈춤
 */
@EnabledIfEnvironmentVariable(named = "KEYROT_DB_URL", matches = ".*/shoprot(\\?.*)?")
@TestMethodOrder(MethodOrderer.MethodName.class)
class KeyRotationDbTest {

    static final FieldCrypto OLD = new FieldCrypto(K1), NEW = new FieldCrypto(K2);
    static final String DATA = """
            SELECT 'V', ACCOUNT_VERIFY_ID, ACCOUNT_NO_ENC, ACCOUNT_HASH, BANK_CODE, UPDATED_AT FROM ACCOUNT_VERIFICATION
            UNION ALL SELECT 'M', MEMBER_ACCOUNT_ID, ACCOUNT_NO_ENC, ACCOUNT_HASH, BANK_CODE, UPDATED_AT FROM MEMBER_BANK_ACCOUNT
            UNION ALL SELECT 'R', REFUND_ACCOUNT_ID, ACCOUNT_NO_ENC, ACCOUNT_HASH, BANK_CODE, UPDATED_AT FROM REFUND_ACCOUNT
            UNION ALL SELECT 'P', ORDER_NO, ORDERER_PHONE_ENC, ORDERER_PHONE_HASH, NULL, UPDATED_AT FROM ORDERS
            UNION ALL SELECT 'E', ORDER_NO, ORDERER_EMAIL_ENC, ORDERER_EMAIL_HASH, NULL, UPDATED_AT FROM ORDERS
            UNION ALL SELECT 'O', ADMIN_ID, OTP_SECRET_ENC, NULL, NULL, UPDATED_AT FROM ADMIN ORDER BY 1, 2""";

    static Map<String, String> env;
    static int unreadable;
    final ByteArrayOutputStream out = new ByteArrayOutputStream();

    static Connection open() throws SQLException {
        return DriverManager.getConnection(env.get("DB_URL"), env.get("DB_USER"), env.get("DB_PASSWORD"));
    }

    static void sql(Connection c, String s, Object... p) throws SQLException {
        try (PreparedStatement q = c.prepareStatement(s)) {
            for (int i = 0; i < p.length; i++) q.setObject(i + 1, p[i]);
            q.execute();
        }
    }

    static List<List<String>> rows(String s) throws SQLException {
        List<List<String>> l = new ArrayList<>();
        try (Connection c = open(); Statement q = c.createStatement(); ResultSet r = q.executeQuery(s)) {
            while (r.next()) {
                List<String> row = new ArrayList<>();
                for (int i = 1; i <= r.getMetaData().getColumnCount(); i++) row.add(r.getString(i));
                l.add(row);
            }
        }
        return l;
    }

    int run(String... args) {
        int rc = KeyRotation.main(args, env, new PrintStream(out, true, StandardCharsets.UTF_8));
        System.out.println(out.toString(StandardCharsets.UTF_8));
        return rc;
    }

    /** 샘플의 가짜 암호문 일부를 진짜(옛 키)로. 주문은 절반만 → 못 푸는 값이 섞인 데모 DB와 같은 모양 */
    @BeforeAll
    static void seed() throws SQLException {
        env = Map.of("DB_URL", System.getenv("KEYROT_DB_URL"), "DB_USER", "root", "DB_PASSWORD", System.getenv("KEYROT_DB_PASSWORD"),
                "SHOP_CRYPTO_KEY", K1, "SHOP_CRYPTO_KEY_NEW", K2);
        List<List<String>> accounts = rows("SELECT ACCOUNT_VERIFY_ID, BANK_CODE FROM ACCOUNT_VERIFICATION");
        List<List<String>> orders = rows("SELECT ORDER_NO FROM ORDERS ORDER BY ORDER_NO");
        assertTrue(accounts.size() > 1 && orders.size() > 3, "샘플이 비어 있음");
        try (Connection c = open()) {
            sql(c, "SET @key_rotation = 1, @load_mode = 0, @delivery_load = 0");
            for (List<String> a : accounts) {
                String no = "110-000-" + a.get(0), hash = OLD.accountHash(a.get(1), no);
                sql(c, "UPDATE ACCOUNT_VERIFICATION SET ACCOUNT_NO_ENC = ?, ACCOUNT_HASH = ? WHERE ACCOUNT_VERIFY_ID = ?", OLD.encrypt(no), hash, a.get(0));
                for (String t : List.of("MEMBER_BANK_ACCOUNT", "REFUND_ACCOUNT")) {
                    sql(c, "UPDATE " + t + " SET ACCOUNT_NO_ENC = ?, ACCOUNT_HASH = ? WHERE ACCOUNT_VERIFY_ID = ? AND ACCOUNT_NO_ENC <> '(파기)'",
                            OLD.encrypt(no), hash, a.get(0));
                }
            }
            for (int i = 0; i < orders.size(); i += 2) {
                String phone = "010-1000-" + (1000 + i), mail = "User" + i + "@Example.com";
                sql(c, "UPDATE ORDERS SET ORDERER_PHONE_ENC = ?, ORDERER_PHONE_HASH = ?, ORDERER_EMAIL_ENC = ?, ORDERER_EMAIL_HASH = ? WHERE ORDER_NO = ?",
                        OLD.encrypt(phone), OLD.phoneHash(phone), OLD.encrypt(mail), OLD.emailHash(mail), orders.get(i).get(0));
            }
            sql(c, "UPDATE ADMIN SET OTP_SECRET_ENC = ? WHERE ADMIN_ID = 'admin02'", OLD.encrypt("JBSWY3DPEHPK3PXP"));
        }
        for (List<String> r : rows(DATA)) if (r.get(2) != null && !r.get(2).equals("(파기)") && OLD.decrypt(r.get(2)) == null) unreadable++;
        assertTrue(unreadable > 0, "못 푸는 샘플이 있어야 시험이 됨");
    }

    void stopsWithoutChange(String why, String... args) throws SQLException {
        List<List<String>> before = rows(DATA);
        assertEquals(KeyRotation.FAILED, run(args));
        assertTrue(out.toString(StandardCharsets.UTF_8).contains(why), why);
        assertEquals(before, rows(DATA), "실패했으면 한 줄도 안 바뀌어야 함");
    }

    @Test
    void a1_checkOnOldKey() {
        assertEquals(KeyRotation.OK, run("check-key"));
    }

    @Test
    void a2_unreadableNotAllowed() throws SQLException {
        stopsWithoutChange("못 푸는 값이 " + unreadable + "개", "rotate-key", "" + (unreadable - 1));
    }

    @Test
    void a3_appStillConnected() throws SQLException {
        try (Connection app = open()) {
            assertTrue(app.isValid(1));
            stopsWithoutChange("다른 연결이", "rotate-key", "" + unreadable);
        }
    }

    @Test
    void a4_unknownEncryptedColumn() throws SQLException {
        try (Connection c = open()) {
            sql(c, "ALTER TABLE CART ADD COLUMN MEMO_ENC VARCHAR(100) NULL");
        }
        try {
            stopsWithoutChange("목록이 DB와 다름", "rotate-key", "" + unreadable);
        } finally {
            try (Connection c = open()) {
                sql(c, "ALTER TABLE CART DROP COLUMN MEMO_ENC");
            }
        }
    }

    @Test
    void a5_wrongHashRollsBackEverything() throws SQLException {   // 계좌들을 다 바꾼 뒤 주문에서 걸림 → 계좌도 되돌아가야 함
        String no = rows("SELECT MIN(ORDER_NO) FROM ORDERS").getFirst().getFirst();
        String hash = rows("SELECT ORDERER_PHONE_HASH FROM ORDERS WHERE ORDER_NO = '" + no + "'").getFirst().getFirst();
        String fix = "UPDATE ORDERS SET ORDERER_PHONE_HASH = ?, UPDATED_AT = UPDATED_AT WHERE ORDER_NO = ?";
        try (Connection c = open()) {
            sql(c, fix, "0".repeat(64), no);
        }
        stopsWithoutChange("검색값이 지금 키로 계산한 값과 다름", "rotate-key", "" + unreadable);
        try (Connection c = open()) {
            sql(c, fix, hash, no);
        }
    }

    @Test
    void b1_rotates() throws SQLException {
        List<List<String>> before = rows(DATA);
        assertEquals(KeyRotation.OK, run("rotate-key", "" + unreadable));
        List<List<String>> after = rows(DATA);
        assertEquals(before.size(), after.size());
        Set<String> kinds = new TreeSet<>();
        for (int i = 0; i < before.size(); i++) {
            List<String> b = before.get(i), a = after.get(i);
            String plain = b.get(2) == null ? null : OLD.decrypt(b.get(2));
            if (plain == null) {
                assertEquals(b, a);
                continue;
            }
            kinds.add(b.get(0));
            assertEquals(plain, NEW.decrypt(a.get(2)));
            assertNull(OLD.decrypt(a.get(2)));
            assertEquals(switch (b.get(0)) {
                case "P" -> NEW.phoneHash(plain);
                case "E" -> NEW.emailHash(plain);
                case "O" -> null;
                default -> NEW.accountHash(b.get(4), plain);
            }, a.get(3));
            assertEquals(b.get(5), a.get(5), "고친일시는 그대로");
        }
        assertTrue(kinds.containsAll(Set.of("V", "M", "R", "P", "E", "O")), "바뀐 종류 " + kinds);
        String s = out.toString(StandardCharsets.UTF_8);
        assertFalse(s.contains(K1) || s.contains(K2) || s.contains("010-1000"), "키·개인정보가 화면에 나오면 안 됨");
    }

    @Test
    void b2_secondRunStops() throws SQLException {
        assertEquals(KeyRotation.ON_NEW_KEY, run("check-key"));
        stopsWithoutChange("이미 새 키로 된 값", "rotate-key", "" + unreadable);
    }
}

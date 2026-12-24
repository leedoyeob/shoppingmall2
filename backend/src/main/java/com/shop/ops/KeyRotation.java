package com.shop.ops;

import com.shop.common.CipherBinding;
import com.shop.common.FieldCrypto;

import java.io.IOException;
import java.io.PrintStream;
import java.nio.file.Files;
import java.nio.file.Path;
import java.sql.Connection;
import java.sql.DriverManager;
import java.sql.PreparedStatement;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.sql.Statement;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Set;

/**
 * 암호화 키(SHOP_CRYPTO_KEY) 교체 (2026-12-23, 보안 기준서 7.3). 서버를 띄우지 않고 한 번 돌고 끝나는 명령 (BackendApplication.main이 부름).
 *   java -jar app.jar check-key                        지금 키(와 있으면 새 키)로 몇 개가 풀리는지만 봄
 *   java -jar app.jar rotate-key [못 푸는 값 허용 수]   모든 암호문을 새 키로 다시 암호화하고 검색값(HMAC)도 다시 계산
 * 환경 변수: SHOP_CRYPTO_KEY(지금 키) · SHOP_CRYPTO_KEY_NEW(새 키) · DB_URL · DB_USER · DB_PASSWORD
 *
 * 묶이지 않은 옛 형식(v1) 암호문도 읽어서 새 키의 v2(행에 묶음, CipherBinding)로 바꿈 (2026-12-24). 앱은 v2만 풂.
 *
 * 앱을 멈추고 돌림 (deploy/rotate_key.sh가 백업·멈춤·키 바꿔 적기·다시 켜기까지). 전부 한 트랜잭션이라 하나라도 어긋나면 처음 그대로.
 * 값은 어디에도 찍지 않고 개수만 보여 줌.
 */
public final class KeyRotation {

    /** 끝 코드 (rotate_key.sh가 봄) */
    static final int OK = 0, FAILED = 1, USAGE = 2, ON_NEW_KEY = 4, MIXED = 5;


    private interface Hash {
        String of(FieldCrypto c, String plain, String bank);
    }

    /** 이름표에 들어가는 칸들(SELECT 순서 그대로) → 이름표 */
    private interface Bind {
        String of(String[] v);
    }

    /** 암호문 칸 하나. bindCols·bind = 암호문을 묶을 이름표 (앱과 같은 CipherBinding). hashCol = 같이 다시 계산할 검색값 (없으면 null), bankCol = 계좌 검색값에 들어가는 은행코드 */
    private record Col(String table, String id, String enc, String hashCol, String bankCol, Hash hash, List<String> bindCols, Bind bind) {
        String name() {
            return table + "." + enc;
        }
    }

    private static final Hash ACCOUNT = (c, plain, bank) -> c.accountHash(bank, plain);

    /** 순서 중요: 저장계좌·환불계좌의 검색값은 DB 규칙(-20314)이 계좌인증요청과 같은지 보므로 인증요청 먼저 */
    private static final List<Col> COLS = List.of(
            new Col("ACCOUNT_VERIFICATION", "ACCOUNT_VERIFY_ID", "ACCOUNT_NO_ENC", "ACCOUNT_HASH", "BANK_CODE", ACCOUNT,
                    List.of("PAYMENT_CANCEL_ID", "MEMBER_ID", "GUEST_ID", "BANK_CODE"), v -> CipherBinding.accountVerification(v[0], v[1], v[2], v[3])),
            new Col("MEMBER_BANK_ACCOUNT", "MEMBER_ACCOUNT_ID", "ACCOUNT_NO_ENC", "ACCOUNT_HASH", "BANK_CODE", ACCOUNT,
                    List.of("MEMBER_ID", "BANK_CODE"), v -> CipherBinding.memberAccount(v[0], v[1])),
            new Col("REFUND_ACCOUNT", "REFUND_ACCOUNT_ID", "ACCOUNT_NO_ENC", "ACCOUNT_HASH", "BANK_CODE", ACCOUNT,
                    List.of("PAYMENT_CANCEL_ID", "BANK_CODE"), v -> CipherBinding.refundAccount(v[0], v[1])),
            new Col("ORDERS", "ORDER_NO", "ORDERER_PHONE_ENC", "ORDERER_PHONE_HASH", null, (c, plain, bank) -> c.phoneHash(plain),
                    List.of("ORDER_NO"), v -> CipherBinding.orderPhone(v[0])),
            new Col("ORDERS", "ORDER_NO", "ORDERER_EMAIL_ENC", "ORDERER_EMAIL_HASH", null, (c, plain, bank) -> c.emailHash(plain),
                    List.of("ORDER_NO"), v -> CipherBinding.orderEmail(v[0])),
            new Col("ADMIN", "ADMIN_ID", "OTP_SECRET_ENC", null, null, null, List.of("ADMIN_ID"), v -> CipherBinding.adminOtp(v[0])),
            new Col("ADMIN_PASSKEY", "PASSKEY_ID", "PUBLIC_KEY_ENC", null, null, null, List.of("ADMIN_ID", "CREDENTIAL_ID"), v -> CipherBinding.adminPasskey(v[0], v[1])),
            new Col("MEMBER", "MEMBER_ID", "CI_ENC", null, null, null, List.of("MEMBER_ID"), v -> CipherBinding.memberCi(v[0])));

    private record Row(String id, String enc, String hash, String bank, String binding) {
    }

    private record Counts(int current, int next, int unreadable, int oldFormat) {
    }

    private static final class Abort extends RuntimeException {
        Abort(String message) {
            super(message);
        }
    }

    private final PrintStream out;
    private final FieldCrypto current;
    private final FieldCrypto next;   // check-key에서는 없을 수 있음

    KeyRotation(PrintStream out, FieldCrypto current, FieldCrypto next) {
        this.out = out;
        this.current = current;
        this.next = next;
    }

    public static boolean handles(String[] args) {
        return args.length > 0 && (args[0].equals("rotate-key") || args[0].equals("check-key"));
    }

    public static int main(String[] args, Map<String, String> env, PrintStream out) {
        try {
            boolean rotate = args[0].equals("rotate-key");
            String now = env.get("SHOP_CRYPTO_KEY");
            String nextKey = env.get("SHOP_CRYPTO_KEY_NEW");
            boolean hasNext = nextKey != null && !nextKey.isBlank();
            if (rotate && !hasNext) throw new IllegalArgumentException("SHOP_CRYPTO_KEY_NEW(새 키)가 없음");
            if (hasNext && nextKey.equals(now)) throw new IllegalArgumentException("새 키가 지금 키와 같음");
            int allow = args.length > 1 ? Integer.parseInt(args[1]) : 0;
            KeyRotation r = new KeyRotation(out, new FieldCrypto(now), hasNext ? new FieldCrypto(nextKey) : null);
            try (Connection c = DriverManager.getConnection(need(env, "DB_URL"), need(env, "DB_USER"), need(env, "DB_PASSWORD"))) {
                return rotate ? r.rotate(c, allow) : r.check(c);
            }
        } catch (IllegalArgumentException | IllegalStateException e) {
            out.println("설정 오류: " + e.getMessage());
            return USAGE;
        } catch (Abort | SQLException e) {
            out.println("멈춤 (아무것도 안 바뀜): " + e.getMessage());
            return FAILED;
        }
    }

    /** 환경 변수 + 없는 것은 /run/secrets 파일 (배포에서는 비밀값을 환경 변수로 안 줌) */
    public static Map<String, String> environment() {
        Map<String, String> env = new HashMap<>(System.getenv());
        for (String name : List.of("DB_PASSWORD", "SHOP_CRYPTO_KEY")) {
            Path file = Path.of("/run/secrets", name);
            if (env.getOrDefault(name, "").isBlank() && Files.isReadable(file)) {
                try {
                    env.put(name, Files.readString(file).strip());
                } catch (IOException e) {
                    throw new IllegalStateException(file + " 을 못 읽음", e);
                }
            }
        }
        return env;
    }

    private static String need(Map<String, String> env, String name) {
        String v = env.get(name);
        if (v == null || v.isBlank()) throw new IllegalArgumentException(name + " 없음");
        return v;
    }

    /** 0 = 지금 키로 풀림 · 4 = 이미 새 키로 바뀌어 있음 · 5 = 섞여 있음 (한 트랜잭션이라 정상이면 안 생김) */
    int check(Connection c) throws SQLException {
        requireKnownColumns(c);
        int cur = 0, nxt = 0, bad = 0, old = 0;
        for (Col col : COLS) {
            Counts n = count(read(c, col, false));
            out.printf("%-38s 지금 키 %d · 새 키 %d · 못 풂 %d%n", col.name(), n.current, n.next, n.unreadable);
            cur += n.current;
            nxt += n.next;
            bad += n.unreadable;
            old += n.oldFormat;
        }
        if (old > 0) out.printf("이 중 옛 형식(v1) %d개: 앱이 풀지 못함 → rotate-key로 v2로 바꿔야 함%n", old);
        out.printf("합계|%d|%d|%d%n", cur, nxt, bad);
        return nxt == 0 ? OK : cur == 0 ? ON_NEW_KEY : MIXED;
    }

    int rotate(Connection c, int allowUnreadable) throws SQLException {
        requireKnownColumns(c);
        c.setAutoCommit(false);
        try (Statement s = c.createStatement()) {
            requireAlone(s);
            s.execute("SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs");
            // 인증 끝난 계좌·환불계좌는 고칠 수 없게 막혀 있음(-20313·-20533). 이 값이 1이면 암호문·검색값 두 칸만 허용
            s.execute("SET @key_rotation = 1, @load_mode = 0, @delivery_load = 0, @admin_id = NULL, @access_ip = NULL, @admin_reason = NULL");
            int unreadable = 0, changed = 0;
            for (Col col : COLS) {
                List<Row> before = read(c, col, true);
                int bad = count(before).unreadable;
                int done = reencrypt(c, col, before);
                verify(col, before, read(c, col, true));
                out.printf("%-38s 다시 암호화 %d · 못 풀어 그대로 둠 %d%n", col.name(), done, bad);
                unreadable += bad;
                changed += done;
            }
            if (unreadable > allowUnreadable) {
                throw new Abort("지금 키로 못 푸는 값이 " + unreadable + "개 (허용 " + allowUnreadable
                        + "개). 키가 맞는지 먼저 확인. 원래부터 못 푸는 값(이관·데모 자료)이면 허용 수를 적어 다시");
            }
            c.commit();
            out.printf("끝: %d개를 새 키로 바꿈%n", changed);
            return OK;
        } catch (SQLException | RuntimeException e) {
            c.rollback();
            throw e;
        }
    }

    private int reencrypt(Connection c, Col col, List<Row> rows) throws SQLException {
        // 고친일시는 그대로: 내용이 바뀐 것이 아니라 담는 방법만 바뀜 (고친일시로 알림·통계를 고르는 곳이 있음)
        String sql = "UPDATE " + col.table + " SET " + col.enc + " = ?, " + (col.hashCol == null ? "" : col.hashCol + " = ?, ")
                + "UPDATED_AT = UPDATED_AT WHERE " + col.id + " = ?";
        int n = 0;
        try (PreparedStatement u = c.prepareStatement(sql)) {
            for (Row r : rows) {
                String plain = open(r);
                if (plain == null) {
                    if (next.decrypt(r.enc, r.binding) != null) throw new Abort(col.name() + "에 이미 새 키로 된 값이 있음 → check-key로 확인");
                    continue;
                }
                if (col.hash != null && !Objects.equals(r.hash, col.hash.of(current, plain, r.bank))) {
                    throw new Abort(col.name() + " " + r.id + ": 저장된 검색값이 지금 키로 계산한 값과 다름");
                }
                int i = 1;
                u.setString(i++, next.encrypt(plain, r.binding));
                if (col.hash != null) u.setString(i++, col.hash.of(next, plain, r.bank));
                u.setString(i, r.id);
                if (u.executeUpdate() != 1) throw new Abort(col.name() + " " + r.id + ": 바뀐 줄이 1이 아님");
                n++;
            }
        }
        return n;
    }

    /** 바꾼 뒤 DB에서 다시 읽어, 새 키로 푼 값이 예전 값과 같고 검색값도 맞는지 전부 확인 (커밋 전) */
    private void verify(Col col, List<Row> before, List<Row> after) {
        if (before.size() != after.size()) throw new Abort(col.name() + ": 줄 수가 달라짐");
        for (int i = 0; i < before.size(); i++) {
            Row b = before.get(i), a = after.get(i);
            String plain = open(b);
            boolean same = plain == null ? b.equals(a)
                    : b.id.equals(a.id) && plain.equals(next.decrypt(a.enc, a.binding)) && open(a) == null
                      && (col.hash == null || col.hash.of(next, plain, a.bank).equals(a.hash));
            if (!same) throw new Abort(col.name() + " " + b.id + ": 다시 읽어 보니 맞지 않음");
        }
    }

    /** 지금 키로: v2, 아니면 옛 v1 */
    private String open(Row r) {
        String plain = current.decrypt(r.enc, r.binding);
        return plain != null ? plain : current.decryptV1(r.enc);
    }

    private Counts count(List<Row> rows) {
        int cur = 0, nxt = 0, bad = 0, old = 0;
        for (Row r : rows) {
            if (open(r) != null) {
                cur++;
                if (current.decryptV1(r.enc) != null) old++;
            } else if (next != null && next.decrypt(r.enc, r.binding) != null) nxt++;
            else bad++;
        }
        return new Counts(cur, nxt, bad, old);
    }

    /** 값이 있는 줄 전부 (개인정보를 파기한 '(파기)'는 빼고) */
    private static List<Row> read(Connection c, Col col, boolean lock) throws SQLException {
        String sql = "SELECT " + col.id + ", " + col.enc + ", " + (col.hashCol == null ? "NULL" : col.hashCol) + ", "
                + (col.bankCol == null ? "NULL" : col.bankCol) + ", " + String.join(", ", col.bindCols) + " FROM " + col.table
                + " WHERE " + col.enc + " IS NOT NULL AND " + col.enc + " <> '(파기)' ORDER BY " + col.id + (lock ? " FOR UPDATE" : "");
        List<Row> rows = new ArrayList<>();
        try (Statement s = c.createStatement(); ResultSet r = s.executeQuery(sql)) {
            while (r.next()) {
                String[] v = new String[col.bindCols.size()];
                for (int i = 0; i < v.length; i++) v[i] = r.getString(5 + i);
                rows.add(new Row(r.getString(1), r.getString(2), r.getString(3), r.getString(4), col.bind.of(v)));
            }
        }
        return rows;
    }

    /** 나중에 암호문 칸(…_ENC)을 더 만들고 여기 목록에 안 넣으면, 그 칸만 옛 키로 남아 영영 못 풀게 됨 → 먼저 멈춤 */
    private static void requireKnownColumns(Connection c) throws SQLException {
        Set<String> found = new HashSet<>();
        try (Statement s = c.createStatement(); ResultSet r = s.executeQuery("""
                SELECT C.TABLE_NAME, C.COLUMN_NAME FROM information_schema.COLUMNS C
                  JOIN information_schema.TABLES T ON T.TABLE_SCHEMA = C.TABLE_SCHEMA AND T.TABLE_NAME = C.TABLE_NAME AND T.TABLE_TYPE = 'BASE TABLE'
                 WHERE C.TABLE_SCHEMA = DATABASE() AND C.COLUMN_NAME LIKE '%\\_ENC'""")) {
            while (r.next()) found.add(r.getString(1) + "." + r.getString(2));
        }
        Set<String> known = new HashSet<>();
        COLS.forEach(col -> known.add(col.name()));
        if (!found.equals(known)) throw new Abort("암호문 칸 목록이 DB와 다름 → KeyRotation.COLS를 고쳐야 함. DB " + found + " / 도구 " + known);
    }

    /**
     * 앱이 켜져 있으면 도는 동안 옛 키로 새 값을 넣을 수 있음 → 같은 DB 계정의 다른 연결이 계속 있으면 멈춤.
     * DB 컨테이너의 상태 확인(5초마다, 같은 계정)은 금방 끊기므로 잠깐 기다리며 다시 봄 (앱의 연결 풀은 계속 붙어 있음)
     */
    private static void requireAlone(Statement s) throws SQLException {
        int others = 0;
        for (int i = 0; i < 10; i++) {
            try (ResultSet r = s.executeQuery("""
                    SELECT COUNT(*) FROM information_schema.PROCESSLIST
                     WHERE DB = DATABASE() AND ID <> CONNECTION_ID() AND USER = SUBSTRING_INDEX(USER(), '@', 1)""")) {
                r.next();
                others = r.getInt(1);
            }
            if (others == 0) return;
            try {
                Thread.sleep(300);
            } catch (InterruptedException e) {
                Thread.currentThread().interrupt();
                break;
            }
        }
        throw new Abort("이 DB에 다른 연결이 " + others + "개 있음 → 앱을 먼저 멈춰 주세요");
    }
}

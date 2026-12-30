package com.shop.order;

import lombok.extern.slf4j.Slf4j;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.stereotype.Component;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;

import java.io.IOException;
import java.net.ConnectException;
import java.net.URI;
import java.net.URLEncoder;
import java.net.http.HttpClient;
import java.net.http.HttpConnectTimeoutException;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.time.LocalDateTime;
import java.time.OffsetDateTime;
import java.time.ZoneId;
import java.time.format.DateTimeFormatter;
import java.util.ArrayList;
import java.util.Base64;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.Set;
import java.util.function.LongSupplier;

/**
 * 토스페이먼츠 (카드·간편결제). shop.pg.provider=toss일 때만 씀. 포트폴리오라 시험 키(test_)만 받음 → 실제 돈이 나가지 않음.
 * 흐름: 화면이 토스 결제창을 열어 카드 인증 → paymentKey를 받아 옴 → 우리 서버가 /v1/payments/confirm으로 승인 (이때 결제됨).
 *  - 토스의 orderId = "shop-" + 우리 결제 번호(key) → 응답이 끊겨도 이 번호로 조회. 승인 금액은 늘 우리 DB 금액
 *  - POST에는 Idempotency-Key (15일 동안 같은 번호는 처음 결과를 돌려줌)
 *  - 우리 PG거래번호(PG_TID) = paymentKey
 * 가상계좌는 토스와 계약한 뒤에야 시험할 수 있어 끔 (무통장입금은 결제사와 상관없이 됨)
 */
@Slf4j
@Component
@ConditionalOnProperty(name = "shop.pg.provider", havingValue = "toss")
public class TossPgClient implements PgClient {

    /** 화면(tossPay.ts)과 같은 글자. 대사가 우리 거래만 골라 보는 데도 씀 */
    static final String ORDER_PREFIX = "shop-";
    private static final int TID_MAX = 100;   // PAYMENT_DETAIL.PG_TID 칸 길이
    private static final ZoneId SEOUL = ZoneId.of("Asia/Seoul");
    private static final Set<String> APPROVED = Set.of("DONE", "PARTIAL_CANCELED");

    private final String base;
    private final String clientKey;
    private final String auth;
    private final Duration timeout;
    private final ObjectMapper json;
    /** 지금 시각(ms). 시험에서 바꿈 */
    LongSupplier clock = System::currentTimeMillis;
    private final HttpClient http = HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(5)).build();

    @Autowired
    public TossPgClient(@Value("${shop.pg.toss.api:https://api.tosspayments.com}") String api, @Value("${shop.pg.toss.client-key:}") String clientKey, @Value("${shop.pg.toss.secret-key:}") String secretKey, ObjectMapper json) {
        this(api, clientKey, secretKey, Duration.ofSeconds(40), json);
    }

    TossPgClient(String base, String clientKey, String secretKey, Duration timeout, ObjectMapper json) {
        if (!clientKey.startsWith("test_ck") || !secretKey.startsWith("test_sk")) {
            throw new IllegalStateException("토스 시험 키가 필요합니다: shop.pg.toss.client-key(test_ck…), shop.pg.toss.secret-key(test_sk…). docs/결제사_연결_준비.md");
        }
        this.base = base;
        this.clientKey = clientKey;
        this.auth = "Basic " + Base64.getEncoder().encodeToString((secretKey + ":").getBytes(StandardCharsets.UTF_8));
        this.timeout = timeout;
        this.json = json;
    }

    @Override
    public String provider() {
        return "토스페이먼츠";
    }

    @Override
    public String windowClientKey() {
        return clientKey;
    }

    @Override
    public boolean virtualAccounts() {
        return false;
    }

    // ── 승인

    @Override
    public Approval approve(ApproveRequest r) {
        String token = r.windowToken();
        if (token == null || token.isBlank() || token.length() > TID_MAX) {
            throw new Declined("인증실패", "결제창에서 카드 인증을 마치지 못했습니다. 다시 결제해 주세요.", "NO_PAYMENT_KEY", null);
        }
        Reply p = post("/v1/payments/confirm", r.key(), Map.of("paymentKey", token, "orderId", ORDER_PREFIX + r.key(), "amount", r.amount()));
        if (p.ok()) {
            if (!APPROVED.contains(p.text("status"))) throw new IllegalStateException("승인 응답의 상태가 이상함: " + p.text("status"));
            return approval(p.body());
        }
        // 확실한 거절만 Declined. 이미 처리됨·일시 오류·서버 오류는 결과를 모름 → 부르는 쪽이 조회
        if (p.unsure() || "ALREADY_PROCESSED_PAYMENT".equals(p.code())) throw p.unknown("승인");
        if (p.status() == 401 || p.code().contains("API_KEY")) {
            log.error("토스 키 오류 {} {}", p.status(), p.code());
            throw new NotSent("토스 키 오류 " + p.code(), null);
        }
        throw new Declined(failType(p.code()), p.message(), cut(p.code(), 20), null);
    }

    static String failType(String code) {
        if (code.equals("REJECT_CARD_PAYMENT")) return "한도초과";
        if (code.contains("SESSION") || code.contains("EXPIRED")) return "시간초과";
        return code.contains("CARD") || code.startsWith("REJECT") ? "카드거절" : "PG오류";
    }

    @Override
    public Optional<Approval> findApproval(String key) {
        Reply p = get("/v1/payments/orders/" + enc(ORDER_PREFIX + key));
        if (p.status() == 404) return Optional.empty();
        if (!p.ok()) throw p.unknown("조회");
        return APPROVED.contains(p.text("status")) ? Optional.of(approval(p.body())) : Optional.empty();
    }

    private static Approval approval(JsonNode p) {
        JsonNode card = p.path("card");
        String type = text(card, "cardType");
        return new Approval(text(p, "paymentKey"), cut(text(card, "approveNo"), 20), cut(text(card, "number"), 20),
                type != null && Set.of("신용", "체크", "기프트").contains(type) ? type : null,
                receipt(text(p.path("receipt"), "url")), "0000", p.path("totalAmount").asLong());
    }

    private static String receipt(String url) {
        return url != null && url.startsWith("https://") && url.length() <= 500 ? url : null;
    }

    // ── 취소: 취소 이유 끝에 우리 번호를 붙여, 응답이 끊겨도 어느 취소인지 찾음

    @Override
    public String cancel(CancelRequest r) {
        // 실패한 환불을 다시 하면 우리 번호가 같은데, 토스는 같은 멱등키에 15일 동안 처음 오류를 그대로 돌려줌
        // → 이미 된 취소가 있는지 먼저 보고, 멱등키는 분마다 바꿈 (동시에 두 번 보내는 것은 우리 DB가 막음)
        Optional<String> before = findCancel(r.key(), r.pgTid());
        if (before.isPresent()) return before.get();
        Reply p = post("/v1/payments/" + enc(r.pgTid()) + "/cancel", r.key() + "-" + clock.getAsLong() / 60_000,
                Map.of("cancelReason", cut(r.reason(), 100) + mark(r.key()), "cancelAmount", r.amount()));
        if (p.ok()) return canceled(p.body(), r.key()).orElseThrow(() -> new IllegalStateException("취소 응답에 이번 취소가 없음"));
        // 답은 왔는데 애매한 오류: 토스에 남은 취소 기록으로 판단
        if (p.code().equals("ALREADY_CANCELED_PAYMENT") || p.status() == 400 && p.code().equals("PROVIDER_ERROR")) {
            return findCancel(r.key(), r.pgTid()).orElseThrow(() -> new CancelRejected(p.message()));
        }
        if (p.unsure()) throw p.unknown("취소");
        throw new CancelRejected(p.message());
    }

    @Override
    public Optional<String> findCancel(String key, String pgTid) {
        Reply p = get("/v1/payments/" + enc(pgTid));
        if (p.status() == 404) return Optional.empty();
        if (!p.ok()) throw p.unknown("취소 조회");
        return canceled(p.body(), key);
    }

    private static String mark(String key) {
        return " [" + key + "]";
    }

    private static Optional<String> canceled(JsonNode payment, String key) {
        for (JsonNode c : payment.path("cancels")) {
            String reason = text(c, "cancelReason");
            if (reason != null && reason.endsWith(mark(key)) && "DONE".equals(text(c, "cancelStatus"))) return Optional.of(text(c, "transactionKey"));
        }
        return Optional.empty();
    }

    @Override
    public VirtualAccount issueVirtualAccount(String key, String orderNo, long amount, String bankCode) {
        throw new NotSent("가상계좌는 토스와 계약한 뒤에 쓸 수 있음", null);
    }

    // ── 대사: 이 시험 상점의 거래 중 우리 번호("shop-")만

    @Override
    public List<PgTx> transactions(LocalDateTime from, LocalDateTime to) {
        DateTimeFormatter f = DateTimeFormatter.ofPattern("yyyy-MM-dd'T'HH:mm:ss");
        List<PgTx> out = new ArrayList<>();
        String after = null;
        for (int page = 0; page < 20; page++) {
            Reply p = get("/v1/transactions?limit=5000&startDate=" + enc(from.format(f)) + "&endDate=" + enc(to.format(f))
                    + (after == null ? "" : "&startingAfter=" + enc(after)));
            if (!p.ok()) throw p.unknown("거래 목록");
            int n = 0;
            for (JsonNode t : p.body()) {
                n++;
                after = text(t, "transactionKey");
                String orderId = text(t, "orderId"), status = text(t, "status");
                if (orderId == null || status == null || !orderId.startsWith(ORDER_PREFIX)) continue;
                boolean cancel = status.contains("CANCELED");
                if (!cancel && !"DONE".equals(status)) continue;
                String paymentKey = text(t, "paymentKey"), key = orderId.substring(ORDER_PREFIX.length());
                out.add(new PgTx(cancel ? "취소" : "승인", cancel ? after : paymentKey, cancel ? paymentKey : null, null, orderId,
                        Math.abs(t.path("amount").asLong()), at(text(t, "transactionAt")), cancel ? null : key));
            }
            if (n < 5000) break;
        }
        return out;
    }

    private static LocalDateTime at(String s) {
        return OffsetDateTime.parse(s).atZoneSameInstant(SEOUL).toLocalDateTime();
    }

    // ── 통신

    private record Reply(int status, JsonNode body) {
        boolean ok() {
            return status == 200;
        }

        /** 돈이 움직였는지 이 답만으로는 모름 */
        boolean unsure() {
            return status >= 500 || status == 409 || status == 429 || code().equals("PROVIDER_ERROR");
        }

        String text(String name) {
            return TossPgClient.text(body, name);
        }

        String code() {
            String c = text("code");
            return c == null ? "" : c;
        }

        String message() {
            String m = text("message");
            return m == null ? "결제사가 처리하지 못했습니다." : cut(m, 200);
        }

        IllegalStateException unknown(String what) {
            return new IllegalStateException("토스 " + what + " 결과를 모름: " + status + " " + code());
        }
    }

    private Reply post(String path, String key, Map<String, ?> body) {
        return send(HttpRequest.newBuilder(URI.create(base + path)).header("Content-Type", "application/json").header("Idempotency-Key", key)
                .POST(HttpRequest.BodyPublishers.ofString(json.writeValueAsString(body))));
    }

    private Reply get(String path) {
        return send(HttpRequest.newBuilder(URI.create(base + path)).GET());
    }

    private Reply send(HttpRequest.Builder b) {
        try {
            HttpResponse<String> r = http.send(b.header("Authorization", auth).timeout(timeout).build(), HttpResponse.BodyHandlers.ofString());
            return new Reply(r.statusCode(), json.readTree(r.body()));
        } catch (ConnectException | HttpConnectTimeoutException e) {
            throw new NotSent("토스에 연결하지 못함", e);
        } catch (IOException e) {   // 보냈는데 답이 없음
            throw new IllegalStateException("토스 응답을 받지 못함", e);
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
            throw new IllegalStateException("토스 응답을 기다리다 멈춤", e);
        }
    }

    private static String enc(String s) {
        return URLEncoder.encode(s, StandardCharsets.UTF_8);
    }

    private static String text(JsonNode n, String name) {
        JsonNode v = n == null ? null : n.path(name);
        return v == null || v.isMissingNode() || v.isNull() ? null : v.asString();
    }

    private static String cut(String s, int max) {
        return s == null || s.length() <= max ? s : s.substring(0, max);
    }
}

package com.shop.order;

import com.sun.net.httpserver.HttpExchange;
import com.sun.net.httpserver.HttpServer;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;

import java.io.IOException;
import java.net.InetSocketAddress;
import java.net.URLDecoder;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.time.OffsetDateTime;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

/** 토스 연결: 공식 문서의 규격대로 답하는 모의 서버로 확인 (진짜 토스는 시험 키를 넣고 화면에서 결제해 확인) */
class TossPgClientTest extends PgClientContract {

    private final ObjectMapper json = new ObjectMapper();
    private final Map<String, Map<String, Object>> byKey = new HashMap<>();   // paymentKey → 결제
    private final Map<String, Object[]> idem = new HashMap<>();               // 멱등키 → 처음 답
    private final List<Map<String, Object>> txs = new ArrayList<>();
    private HttpServer server;
    private TossPgClient toss;
    /** 다음 요청에만: 0 정상, -1 처리는 하고 답을 안 줌, 그 밖은 이 상태·코드로 답함 */
    private int nextStatus;
    private String nextCode;
    private boolean refuseCancel;

    @BeforeEach
    void start() throws IOException {
        server = HttpServer.create(new InetSocketAddress("127.0.0.1", 0), 0);
        server.createContext("/", this::handle);
        server.start();
        toss = new TossPgClient("http://127.0.0.1:" + server.getAddress().getPort(), "test_ck_x", "test_sk_x", Duration.ofSeconds(1), json);
    }

    @AfterEach
    void stop() {
        server.stop(0);
    }

    @Override
    PgClient client() {
        return toss;
    }

    @Override
    PgClient.ApproveRequest request(String key, long amount) {
        return new PgClient.ApproveRequest(key, "O1", amount, "C01", 0, false, "pay_" + key);
    }

    private void handle(HttpExchange x) throws IOException {
        String path = URLDecoder.decode(x.getRequestURI().getPath(), StandardCharsets.UTF_8);
        String key = x.getRequestHeaders().getFirst("Idempotency-Key");
        String sent = new String(x.getRequestBody().readAllBytes(), StandardCharsets.UTF_8);
        JsonNode in = json.readTree(sent.isEmpty() ? "{}" : sent);
        boolean lookupFirst = path.startsWith("/v1/payments/pay_") && !path.endsWith("/cancel");
        int status = lookupFirst ? 0 : nextStatus;
        if (!lookupFirst) nextStatus = 0;
        if (status > 0) {
            reply(x, status, Map.of("code", nextCode, "message", "시험 오류"));
            return;
        }
        assertThat(x.getRequestHeaders().getFirst("Authorization")).startsWith("Basic ");
        Object[] a = key != null && idem.containsKey(key) ? idem.get(key) : answer(path, in);
        if (key != null) idem.put(key, a);
        if (status < 0) {
            x.close();
            return;
        }
        reply(x, (int) a[0], a[1]);
    }

    private Object[] answer(String path, JsonNode in) {
        if (path.equals("/v1/payments/confirm")) {
            Map<String, Object> p = new LinkedHashMap<>(Map.of("paymentKey", in.path("paymentKey").asString(), "orderId", in.path("orderId").asString(),
                    "status", "DONE", "totalAmount", in.path("amount").asLong(), "balanceAmount", in.path("amount").asLong(),
                    "card", Map.of("number", "12341234****123*", "approveNo", "00000000", "cardType", "신용"), "receipt", Map.of("url", "https://r"),
                    "cancels", new ArrayList<Map<String, Object>>()));
            byKey.put((String) p.get("paymentKey"), p);
            tx(p, "DONE", "tx_" + UUID.randomUUID(), (long) p.get("totalAmount"));
            return new Object[]{200, p};
        }
        if (path.startsWith("/v1/payments/orders/")) {
            String id = path.substring("/v1/payments/orders/".length());
            return byKey.values().stream().filter(p -> id.equals(p.get("orderId"))).findFirst().map(p -> new Object[]{200, p}).orElseGet(this::notFound);
        }
        if (path.equals("/v1/transactions")) return new Object[]{200, txs};
        String[] s = path.split("/");
        Map<String, Object> p = byKey.get(s[3]);
        if (p == null) return notFound();
        if (s.length == 4) return new Object[]{200, p};
        if (refuseCancel) return new Object[]{403, Map.of("code", "NOT_CANCELABLE_PAYMENT", "message", "취소 할 수 없는 결제 입니다.")};
        long left = (long) p.get("balanceAmount"), amount = in.path("cancelAmount").asLong();
        if (left == 0) return new Object[]{400, Map.of("code", "ALREADY_CANCELED_PAYMENT", "message", "이미 취소된 결제 입니다.")};
        if (amount > left) return new Object[]{403, Map.of("code", "NOT_CANCELABLE_AMOUNT", "message", "취소 할 수 없는 금액 입니다.")};
        String tid = "cancel_" + UUID.randomUUID();
        @SuppressWarnings("unchecked") List<Map<String, Object>> cancels = (List<Map<String, Object>>) p.get("cancels");
        cancels.add(Map.of("transactionKey", tid, "cancelReason", in.path("cancelReason").asString(), "cancelAmount", amount, "cancelStatus", "DONE"));
        p.put("balanceAmount", left - amount);
        p.put("status", left == amount ? "CANCELED" : "PARTIAL_CANCELED");
        tx(p, (String) p.get("status"), tid, amount);
        return new Object[]{200, p};
    }

    private Object[] notFound() {
        return new Object[]{404, Map.of("code", "NOT_FOUND_PAYMENT", "message", "존재하지 않는 결제 정보 입니다.")};
    }

    private void tx(Map<String, Object> p, String status, String tid, long amount) {
        txs.add(Map.of("transactionKey", tid, "paymentKey", p.get("paymentKey"), "orderId", p.get("orderId"), "status", status, "amount", amount,
                "transactionAt", OffsetDateTime.now().toString()));
    }

    private void reply(HttpExchange x, int status, Object body) throws IOException {
        byte[] b = json.writeValueAsBytes(body);
        x.sendResponseHeaders(status, b.length);
        x.getResponseBody().write(b);
        x.close();
    }

    @Test
    void 카드_거절은_거절로() {
        nextStatus = 403;
        nextCode = "REJECT_CARD_PAYMENT";
        assertThatThrownBy(() -> toss.approve(request(newKey(), 1000))).isInstanceOfSatisfying(PgClient.Declined.class,
                e -> assertThat(e.failType()).isEqualTo("한도초과"));
    }

    @Test
    void 답이_없거나_애매한_오류는_결과를_모름_으로() {
        for (int status : new int[]{-1, 500, 400, 409}) {
            String key = newKey();
            nextStatus = status;
            nextCode = status == 400 ? "PROVIDER_ERROR" : "FAILED_INTERNAL_SYSTEM_PROCESSING";
            assertThatThrownBy(() -> toss.approve(request(key, 1000))).as("상태 " + status)
                    .isNotInstanceOf(PgClient.Declined.class).isNotInstanceOf(PgClient.NotSent.class);
            assertThat(toss.findApproval(key).isPresent()).isEqualTo(status == -1);   // 답만 없었던 것은 승인돼 있음
        }
    }

    @Test
    void 취소_답이_끊겨도_우리_번호로_찾음() {
        PgClient.Approval a = toss.approve(request(newKey(), 1000));
        PgClient.CancelRequest c = new PgClient.CancelRequest(newKey(), a.pgTid(), 400, "부분 환불");
        nextStatus = -1;
        assertThatThrownBy(() -> toss.cancel(c)).isNotInstanceOf(PgClient.CancelRejected.class);
        assertThat(toss.findCancel(c.key(), a.pgTid())).isPresent();
        assertThat(toss.cancel(c)).isEqualTo(toss.findCancel(c.key(), a.pgTid()).get());
    }

    @Test
    void 거절된_환불을_나중에_다시_하면_처음_오류에_묶이지_않음() {
        PgClient.Approval a = toss.approve(request(newKey(), 1000));
        PgClient.CancelRequest c = new PgClient.CancelRequest(newKey(), a.pgTid(), 1000, "환불");
        refuseCancel = true;
        assertThatThrownBy(() -> toss.cancel(c)).isInstanceOf(PgClient.CancelRejected.class);
        refuseCancel = false;
        toss.clock = () -> System.currentTimeMillis() + 120_000;
        String tid = toss.cancel(c);
        toss.clock = () -> System.currentTimeMillis() + 240_000;
        assertThat(toss.cancel(c)).isEqualTo(tid);   // 또 불러도 두 번 환불하지 않음
        assertThat(txs).filteredOn(t -> "CANCELED".equals(t.get("status"))).hasSize(1);
    }

    @Test
    void 조회가_안_되면_없음이라고_하지_않음() {
        nextStatus = 500;
        nextCode = "X";
        assertThatThrownBy(() -> toss.findApproval(newKey())).isInstanceOf(IllegalStateException.class);
    }

    @Test
    void 연결도_안_되면_보내지_못함() {
        server.stop(0);
        assertThatThrownBy(() -> toss.approve(request(newKey(), 1000))).isInstanceOf(PgClient.NotSent.class);
    }

    @Test
    void 결제창을_거치지_않으면_토스에_보내지_않음() {
        assertThatThrownBy(() -> toss.approve(new PgClient.ApproveRequest(newKey(), "O1", 1000, "C01", 0, false, null))).isInstanceOf(PgClient.Declined.class);
        assertThat(txs).isEmpty();
    }

    @Test
    void 다른_곳에서_만든_거래는_대사하지_않음() {
        txs.add(Map.of("transactionKey", "t", "paymentKey", "p", "orderId", "someone-else", "status", "DONE", "amount", 1, "transactionAt", OffsetDateTime.now().toString()));
        assertThat(toss.transactions(java.time.LocalDateTime.now().minusDays(1), java.time.LocalDateTime.now())).isEmpty();
    }

    @Test
    void 실제_결제_키는_받지_않음() {
        assertThatThrownBy(() -> new TossPgClient("http://x", "live_ck_x", "live_sk_x", Duration.ofSeconds(1), json)).hasMessageContaining("시험 키");
    }
}

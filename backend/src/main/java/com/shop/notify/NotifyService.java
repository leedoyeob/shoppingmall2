package com.shop.notify;

import com.shop.common.CipherBinding;
import com.shop.common.FieldCrypto;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.stereotype.Service;
import org.springframework.transaction.support.TransactionTemplate;

import java.time.LocalDateTime;
import java.time.LocalTime;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.function.BiFunction;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * 알림 만들기·보내기 (주문·결제·배송 코드는 건드리지 않음).
 * 1) 만들기: 최근 lookback 시간 안에 생긴 일(결제완료·발송·배송완료·주문취소·환불완료·교환반품 승인)과 다시 살 수 있게 된 재입고 신청을 찾아
 *    사용 중인 틀로 문구를 채워 '요청' 행을 넣음. 발송요청키(이벤트|채널|꼬리)가 같으면 두 번 만들지 않음 (UQ_NOTI_REQUEST).
 * 2) 보내기: '요청' → 업체 접수 → '접수', 거절이면 '실패'(일시·영구). '접수' → 업체 결과 → '성공'.
 * 3) 재시도: 일시 실패는 delay 뒤 새 행(재시도원본·차수+1, 키#R차수)으로 autoRetry번까지. 마지막 한 번(3차)은 관리자 몫으로 남김.
 */
@Slf4j
@Service
@RequiredArgsConstructor
public class NotifyService {

    /** 이벤트마다 v1~v4가 틀의 어느 자리인지 */
    static final Map<String, List<String>> VARS = Map.ofEntries(
            Map.entry("결제완료", List.of("고객명", "주문번호", "결제내역")),
            Map.entry("발송", List.of("주문번호", "택배사", "운송장번호", "배송조회링크")),
            Map.entry("배송완료", List.of("주문번호")),
            Map.entry("주문취소", List.of("주문번호", "취소사유")),
            Map.entry("환불완료", List.of("주문번호", "환불금액")),
            Map.entry("교환반품접수", List.of("신청유형", "회수기한")),
            Map.entry("재입고", List.of("상품명", "옵션")),
            Map.entry("쿠폰발급", List.of("쿠폰명")),
            Map.entry("적립금소멸예정", List.of("만료일", "금액")),
            Map.entry("휴면예정", List.of("휴면예정일")),
            Map.entry("새기기로그인", List.of("일시", "기기", "접속IP")),
            Map.entry("관리자낯선곳로그인", List.of("일시", "접속IP")));
    static final int MAX_RETRY = 3;
    private static final Pattern VAR = Pattern.compile("#\\{([^}]+)}");

    private final NotifyMapper mapper;
    private final NotifyClient client;
    private final FieldCrypto crypto;
    private final TransactionTemplate tx;

    @Value("${shop.notify.lookback-hours:24}")
    private int lookbackHours;
    @Value("${shop.notify.auto-retry:2}")
    private int autoRetry;
    @Value("${shop.notify.retry-delay-seconds:60}")
    private int retryDelaySeconds;
    /** 적립금 소멸 예정 안내: 며칠 안에 사라질 적립금이 있으면 */
    @Value("${shop.notify.point-expire-days:30}")
    private int pointNoticeDays;
    /** 휴면 예정 안내: 휴면이 되기 며칠 전 (정보통신망법 시행령: 30일 전까지 알림) */
    @Value("${shop.notify.dormant-notice-days:30}")
    private int dormantNoticeDays;

    public record Run(int created, int accepted, int failed, int succeeded, int retried) {
    }

    /** 한 차례: 만들기 → 재시도 만들기 → 보내기 → 결과 받기 */
    public Run runOnce(boolean noDelay) {
        int created = createAll();
        int retried = retryAll(noDelay ? 0 : retryDelaySeconds);
        int[] sent = sendRequested();
        int ok = collectResults();
        return new Run(created, sent[0], sent[1], ok, retried);
    }

    // ── 1) 만들기 ──

    int createAll() {
        // 이벤트마다 문자 쪽 하나(알림톡 → 문자 순)와 이메일 하나. 이메일은 받는 주소가 있을 때만 (2026-12-12)
        Map<String, NotifyMapper.Template> tpl = new LinkedHashMap<>();
        Map<String, NotifyMapper.Template> mail = new LinkedHashMap<>();
        for (var t : mapper.activeTemplates()) {
            if ("이메일".equals(t.channel())) mail.put(t.eventType(), t);
            else tpl.merge(t.eventType(), t, (a, b) -> "알림톡".equals(a.channel()) ? a : b);
        }
        LocalDateTime since = LocalDateTime.now().minusHours(lookbackHours);
        int n = 0;
        for (Map<String, NotifyMapper.Template> m : List.of(tpl, mail)) {
            n += create(m.get("결제완료"), since, mapper::paidOrders);
            n += create(m.get("발송"), since, mapper::shippedBoxes);
            n += create(m.get("배송완료"), since, mapper::deliveredBoxes);
            n += create(m.get("주문취소"), since, mapper::canceledOrders);
            n += create(m.get("환불완료"), since, mapper::refunds);
            n += create(m.get("교환반품접수"), since, mapper::approvedClaims);
        }
        NotifyMapper.Template restock = tpl.get("재입고");
        if (restock != null) {
            for (var e : mapper.restocked(200)) {
                // 알림 행 + 신청을 '보냄'으로 한 트랜잭션 (둘 중 하나만 되는 일 없게)
                Boolean made = tx.execute(s -> {
                    if (!insertFor(restock, e)) return false;
                    mapper.markInterestSent(e.interestId());
                    return true;
                });
                if (Boolean.TRUE.equals(made)) n++;
            }
        }
        n += createCoupons(tpl.get("쿠폰발급"), since);
        n += createCoupons(mail.get("쿠폰발급"), since);
        for (Map<String, NotifyMapper.Template> m : List.of(tpl, mail)) {
            NotifyMapper.Template points = m.get("적립금소멸예정");
            if (points != null) for (var e : mapper.expiringPoints(prefix(points), pointNoticeDays)) if (insertFor(points, e)) n++;
            NotifyMapper.Template newLogin = m.get("새기기로그인");
            if (newLogin != null) for (var e : mapper.newDeviceLogins(prefix(newLogin), since)) if (insertFor(newLogin, e)) n++;
            NotifyMapper.Template dormant = m.get("휴면예정");
            if (dormant != null) {
                for (var e : mapper.dormantSoon(prefix(dormant), dormantNoticeDays)) {
                    // 안내 행 + 회원.휴면안내일시를 한 트랜잭션
                    Boolean made = tx.execute(s -> {
                        if (!insertFor(dormant, e)) return false;
                        mapper.markDormantNoticed(e.memberId());
                        return true;
                    });
                    if (Boolean.TRUE.equals(made)) n++;
                }
            }
        }
        NotifyMapper.Template adminLogin = tpl.get("관리자낯선곳로그인");
        if (adminLogin != null) {
            for (var l : mapper.newPlaceAdminLogins(prefix(adminLogin), since)) {
                NotifyMapper.Event e = new NotifyMapper.Event("관리자낯선곳로그인", l.keyTail(), null, null, null, null, l.phone(),
                        null, null, null, l.at(), l.ip(), null, null);
                if (insertFor(adminLogin, e, null, l.adminId())) n++;
            }
        }
        return n;
    }

    /**
     * 쿠폰발급은 광고성 (정보통신망법): 그 채널의 쇼핑정보 수신에 지금 동의한 회원만, 밤 9시 ~ 아침 8시에는 만들지 않음
     * (DB 규칙 TRG_NOTI_RULES -20526·-20527이 같은 것을 다시 막음). 밤에 받은 쿠폰은 아침에 lookback 안이면 그때 만듦.
     */
    private int createCoupons(NotifyMapper.Template t, LocalDateTime since) {
        if (t == null || !adHours(LocalTime.now())) return 0;
        int n = 0;
        for (var c : mapper.issuedCoupons(prefix(t), since, t.channel())) {
            NotifyMapper.Event e = new NotifyMapper.Event("쿠폰발급", c.keyTail(), null, c.memberId(), null, null, c.phone(),
                    null, null, null, c.couponName(), null, null, null);
            if (insertFor(t, e, c.memberCouponId(), null)) n++;
        }
        return n;
    }

    /** 광고성 알림을 만들고 보낼 수 있는 시각: 아침 8시 ~ 밤 9시 전 (20:59) */
    static boolean adHours(LocalTime now) {
        return now.getHour() >= 8 && now.getHour() < 21;
    }

    private int create(NotifyMapper.Template t, LocalDateTime since, BiFunction<String, LocalDateTime, List<NotifyMapper.Event>> find) {
        if (t == null) return 0;
        int n = 0;
        for (var e : find.apply(prefix(t), since)) if (insertFor(t, e)) n++;
        return n;
    }

    private boolean insertFor(NotifyMapper.Template t, NotifyMapper.Event e) {
        return insertFor(t, e, null, null);
    }

    private boolean insertFor(NotifyMapper.Template t, NotifyMapper.Event e, Long memberCouponId, String receiverAdminId) {
        String phone = null;
        String email = null;
        if ("이메일".equals(t.channel())) {
            email = emailOf(e);
            if (email == null) return false;   // 이메일이 없는 주문자·회원은 건너뜀 (문자 쪽 알림은 따로 감)
        } else {
            phone = e.phone() != null ? e.phone() : e.phoneEnc() == null ? null : crypto.decrypt(e.phoneEnc(), CipherBinding.orderPhone(e.orderNo()));
            if (phone == null) return false;
        }
        String body = fill(t.body(), e);
        String title = t.title() == null ? null : fill(t.title(), e);
        try {
            return mapper.insert(new NotifyMapper.NewNotification(t.templateCode(), prefix(t) + e.keyTail(), null, 0, e.memberId(), e.guestId(),
                    phone, email, e.orderNo(), e.dispatchId(), e.claimId(), e.interestId(), memberCouponId, title, body, null, receiverAdminId)) == 1;
        } catch (DuplicateKeyException dup) {
            return false;   // 다른 서버·차례가 먼저 만듦
        } catch (RuntimeException ex) {
            log.warn("알림을 만들지 못함 {} {}: {}", t.eventType(), e.keyTail(), ex.getMessage());
            return false;
        }
    }

    /** 이메일 받는 곳: 주문 알림은 주문자 이메일(암호문을 풀어서), 아니면 회원 이메일 */
    private String emailOf(NotifyMapper.Event e) {
        NotifyMapper.EmailTarget t = mapper.emailFor(e.orderNo(), e.memberId());
        if (t == null) return null;
        if (e.orderNo() != null) return t.ordererEmailEnc() == null ? null : crypto.decrypt(t.ordererEmailEnc(), CipherBinding.orderEmail(e.orderNo()));
        return t.memberEmail();
    }

    static String prefix(NotifyMapper.Template t) {
        return t.eventType() + "|" + t.channel() + "|";
    }

    static String fill(String text, NotifyMapper.Event e) {
        List<String> names = VARS.getOrDefault(e.eventType(), List.of());
        String[] vals = {e.v1(), e.v2(), e.v3(), e.v4()};
        Matcher m = VAR.matcher(text);
        StringBuilder sb = new StringBuilder();
        while (m.find()) {
            int i = names.indexOf(m.group(1));
            String v = i >= 0 && vals[i] != null ? vals[i] : "-";
            m.appendReplacement(sb, Matcher.quoteReplacement(v));
        }
        m.appendTail(sb);
        return sb.length() > 2000 ? sb.substring(0, 2000) : sb.toString();
    }

    // ── 2) 보내기 ──

    int[] sendRequested() {
        int[] r = {0, 0};
        int[] batch;
        do {
            batch = tx.execute(s -> {
                int[] c = {0, 0, 0};
                for (var o : mapper.lockRequested(50)) {
                    c[2]++;
                    // 광고성: 만든 뒤 수신 동의를 거뒀으면 보내지 않고 끝냄 (DB 규칙 -20526이 접수를 막아 묶음 전체가 실패하지 않게)
                    if ("광고성".equals(o.messageKind()) && !mapper.adConsent(o.notificationId())) {
                        mapper.markFailed(o.notificationId(), "영구", "광고 수신 동의를 거둠");
                        c[1]++;
                        continue;
                    }
                    NotifyClient.SendResult res;
                    try {
                        res = client.send(o.channel(), o.phone(), o.email(), o.title(), o.body());
                    } catch (RuntimeException ex) {
                        res = NotifyClient.SendResult.fail("일시", "업체 연결 실패: " + ex.getClass().getSimpleName());
                    }
                    if (res.accepted()) {
                        mapper.markAccepted(o.notificationId(), res.externalId());
                        c[0]++;
                    } else {
                        mapper.markFailed(o.notificationId(), res.failKind(), res.reason());
                        c[1]++;
                    }
                }
                return c;
            });
            r[0] += batch[0];
            r[1] += batch[1];
        } while (batch[2] == 50);
        return r;
    }

    int collectResults() {
        Integer n = tx.execute(s -> {
            int c = 0;
            for (var a : mapper.lockAccepted(200)) {
                NotifyClient.SendResult res = client.result(a.externalMessageId());
                if (res == null) continue;
                if (res.accepted()) c += mapper.markSucceeded(a.notificationId());
                else mapper.markFailed(a.notificationId(), res.failKind(), res.reason());
            }
            return c;
        });
        return n == null ? 0 : n;
    }

    // ── 3) 재시도 ──

    int retryAll(int delaySeconds) {
        int n = 0;
        for (var f : mapper.retryable(Math.min(autoRetry, MAX_RETRY - 1), delaySeconds, 100)) {
            try {
                if (retry(f, null, f.phone()) != null) n++;
            } catch (RuntimeException ex) {   // 광고성을 밤에 다시 만들려 함(-20527) 등: 다음 차례에
                log.debug("재시도를 지금 못 만듦 {}: {}", f.notificationId(), ex.getMessage());
            }
        }
        return n;
    }

    /** 실패한 알림을 새 행으로 다시 (같은 틀·받는 사람·문구). 관리자면 adminId, 번호는 지금 번호. 만든 행 키를 돌려줌 */
    String retry(NotifyMapper.Failed f, String adminId, String phone) {
        String root = f.requestKey().replaceFirst("#R\\d+$", "");
        String key = root + "#R" + (f.retryNo() + 1);
        try {
            mapper.insert(new NotifyMapper.NewNotification(f.templateCode(), key, f.notificationId(), f.retryNo() + 1, f.memberId(), f.guestId(),
                    phone, f.email(), f.orderNo(), f.dispatchId(), f.claimId(), f.interestId(), f.memberCouponId(), f.title(), f.body(), adminId,
                    f.receiverAdminId()));
            return key;
        } catch (DuplicateKeyException dup) {
            return null;
        }
    }

    /** 관리자 수동 재발송에 쓸 지금 번호: 주문 알림은 주문자 번호, 아니면 회원·관리자 번호, 다 없으면 보낸 번호 */
    String currentPhone(NotifyMapper.Failed f) {
        if (f.ordererPhoneEnc() != null) return crypto.decrypt(f.ordererPhoneEnc(), CipherBinding.orderPhone(f.orderNo()));
        if (f.memberPhone() != null) return f.memberPhone();
        if (f.adminPhone() != null) return f.adminPhone();
        return f.phone();
    }
}

package com.shop.admin.audit;

import com.shop.config.ShopProperties;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.stereotype.Component;

import javax.crypto.Mac;
import javax.crypto.spec.SecretKeySpec;
import java.nio.charset.StandardCharsets;
import java.security.GeneralSecurityException;
import java.util.ArrayList;
import java.util.Base64;
import java.util.HexFormat;
import java.util.List;
import java.util.Objects;

/**
 * 관리자기록 봉인의 계산과 확인 (2026-12-24). DB·시간과 상관없는 부분만 → AuditChainTest.
 * 봉인값 = HMAC-SHA256(SHOP_AUDIT_KEY, 봉인번호 · 앞 봉인값 · 기록의 모든 칸). 키가 DB에 없어서 DB 관리자(root)도 맞는 봉인을 만들 수 없음.
 * 암호화 키(SHOP_CRYPTO_KEY)와 다른 키를 씀: 암호화 키를 교체해도 예전 봉인을 그대로 확인할 수 있게.
 */
@Component
public class AuditChain {

    static final String FIRST = "0".repeat(64);
    private final SecretKeySpec key;

    @Autowired
    public AuditChain(ShopProperties props) {
        this(props.audit() == null ? null : props.audit().key());
    }

    AuditChain(String b64) {
        if (b64 == null || b64.isBlank()) throw new IllegalStateException("shop.audit.key (환경 변수 SHOP_AUDIT_KEY)가 없습니다. Base64 32바이트 키를 넣어 주세요.");
        byte[] k = Base64.getDecoder().decode(b64);
        if (k.length != 32) throw new IllegalStateException("shop.audit.key는 32바이트여야 합니다 (지금 " + k.length + ")");
        this.key = new SecretKeySpec(k, "HmacSHA256");
    }

    /** 칸마다 '글자 수:값;' 을 이어 붙임 → 칸 경계를 옮겨 같은 글자를 만드는 속임수가 안 통함. NULL('-;')과 빈 글자('0:;')도 구분 */
    String seal(long sealNo, String prevSeal, AuditMapper.LogRow r) {
        StringBuilder s = new StringBuilder("audit-seal-v1;").append(sealNo).append(';').append(prevSeal).append(';');
        for (String v : r.values()) {
            if (v == null) s.append("-;");
            else s.append(v.length()).append(':').append(v).append(';');
        }
        try {
            Mac mac = Mac.getInstance("HmacSHA256");
            mac.init(key);
            return HexFormat.of().formatHex(mac.doFinal(s.toString().getBytes(StandardCharsets.UTF_8)));
        } catch (GeneralSecurityException e) {
            throw new IllegalStateException(e);
        }
    }

    /** kind: 기록바뀜 · 기록지워짐 · 봉인지워짐 · 이어짐끊김 · 끝잘림 */
    public record Problem(String kind, long sealNo, Long adminLogId) {
    }

    /** 봉인을 번호 순서로 하나씩 넣으면 어긋난 곳을 모음 */
    final class Walker {
        static final int KEEP = 20;
        private long lastNo = 0;
        private String lastSeal = FIRST;
        private long count = 0;
        private long problemCount = 0;
        private final List<Problem> problems = new ArrayList<>();

        void next(AuditMapper.SealRow s) {
            count++;
            if (s.sealNo() != lastNo + 1) add(new Problem("봉인지워짐", lastNo + 1, null));
            else if (!s.prevSeal().equals(lastSeal)) add(new Problem("이어짐끊김", s.sealNo(), s.adminLogId()));
            if (s.log() == null || s.log().adminLogId() == null) add(new Problem("기록지워짐", s.sealNo(), s.adminLogId()));
            else if (!seal(s.sealNo(), s.prevSeal(), s.log()).equals(s.seal())) add(new Problem("기록바뀜", s.sealNo(), s.adminLogId()));
            lastNo = s.sealNo();
            lastSeal = s.seal();
        }

        void add(Problem p) {
            problemCount++;
            if (problems.size() < KEEP) problems.add(p);
        }

        long count() {
            return count;
        }

        long problemCount() {
            return problemCount;
        }

        List<Problem> problems() {
            return List.copyOf(problems);
        }
    }

    /** DB 밖에 적어 둔 마지막 봉인(anchor)이 DB에 그대로 있는지. 끝에서부터 기록과 봉인을 같이 지우면 여기서만 드러남 */
    static boolean anchorHolds(AuditAnchor.Point anchor, String sealInDb) {
        return anchor == null || Objects.equals(anchor.seal(), sealInDb);
    }
}

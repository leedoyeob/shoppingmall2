package com.shop.admin.passkey;

import com.shop.common.CipherBinding;
import com.shop.common.FieldCrypto;
import com.webauthn4j.WebAuthnManager;
import com.webauthn4j.converter.AttestedCredentialDataConverter;
import com.webauthn4j.converter.exception.DataConversionException;
import com.webauthn4j.converter.util.ObjectConverter;
import com.webauthn4j.credential.CredentialRecord;
import com.webauthn4j.credential.CredentialRecordImpl;
import com.webauthn4j.data.*;
import com.webauthn4j.data.attestation.authenticator.AttestedCredentialData;
import com.webauthn4j.data.attestation.statement.COSEAlgorithmIdentifier;
import com.webauthn4j.data.client.Origin;
import com.webauthn4j.data.client.challenge.DefaultChallenge;
import com.webauthn4j.server.ServerProperty;
import com.webauthn4j.verifier.exception.VerificationException;
import jakarta.servlet.http.HttpSession;
import lombok.extern.slf4j.Slf4j;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;

import java.io.Serializable;
import java.security.SecureRandom;
import java.time.Duration;
import java.time.Instant;
import java.util.*;
import java.util.stream.Collectors;

/**
 * 패스키 (WebAuthn, 2026-12-24)의 문제 내기·답 확인. 로그인 흐름은 AdminAuthService, 등록 화면은 AdminPasskeyController.
 * 브라우저가 "지금 접속한 주소"를 서명에 넣으므로, 가짜 사이트에서 받은 서명은 여기서 출처가 달라 거절됨 → 인증 앱 6자리와 달리 피싱에 안 뚫림.
 * 본인 확인(지문·얼굴·PIN)까지 한 서명만 받음. 문제(challenge)는 세션에 두고 한 번만 씀 (5분).
 */
@Slf4j
@Component
public class PasskeyService {

    static final int MAX_PER_ADMIN = 5;
    private static final Duration TTL = Duration.ofMinutes(5);
    private static final List<PublicKeyCredentialParameters> ALGS = List.of(
            new PublicKeyCredentialParameters(PublicKeyCredentialType.PUBLIC_KEY, COSEAlgorithmIdentifier.ES256),
            new PublicKeyCredentialParameters(PublicKeyCredentialType.PUBLIC_KEY, COSEAlgorithmIdentifier.RS256));   // Windows Hello는 RS256
    private static final Base64.Encoder B64 = Base64.getUrlEncoder().withoutPadding();

    private final PasskeyMapper mapper;
    private final FieldCrypto crypto;
    private final String rpId;
    private final Set<Origin> origins;
    private final ObjectConverter json = new ObjectConverter();
    private final WebAuthnManager webAuthn = WebAuthnManager.createNonStrictWebAuthnManager(json);   // 기기 제조사 증명은 안 봄 (attestation none)
    private final AttestedCredentialDataConverter keys = new AttestedCredentialDataConverter(json);
    private final SecureRandom random = new SecureRandom();

    public PasskeyService(PasskeyMapper mapper, FieldCrypto crypto, @Value("${shop.admin.passkey.rp-id}") String rpId,
                          @Value("${shop.admin.passkey.origins}") List<String> origins) {
        this.mapper = mapper;
        this.crypto = crypto;
        this.rpId = rpId;
        this.origins = origins.stream().map(Origin::new).collect(Collectors.toUnmodifiableSet());
    }

    /** 무엇을 하려고 낸 문제인지까지 묶음 (로그인용 답을 다시 인증·등록에 못 쓰게) */
    public enum Purpose { LOGIN, STEP_UP, REGISTER }

    record Issued(Purpose purpose, String adminId, byte[] challenge, Instant at) implements Serializable {
    }

    private static final String KEY = "ADMIN_PASSKEY_CHALLENGE";

    public boolean has(String adminId) {
        return mapper.count(adminId) > 0;
    }

    private String issue(HttpSession s, Purpose purpose, String adminId) {
        byte[] c = new byte[32];
        random.nextBytes(c);
        s.setAttribute(KEY, new Issued(purpose, adminId, c, Instant.now()));
        return B64.encodeToString(c);
    }

    /** 꺼내면 바로 지움 → 같은 서명을 두 번 못 씀. 없거나 용도·사람이 다르거나 오래됐으면 null */
    private byte[] take(HttpSession s, Purpose purpose, String adminId) {
        Object o = s.getAttribute(KEY);
        s.removeAttribute(KEY);
        return o instanceof Issued i && i.purpose() == purpose && i.adminId().equals(adminId) && i.at().plus(TTL).isAfter(Instant.now()) ? i.challenge() : null;
    }

    private List<Map<String, Object>> descriptors(String adminId) {
        return mapper.credentialIds(adminId).stream().map(id -> Map.<String, Object>of("type", "public-key", "id", id)).toList();
    }

    /** 브라우저 PublicKeyCredential.parseRequestOptionsFromJSON에 그대로 넣는 모양 */
    public Map<String, Object> requestOptions(HttpSession s, Purpose purpose, String adminId) {
        return Map.of("challenge", issue(s, purpose, adminId), "rpId", rpId, "timeout", TTL.toMillis(), "userVerification", "required",
                "allowCredentials", descriptors(adminId));
    }

    /** 브라우저 PublicKeyCredential.parseCreationOptionsFromJSON에 그대로 넣는 모양 */
    public Map<String, Object> creationOptions(HttpSession s, String adminId, String adminName) {
        return Map.of("challenge", issue(s, Purpose.REGISTER, adminId), "rp", Map.of("id", rpId, "name", "포트폴리오 관리자"),
                "user", Map.of("id", B64.encodeToString(HexFormat.of().parseHex(crypto.codeHash("passkey-user", adminId))), "name", adminId, "displayName", adminName),
                "pubKeyCredParams", ALGS.stream().map(a -> Map.of("type", "public-key", "alg", a.getAlg().getValue())).toList(),
                "timeout", TTL.toMillis(), "attestation", "none", "excludeCredentials", descriptors(adminId),
                "authenticatorSelection", Map.of("userVerification", "required", "residentKey", "preferred"));
    }

    private ServerProperty server(byte[] challenge) {
        return ServerProperty.builder().origins(origins).rpId(rpId).challenge(new DefaultChallenge(challenge)).build();
    }

    /** 새 패스키 저장. 맞지 않으면 false */
    boolean register(HttpSession s, String adminId, String name, String credentialJson) {
        byte[] challenge = take(s, Purpose.REGISTER, adminId);
        if (challenge == null) return false;
        try {
            RegistrationData d = webAuthn.verifyRegistrationResponseJSON(credentialJson, new RegistrationParameters(server(challenge), ALGS, true, true));
            AttestedCredentialData key = d.getAttestationObject().getAuthenticatorData().getAttestedCredentialData();
            String id = B64.encodeToString(key.getCredentialId());
            if (id.length() > 700) return false;
            String enc = crypto.encrypt(B64.encodeToString(keys.convert(key)), CipherBinding.adminPasskey(adminId, id));
            return mapper.insert(adminId, id, enc, d.getAttestationObject().getAuthenticatorData().getSignCount(), name) == 1;
        } catch (DataConversionException | VerificationException e) {
            log.warn("패스키 등록 거절 {}: {}", adminId, e.getClass().getSimpleName());
            return false;
        }
    }

    /** 서명 확인. 문제·출처·주인·본인 확인·서명·횟수가 모두 맞아야 true. 트랜잭션 안에서 부름 */
    public boolean verify(HttpSession s, Purpose purpose, String adminId, String credentialJson) {
        byte[] challenge = take(s, purpose, adminId);
        if (challenge == null || credentialJson == null) return false;
        try {
            AuthenticationData a = webAuthn.parseAuthenticationResponseJSON(credentialJson);
            PasskeyMapper.Row row = mapper.lock(adminId, B64.encodeToString(a.getCredentialId()));
            if (row == null) return false;
            String stored = crypto.decrypt(row.publicKeyEnc(), CipherBinding.adminPasskey(adminId, row.credentialId()));
            if (stored == null) {
                log.error("패스키 공개키가 이 관리자({})의 것이 아님: DB에서 바꿔치기됐을 수 있음", adminId);
                return false;
            }
            AttestedCredentialData key = keys.convert(Base64.getUrlDecoder().decode(stored));
            CredentialRecord record = new CredentialRecordImpl(null, null, null, null, row.signCount(), key, null, null, null, null);
            webAuthn.verify(a, new AuthenticationParameters(server(challenge), record, null, true, true));
            mapper.used(row.passkeyId(), a.getAuthenticatorData().getSignCount());
            return true;
        } catch (DataConversionException | VerificationException | IllegalArgumentException e) {
            log.warn("패스키 거절 {}: {}", adminId, e.getClass().getSimpleName());
            return false;
        }
    }
}

package com.shop.demo;

import com.shop.admin.AdminActor;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.ApplicationArguments;
import org.springframework.boot.ApplicationRunner;
import org.springframework.context.annotation.Profile;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Component;

import java.util.List;
import java.util.Map;

/**
 * 공개 데모(demo 프로필)에서만: 여러 방문자가 같이 쓰는 데모 계정이 늘 로그인되게 지킴.
 * - 시작할 때와 5분마다: 데모 고객·관리자 비밀번호가 데모 값이 아니면 되돌리고, 틀려서 잠긴 것을 풂
 *   (비밀번호 찾기로 바꾸거나 일부러 5번 틀려 잠근 경우. 바꾸기·탈퇴 같은 직접 변경은 DemoGuard가 막음)
 * - 샘플 비밀번호 해시는 자리표시라 처음 켤 때 여기서 진짜 해시를 넣음 (관리자는 DevAdminPasswords도 같은 일을 함)
 */
@Slf4j
@Component
@Profile("demo")
@RequiredArgsConstructor
public class DemoAccounts implements ApplicationRunner {

    /** DemoController가 화면에 보여 주는 관리자 계정 */
    static final List<String> ADMINS = List.of("admin02", "admin01");

    private final JdbcTemplate jdbc;
    private final PasswordEncoder passwordEncoder;
    private final AdminActor actor;

    @Value("${shop.demo.member-login-id:}")
    private String memberLoginId;

    @Value("${shop.demo.member-password:}")
    private String memberPassword;

    @Value("${shop.admin.dev-password:}")
    private String adminPassword;

    @Override
    public void run(ApplicationArguments args) {
        heal();
    }

    @Scheduled(initialDelay = 300_000, fixedDelay = 300_000)
    public void heal() {
        try {
            healMember();
            healAdmins();
        } catch (RuntimeException e) {
            log.warn("데모 계정 점검 실패: {}", e.getMessage());
        }
    }

    private void healMember() {
        if (memberLoginId.isBlank() || memberPassword.isBlank()) return;
        List<Map<String, Object>> rows = jdbc.queryForList(
                "SELECT PASSWORD_HASH, LOGIN_FAIL_COUNT, LOCKED_AT FROM MEMBER WHERE LOGIN_ID = ?", memberLoginId);
        if (rows.isEmpty()) return;
        Map<String, Object> r = rows.getFirst();
        if (!matches((String) r.get("PASSWORD_HASH"), memberPassword)) {
            jdbc.update("UPDATE MEMBER SET PASSWORD_HASH = ? WHERE LOGIN_ID = ?", passwordEncoder.encode(memberPassword), memberLoginId);
            log.info("데모 고객 비밀번호를 데모 값으로: {}", memberLoginId);
        }
        if (r.get("LOCKED_AT") != null || ((Number) r.get("LOGIN_FAIL_COUNT")).intValue() != 0) {
            jdbc.update("UPDATE MEMBER SET LOGIN_FAIL_COUNT = 0, LOCKED_AT = NULL WHERE LOGIN_ID = ?", memberLoginId);
        }
    }

    private void healAdmins() {
        if (adminPassword.isBlank()) return;
        for (String id : ADMINS) {
            List<Map<String, Object>> rows = jdbc.queryForList(
                    "SELECT PASSWORD_HASH, ADMIN_STATUS, PASSWORD_TEMP_YN, LOGIN_FAIL_COUNT FROM ADMIN WHERE ADMIN_ID = ?", id);
            if (rows.isEmpty()) continue;
            Map<String, Object> r = rows.getFirst();
            // 관리자 표는 누가 고쳤는지(@admin_id)가 있어야 바뀜 (TRG_ADM_ROW) → SYSTEM 계정으로, 관리자기록에도 남음
            actor.run("SYSTEM", "127.0.0.1", () -> {
                if (!matches((String) r.get("PASSWORD_HASH"), adminPassword) || "Y".equals(r.get("PASSWORD_TEMP_YN"))) {
                    jdbc.update("UPDATE ADMIN SET PASSWORD_HASH = ?, PASSWORD_TEMP_YN = 'N', UPDATED_BY = 'SYSTEM' WHERE ADMIN_ID = ?",
                            passwordEncoder.encode(adminPassword), id);
                    log.info("데모 관리자 비밀번호를 데모 값으로: {}", id);
                }
                if ("잠금".equals(r.get("ADMIN_STATUS")) || ((Number) r.get("LOGIN_FAIL_COUNT")).intValue() != 0) {
                    jdbc.update("UPDATE ADMIN SET ADMIN_STATUS = CASE WHEN ADMIN_STATUS = '잠금' THEN '재직' ELSE ADMIN_STATUS END, LOGIN_FAIL_COUNT = 0, UPDATED_BY = 'SYSTEM' WHERE ADMIN_ID = ?", id);
                }
            });
        }
    }

    private boolean matches(String hash, String raw) {
        if (hash == null || !hash.startsWith("{bcrypt}")) return false;   // 샘플 자리표시 해시
        try {
            return passwordEncoder.matches(raw, hash);
        } catch (IllegalArgumentException e) {
            return false;
        }
    }
}

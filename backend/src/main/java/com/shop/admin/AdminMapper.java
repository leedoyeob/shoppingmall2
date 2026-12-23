package com.shop.admin;

import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Param;

import java.util.List;

/** 관리자 로그인·권한·관리자기록·DB 처리자(@admin_id). SQL은 mapper/admin/AdminMapper.xml */
@Mapper
public interface AdminMapper {

    AdminLoginRow lockForLogin(@Param("adminId") String adminId);

    record AdminLoginRow(String adminId, String adminName, String passwordHash, String adminStatus, String accountType, int loginFailCount,
                         String passwordTempYn, String otpSecretEnc, java.time.LocalDateTime otpEnabledAt, Long otpLastStep, String recoveryCodeHash) {
    }

    int setLoginFail(@Param("adminId") String adminId, @Param("count") int count);

    /** 상태를 잠금으로 (DB가 처리자 @admin_id를 요구 → 부르기 전에 setActor('SYSTEM')) */
    int lockAccount(@Param("adminId") String adminId);

    int loginOk(@Param("adminId") String adminId);

    List<MenuRow> findMenus(@Param("adminId") String adminId);

    record MenuRow(String menu, String accessLevel) {
    }

    int insertLog(@Param("adminId") String adminId, @Param("type") String type, @Param("menu") String menu,
                  @Param("targetType") String targetType, @Param("targetKey") String targetKey, @Param("rowCount") Integer rowCount,
                  @Param("ip") String ip);

    /** 이 연결에서 DB 트리거가 볼 처리자·접속 IP (같은 트랜잭션 안에서만, 끝나면 clearActor) */
    int setActor(@Param("adminId") String adminId, @Param("ip") String ip);

    int clearActor();

    /** 같은 트랜잭션에서 DB 트리거가 남기는 권한·상태 변경 기록의 이유 */
    int setReason(@Param("reason") String reason);

    List<String> findHumanAdminsWithoutHash();

    int setPasswordHash(@Param("adminId") String adminId, @Param("hash") String hash);

    // ── 2차 인증·비밀번호 (2026-12-17)

    int saveOtp(@Param("adminId") String adminId, @Param("secretEnc") String secretEnc, @Param("step") long step);

    int setOtpStep(@Param("adminId") String adminId, @Param("step") long step);

    /** 복구 코드 (2026-12-23): 새로 만들면 예전 것은 못 씀 */
    int saveRecoveryCode(@Param("adminId") String adminId, @Param("hash") String hash);

    java.time.LocalDateTime recoveryCodeAt(@Param("adminId") String adminId);

    /** 복구 코드를 씀: 인증 앱 등록과 그 코드를 같이 지움 → 바로 새 인증 앱 등록 */
    int useRecoveryCode(@Param("adminId") String adminId);

    int changeOwnPassword(@Param("adminId") String adminId, @Param("hash") String hash);

    /** 다른 관리자를 다룬 기록 (대상관리자ID·바뀌기 전후 값·이유까지) */
    int insertTargetLog(@Param("adminId") String adminId, @Param("type") String type, @Param("menu") String menu,
                        @Param("targetAdminId") String targetAdminId, @Param("targetType") String targetType, @Param("targetKey") String targetKey,
                        @Param("oldValue") String oldValue, @Param("newValue") String newValue, @Param("reason") String reason, @Param("ip") String ip);

    SessionState sessionState(@Param("adminId") String adminId);

    /** menus = "메뉴=권한수준,…" (메뉴 이름 순) */
    record SessionState(String adminStatus, String passwordHash, java.time.LocalDateTime otpEnabledAt, String passwordTempYn, String menus) {
    }

    // ── 낯선 곳 로그인 (2026-12-22): 최근 90일 성공 로그인 IP와 대역이 다르면 작업 기록에 '낯선IP'로 남김

    /** 이 관리자가 최근 days일 안에 로그인에 성공한 IP들 (재인증 기록은 뺌) */
    java.util.List<String> recentLoginIps(@Param("adminId") String adminId, @Param("days") int days);

    record NewPlaceLogin(long adminLogId, java.time.LocalDateTime occurredAt, String adminId, String adminName, String accessIp) {
    }

    /** 최근 hours시간 안 낯선 곳 로그인 (adminId가 있으면 그 사람 것만) */
    java.util.List<NewPlaceLogin> newPlaceLogins(@Param("adminId") String adminId, @Param("hours") int hours);
}

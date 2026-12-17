package com.shop.admin.account;

import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Param;

import java.time.LocalDate;
import java.time.LocalDateTime;
import java.util.List;

/** 관리자 계정·권한·작업 기록. SQL은 mapper/admin/AdminAccountMapper.xml */
@Mapper
public interface AdminAccountMapper {

    /** menus = "메뉴=권한수준,…", stale = 재직인데 90일 넘게 로그인 안 함 (계정 정리 대상) */
    record Row(String adminId, String adminName, String adminPhone, String adminStatus, int loginFailCount, LocalDateTime lastLoginAt,
               LocalDateTime retiredAt, LocalDateTime otpEnabledAt, String passwordTempYn, LocalDateTime createdAt, String createdBy,
               String menus, boolean stale) {
    }

    List<Row> list();

    Row lock(@Param("adminId") String adminId);

    int exists(@Param("adminId") String adminId);

    int insert(@Param("adminId") String adminId, @Param("name") String name, @Param("phone") String phone, @Param("hash") String hash, @Param("by") String by);

    int updateProfile(@Param("adminId") String adminId, @Param("name") String name, @Param("phone") String phone, @Param("by") String by);

    int setStatus(@Param("adminId") String adminId, @Param("status") String status, @Param("by") String by);

    int resetPassword(@Param("adminId") String adminId, @Param("hash") String hash, @Param("by") String by);

    int resetOtp(@Param("adminId") String adminId, @Param("by") String by);

    int insertMenu(@Param("adminId") String adminId, @Param("menu") String menu, @Param("level") String level);

    int updateMenu(@Param("adminId") String adminId, @Param("menu") String menu, @Param("level") String level);

    int deleteMenu(@Param("adminId") String adminId, @Param("menu") String menu);

    int countOtherManagers(@Param("adminId") String adminId);

    record LogFilter(String adminId, String targetAdminId, String type, String menu, LocalDate from, LocalDate to, String q) {
    }

    record LogRow(long adminLogId, LocalDateTime occurredAt, String adminId, String adminName, String logType, String menu,
                  String targetAdminId, String targetType, String targetKey, Integer rowCount, String oldValue, String newValue,
                  String reason, String accessIp) {
    }

    List<LogRow> logs(@Param("f") LogFilter f, @Param("offset") int offset, @Param("size") int size);

    int countLogs(@Param("f") LogFilter f);
}

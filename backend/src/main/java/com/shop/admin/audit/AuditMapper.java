package com.shop.admin.audit;

import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Param;

import java.util.Arrays;
import java.util.List;

/** 관리자기록 봉인 (ADMIN_LOG_SEAL). SQL은 mapper/admin/AuditMapper.xml */
@Mapper
public interface AuditMapper {

    /** 관리자기록 한 줄의 모든 칸을 글자로 (봉인 계산용). 칸을 늘리면 봉인 방식도 새 판(v2)으로 올려야 함 */
    record LogRow(String adminLogId, String adminId, String logType, String menu, String targetAdminId, String targetType, String targetKey,
                  String rowCount, String oldValue, String newValue, String reason, String accessIp, String occurredAt, String createdBy, String createdAt) {
        List<String> values() {
            return Arrays.asList(adminLogId, adminId, logType, menu, targetAdminId, targetType, targetKey, rowCount, oldValue, newValue, reason,
                    accessIp, occurredAt, createdBy, createdAt);
        }
    }

    record SealRow(long sealNo, long adminLogId, String prevSeal, String seal, LogRow log) {
    }

    record NewSeal(long sealNo, long adminLogId, String prevSeal, String seal) {
    }

    /** 마지막 봉인. 서버가 여러 대여도 한 대씩 잇게 잠금 */
    AuditAnchor.Point lockLast();

    String sealAt(@Param("sealNo") long sealNo);

    /** 아직 봉인 안 된 기록 (번호 순) */
    List<LogRow> unsealed(@Param("limit") int limit);

    int insertSeals(@Param("rows") List<NewSeal> rows);

    /** 봉인 afterNo 다음부터 limit개 + 그 기록 (기록이 지워졌으면 log의 칸이 모두 NULL) */
    List<SealRow> page(@Param("afterNo") long afterNo, @Param("limit") int limit);

    /** 1분이 지났는데 봉인 안 된 기록 수 (봉인 작업이 멈춤) */
    long lateUnsealed();
}

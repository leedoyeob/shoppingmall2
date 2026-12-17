-- ============================================================================
-- 통계갱신이력 (STATS_REFRESH_LOG) · 관리통계 영역
--   통계를 다시 계산한 한 번 (실패하거나 멈췄는지 관리자가 알 수 있게)
-- 칸 설명은 각 칸 COMMENT (이름 · 왜 있는지), 규칙은 CHECK·UNIQUE·FK와 아래 트리거. 원본: mmd/관리통계.mmd
-- ============================================================================
SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs;
SET FOREIGN_KEY_CHECKS = 0;
SET SESSION sql_mode = CONCAT(@@SESSION.sql_mode, ',PIPES_AS_CONCAT');

DROP TABLE IF EXISTS `STATS_REFRESH_LOG`;
CREATE TABLE `STATS_REFRESH_LOG` (
  `REFRESH_LOG_ID` bigint NOT NULL COMMENT '통계갱신기록ID · 통계를 다시 계산한 한 번 (실패하거나 멈췄는지 관리자가 알 수 있게)',
  `JOB_NAME` varchar(100) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '작업이름 · 매시간 자동 작업인지 사람이 직접 돌렸는지',
  `MVIEW_NAME` varchar(128) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '대상 · 무엇을 다시 계산했는지 (지금은 통계 12개 전체를 한 번에)',
  `STARTED_AT` datetime NOT NULL COMMENT '시작일시 · 시작한 때',
  `ENDED_AT` datetime DEFAULT NULL COMMENT '끝일시 · 끝난 때',
  `RUN_STATUS` varchar(20) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '실행상태 · 도는 중·성공·실패',
  `ERROR_CODE` varchar(100) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '오류코드 · 실패했다면 오류 번호',
  `ERROR_MESSAGE` varchar(2000) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '오류내용 · 실패 이유 요약',
  `ROW_COUNT` bigint DEFAULT NULL COMMENT '계산한행수 · 성공했을 때 만든 통계 행 수',
  `DATA_AS_OF` datetime DEFAULT NULL COMMENT '데이터기준일시 · 이 시각까지의 주문·결제로 계산했다는 뜻',
  `CREATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '만든일시 · 이 행을 언제 만들었는지',
  PRIMARY KEY (`REFRESH_LOG_ID`),
  KEY `IX_SRL_STARTED` (`STARTED_AT`),
  CONSTRAINT `CK_SRL_ASOF` CHECK (((`RUN_STATUS` <> _utf8mb4'성공') or (`DATA_AS_OF` is not null))),
  CONSTRAINT `CK_SRL_END` CHECK ((((`RUN_STATUS` = _utf8mb4'실행중') and (`ENDED_AT` is null)) or ((`RUN_STATUS` <> _utf8mb4'실행중') and (`ENDED_AT` is not null)))),
  CONSTRAINT `CK_SRL_ERROR` CHECK (((`RUN_STATUS` <> _utf8mb4'실패') or (`ERROR_CODE` is not null))),
  CONSTRAINT `CK_SRL_STATUS` CHECK ((`RUN_STATUS` in (_utf8mb4'실행중',_utf8mb4'성공',_utf8mb4'실패')))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_as_cs COMMENT='통계갱신이력';

-- 트리거 1개
DELIMITER //
DROP TRIGGER IF EXISTS `TRG_SRL_GUARD`//
CREATE TRIGGER `TRG_SRL_GUARD` BEFORE UPDATE ON `STATS_REFRESH_LOG` FOR EACH ROW main: BEGIN
    
    
    IF OLD.RUN_STATUS <> '실행중' OR NEW.RUN_STATUS = '실행중'
       OR NEW.REFRESH_LOG_ID <> OLD.REFRESH_LOG_ID OR NEW.JOB_NAME <> OLD.JOB_NAME
       OR NEW.MVIEW_NAME <> OLD.MVIEW_NAME OR NEW.STARTED_AT <> OLD.STARTED_AT THEN
        SET @err_msg = IFNULL(SUBSTRING('-20610 ' || ('TRG_SRL_GUARD 갱신 이력은 실행중 → 성공·실패로 한 번만 바꿈 (실행 정보는 그대로)'), 1, 128), '-20610 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;

END//

DELIMITER ;
SET FOREIGN_KEY_CHECKS = 1;

-- ============================================================================
-- 기록봉인 (ADMIN_LOG_SEAL) · 관리통계 영역
--   관리자기록 한 줄의 봉인
-- 가리키는 표 (FK):
--   ADMIN_LOG_ID → 관리자기록(ADMIN_LOG).ADMIN_LOG_ID   [FK_ALS_LOG]
-- 칸 설명은 각 칸 COMMENT (이름 · 왜 있는지), 규칙은 CHECK·UNIQUE·FK와 아래 트리거. 원본: mmd/관리통계.mmd
-- ============================================================================
SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs;
SET FOREIGN_KEY_CHECKS = 0;
SET SESSION sql_mode = CONCAT(@@SESSION.sql_mode, ',PIPES_AS_CONCAT');

DROP TABLE IF EXISTS `ADMIN_LOG_SEAL`;
CREATE TABLE `ADMIN_LOG_SEAL` (
  `SEAL_NO` bigint NOT NULL COMMENT '봉인번호 · 관리자기록 한 줄의 봉인',
  `ADMIN_LOG_ID` bigint NOT NULL COMMENT '관리자기록ID · 봉인한 기록',
  `PREV_SEAL` varchar(64) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '앞봉인값 · 바로 앞 봉인의 값 (앞뒤를 이어 중간을 빼거나 바꾸면 어긋나게)',
  `SEAL` varchar(64) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '봉인값 · 이 기록과 앞 봉인으로 계산한 값 (키가 DB에 없어 DB 관리자도 다시 만들 수 없음)',
  `CREATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '만든사람 · 이 행을 누가 만들었는지 (문제가 생기면 따라가 보려고)',
  `CREATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '만든일시 · 이 행을 언제 만들었는지',
  PRIMARY KEY (`SEAL_NO`),
  UNIQUE KEY `UQ_ALS_LOG` (`ADMIN_LOG_ID`),
  CONSTRAINT `FK_ALS_LOG` FOREIGN KEY (`ADMIN_LOG_ID`) REFERENCES `ADMIN_LOG` (`ADMIN_LOG_ID`),
  CONSTRAINT `CK_ALS_HEX` CHECK ((regexp_like(`PREV_SEAL`,_utf8mb4'^[0-9a-f]{64}$') and regexp_like(`SEAL`,_utf8mb4'^[0-9a-f]{64}$'))),
  CONSTRAINT `CK_ALS_NO` CHECK ((`SEAL_NO` >= 1))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_as_cs COMMENT='기록봉인';

-- 트리거 2개
DELIMITER //
DROP TRIGGER IF EXISTS `TRG_ALS_GUARD_U`//
CREATE TRIGGER `TRG_ALS_GUARD_U` BEFORE UPDATE ON `ADMIN_LOG_SEAL` FOR EACH ROW BEGIN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = '-20202 TRG_ALS_GUARD 기록 봉인은 고치거나 지우지 않음';
END//

DROP TRIGGER IF EXISTS `TRG_ALS_GUARD_D`//
CREATE TRIGGER `TRG_ALS_GUARD_D` BEFORE DELETE ON `ADMIN_LOG_SEAL` FOR EACH ROW BEGIN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = '-20202 TRG_ALS_GUARD 기록 봉인은 고치거나 지우지 않음';
END//

DELIMITER ;
SET FOREIGN_KEY_CHECKS = 1;

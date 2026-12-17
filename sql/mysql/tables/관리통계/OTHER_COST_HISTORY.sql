-- ============================================================================
-- 기타비용이력 (OTHER_COST_HISTORY) · 관리통계 영역
--   비용을 넣거나 고치거나 취소한 한 건
-- 가리키는 표 (FK):
--   CHANGE_ADMIN_ID → 관리자(ADMIN).ADMIN_ID   [FK_COSTH_ADMIN]
--   COST_ID → 기타비용(OTHER_COST).COST_ID   [FK_COSTH_COST]
-- 칸 설명은 각 칸 COMMENT (이름 · 왜 있는지), 규칙은 CHECK·UNIQUE·FK와 아래 트리거. 원본: mmd/관리통계.mmd
-- ============================================================================
SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs;
SET FOREIGN_KEY_CHECKS = 0;
SET SESSION sql_mode = CONCAT(@@SESSION.sql_mode, ',PIPES_AS_CONCAT');

DROP TABLE IF EXISTS `OTHER_COST_HISTORY`;
CREATE TABLE `OTHER_COST_HISTORY` (
  `COST_HISTORY_ID` bigint NOT NULL COMMENT '기타비용기록ID · 비용을 넣거나 고치거나 취소한 한 건',
  `COST_ID` bigint NOT NULL COMMENT '기타비용ID · 바뀐 비용',
  `CHANGE_TYPE` varchar(10) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '바꾼종류 · 등록·수정·취소',
  `BEFORE_COST_DATE` datetime DEFAULT NULL COMMENT '바뀌기전비용일 · 바뀌기 전 날짜',
  `BEFORE_COST_TYPE` varchar(20) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '바뀌기전비용종류 · 바뀌기 전 종류',
  `BEFORE_AMOUNT` bigint DEFAULT NULL COMMENT '바뀌기전금액 · 바뀌기 전 금액',
  `BEFORE_MEMO` varchar(200) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '바뀌기전내용 · 바뀌기 전 내용',
  `AFTER_COST_DATE` datetime DEFAULT NULL COMMENT '바뀐후비용일 · 바뀐 뒤 날짜',
  `AFTER_COST_TYPE` varchar(20) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '바뀐후비용종류 · 바뀐 뒤 종류',
  `AFTER_AMOUNT` bigint DEFAULT NULL COMMENT '바뀐후금액 · 바뀐 뒤 금액',
  `AFTER_MEMO` varchar(200) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '바뀐후내용 · 바뀐 뒤 내용',
  `CHANGE_ADMIN_ID` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '바꾼관리자ID · 바꾼 관리자',
  `CHANGE_REASON` varchar(500) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '바꾼이유 · 왜 고치거나 취소했는지',
  `CHANGED_AT` datetime NOT NULL COMMENT '바뀐일시 · 언제 바뀌었는지',
  `CREATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '만든사람 · 이 행을 누가 만들었는지 (문제가 생기면 따라가 보려고)',
  `CREATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '만든일시 · 이 행을 언제 만들었는지',
  PRIMARY KEY (`COST_HISTORY_ID`),
  KEY `IX_COSTH_COST` (`COST_ID`,`CHANGED_AT`),
  KEY `IX_COSTH_ADMIN` (`CHANGE_ADMIN_ID`),
  CONSTRAINT `FK_COSTH_ADMIN` FOREIGN KEY (`CHANGE_ADMIN_ID`) REFERENCES `ADMIN` (`ADMIN_ID`),
  CONSTRAINT `FK_COSTH_COST` FOREIGN KEY (`COST_ID`) REFERENCES `OTHER_COST` (`COST_ID`),
  CONSTRAINT `CK_COSTH_REASON` CHECK (((`CHANGE_TYPE` = _utf8mb4'등록') or (`CHANGE_REASON` is not null))),
  CONSTRAINT `CK_COSTH_TYPE` CHECK ((`CHANGE_TYPE` in (_utf8mb4'등록',_utf8mb4'수정',_utf8mb4'취소'))),
  CONSTRAINT `CK_COSTH_VALUES` CHECK ((((`CHANGE_TYPE` = _utf8mb4'등록') and (`BEFORE_COST_DATE` is null) and (`BEFORE_COST_TYPE` is null) and (`BEFORE_AMOUNT` is null) and (`BEFORE_MEMO` is null) and (`AFTER_COST_DATE` is not null) and (`AFTER_COST_TYPE` is not null) and (`AFTER_AMOUNT` is not null)) or ((`CHANGE_TYPE` = _utf8mb4'수정') and (`BEFORE_COST_DATE` is not null) and (`BEFORE_COST_TYPE` is not null) and (`BEFORE_AMOUNT` is not null) and (`AFTER_COST_DATE` is not null) and (`AFTER_COST_TYPE` is not null) and (`AFTER_AMOUNT` is not null)) or ((`CHANGE_TYPE` = _utf8mb4'취소') and (`BEFORE_COST_DATE` is not null) and (`BEFORE_COST_TYPE` is not null) and (`BEFORE_AMOUNT` is not null) and (`AFTER_COST_DATE` is null) and (`AFTER_COST_TYPE` is null) and (`AFTER_AMOUNT` is null) and (`AFTER_MEMO` is null))))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_as_cs COMMENT='기타비용이력';

-- 트리거 2개
DELIMITER //
DROP TRIGGER IF EXISTS `TRG_COSTH_GUARD_U`//
CREATE TRIGGER `TRG_COSTH_GUARD_U` BEFORE UPDATE ON `OTHER_COST_HISTORY` FOR EACH ROW main: BEGIN
    
    
    SET @err_msg = IFNULL(SUBSTRING('-20601 ' || ('TRG_COSTH_GUARD 이력 수정 금지: 기타비용이력은 고치거나 지우지 않음'), 1, 128), '-20601 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;

END//

DROP TRIGGER IF EXISTS `TRG_COSTH_GUARD_D`//
CREATE TRIGGER `TRG_COSTH_GUARD_D` BEFORE DELETE ON `OTHER_COST_HISTORY` FOR EACH ROW main: BEGIN
    
    
    SET @err_msg = IFNULL(SUBSTRING('-20601 ' || ('TRG_COSTH_GUARD 이력 수정 금지: 기타비용이력은 고치거나 지우지 않음'), 1, 128), '-20601 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;

END//

DELIMITER ;
SET FOREIGN_KEY_CHECKS = 1;

-- ============================================================================
-- 기타비용 (OTHER_COST) · 관리통계 영역
--   택배비·광고비처럼 상품 원가 말고 든 돈 한 건
-- 가리키는 표 (FK):
--   ADMIN_ID → 관리자(ADMIN).ADMIN_ID   [FK_COST_ADMIN]
--   CANCEL_ADMIN_ID → 관리자(ADMIN).ADMIN_ID   [FK_COST_CANCEL_ADMIN]
-- 이 표를 가리키는 표:
--   기타비용이력(OTHER_COST_HISTORY).COST_ID → COST_ID   [FK_COSTH_COST]
-- 칸 설명은 각 칸 COMMENT (이름 · 왜 있는지), 규칙은 CHECK·UNIQUE·FK와 아래 트리거. 원본: mmd/관리통계.mmd
-- ============================================================================
SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs;
SET FOREIGN_KEY_CHECKS = 0;
SET SESSION sql_mode = CONCAT(@@SESSION.sql_mode, ',PIPES_AS_CONCAT');

DROP TABLE IF EXISTS `OTHER_COST`;
CREATE TABLE `OTHER_COST` (
  `COST_ID` bigint NOT NULL COMMENT '기타비용ID · 택배비·광고비처럼 상품 원가 말고 든 돈 한 건',
  `COST_DATE` datetime NOT NULL COMMENT '비용일 · 비용이 생긴 날 (이날 이익에서 뺌)',
  `COST_TYPE` varchar(20) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '비용종류 · 택배운임·포장재·광고비·인건비·임대료·기타 (결제 수수료는 자동으로 계산해서 여기 넣지 않음)',
  `AMOUNT` bigint NOT NULL COMMENT '금액 · 든 돈',
  `MEMO` varchar(200) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '내용 · 무슨 비용인지 적은 글',
  `ADMIN_ID` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '입력관리자ID · 처음 넣은 관리자 (비용관리 권한이 있어야 넣을 수 있음)',
  `COST_STATUS` varchar(10) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '비용상태 · 정상인지 취소됐는지 (취소된 비용은 이익 계산에서 뺌)',
  `CANCELED_AT` datetime DEFAULT NULL COMMENT '취소일시 · 취소한 때',
  `CANCEL_ADMIN_ID` varchar(50) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '취소관리자ID · 취소한 관리자',
  `CANCEL_REASON` varchar(500) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '취소이유 · 왜 취소했는지',
  `CREATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '만든사람 · 이 행을 누가 만들었는지 (문제가 생기면 따라가 보려고)',
  `CREATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '만든일시 · 이 행을 언제 만들었는지',
  `UPDATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '고친사람 · 이 행을 마지막으로 누가 고쳤는지',
  `UPDATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '고친일시 · 이 행을 마지막으로 언제 고쳤는지',
  PRIMARY KEY (`COST_ID`),
  KEY `IX_COST_DATE` (`COST_DATE`),
  KEY `IX_COST_CANCEL_ADMIN` (`CANCEL_ADMIN_ID`),
  KEY `FK_COST_ADMIN` (`ADMIN_ID`),
  CONSTRAINT `FK_COST_ADMIN` FOREIGN KEY (`ADMIN_ID`) REFERENCES `ADMIN` (`ADMIN_ID`),
  CONSTRAINT `FK_COST_CANCEL_ADMIN` FOREIGN KEY (`CANCEL_ADMIN_ID`) REFERENCES `ADMIN` (`ADMIN_ID`),
  CONSTRAINT `CK_COST_AMOUNT` CHECK ((`AMOUNT` >= 1)),
  CONSTRAINT `CK_COST_CANCEL` CHECK ((((`COST_STATUS` = _utf8mb4'정상') and (`CANCELED_AT` is null) and (`CANCEL_ADMIN_ID` is null) and (`CANCEL_REASON` is null)) or ((`COST_STATUS` = _utf8mb4'취소') and (`CANCELED_AT` is not null) and (`CANCEL_ADMIN_ID` is not null) and (`CANCEL_REASON` is not null)))),
  CONSTRAINT `CK_COST_STATUS` CHECK ((`COST_STATUS` in (_utf8mb4'정상',_utf8mb4'취소'))),
  CONSTRAINT `CK_COST_TYPE` CHECK ((`COST_TYPE` in (_utf8mb4'택배운임',_utf8mb4'포장재',_utf8mb4'광고비',_utf8mb4'인건비',_utf8mb4'임대료',_utf8mb4'기타')))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_as_cs COMMENT='기타비용';

-- 트리거 5개
DELIMITER //
DROP TRIGGER IF EXISTS `TRG_COST_GUARD_I`//
CREATE TRIGGER `TRG_COST_GUARD_I` BEFORE INSERT ON `OTHER_COST` FOR EACH ROW main: BEGIN
    
    
    IF 0 THEN
        SET @err_msg = IFNULL(SUBSTRING('-20608 ' || ('TRG_COST_GUARD 삭제 금지: 기타비용은 지우지 않음 (PR_COST_CANCEL로 취소)'), 1, 128), '-20608 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    IF (IFNULL(@g_cost_in_call, 0) = 0) THEN
        SET @err_msg = IFNULL(SUBSTRING('-20609 ' || ('TRG_COST_GUARD 직접 변경 금지: PR_COST_ADD / UPDATE_COST / CANCEL_COST로만'), 1, 128), '-20609 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    IF 0 AND NULL = '취소' THEN
        SET @err_msg = IFNULL(SUBSTRING('-20604 ' || ('TRG_COST_GUARD 취소된 비용은 고치지 않음 (새로 등록)'), 1, 128), '-20604 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;

END//

DROP TRIGGER IF EXISTS `TRG_COST_ADMIN_I`//
CREATE TRIGGER `TRG_COST_ADMIN_I` BEFORE INSERT ON `OTHER_COST` FOR EACH ROW main: BEGIN
    
     CALL PR_CHECK_ACTIVE_ADMIN(NEW.ADMIN_ID, 'TRG_COST_ADMIN 기타비용 입력관리자'); 
END//

DROP TRIGGER IF EXISTS `TRG_COST_GUARD_U`//
CREATE TRIGGER `TRG_COST_GUARD_U` BEFORE UPDATE ON `OTHER_COST` FOR EACH ROW main: BEGIN
    
    
    IF 0 THEN
        SET @err_msg = IFNULL(SUBSTRING('-20608 ' || ('TRG_COST_GUARD 삭제 금지: 기타비용은 지우지 않음 (PR_COST_CANCEL로 취소)'), 1, 128), '-20608 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    IF (IFNULL(@g_cost_in_call, 0) = 0) THEN
        SET @err_msg = IFNULL(SUBSTRING('-20609 ' || ('TRG_COST_GUARD 직접 변경 금지: PR_COST_ADD / UPDATE_COST / CANCEL_COST로만'), 1, 128), '-20609 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    IF 1 AND OLD.COST_STATUS = '취소' THEN
        SET @err_msg = IFNULL(SUBSTRING('-20604 ' || ('TRG_COST_GUARD 취소된 비용은 고치지 않음 (새로 등록)'), 1, 128), '-20604 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;

END//

DROP TRIGGER IF EXISTS `TRG_COST_ADMIN_U`//
CREATE TRIGGER `TRG_COST_ADMIN_U` BEFORE UPDATE ON `OTHER_COST` FOR EACH ROW main: BEGIN
    
    IF (NOT (NEW.ADMIN_ID <=> OLD.ADMIN_ID)) THEN
 CALL PR_CHECK_ACTIVE_ADMIN(NEW.ADMIN_ID, 'TRG_COST_ADMIN 기타비용 입력관리자'); 
    END IF;
END//

DROP TRIGGER IF EXISTS `TRG_COST_GUARD_D`//
CREATE TRIGGER `TRG_COST_GUARD_D` BEFORE DELETE ON `OTHER_COST` FOR EACH ROW main: BEGIN
    
    
    IF 1 THEN
        SET @err_msg = IFNULL(SUBSTRING('-20608 ' || ('TRG_COST_GUARD 삭제 금지: 기타비용은 지우지 않음 (PR_COST_CANCEL로 취소)'), 1, 128), '-20608 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    IF (IFNULL(@g_cost_in_call, 0) = 0) THEN
        SET @err_msg = IFNULL(SUBSTRING('-20609 ' || ('TRG_COST_GUARD 직접 변경 금지: PR_COST_ADD / UPDATE_COST / CANCEL_COST로만'), 1, 128), '-20609 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    IF 0 AND OLD.COST_STATUS = '취소' THEN
        SET @err_msg = IFNULL(SUBSTRING('-20604 ' || ('TRG_COST_GUARD 취소된 비용은 고치지 않음 (새로 등록)'), 1, 128), '-20604 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;

END//

DELIMITER ;
SET FOREIGN_KEY_CHECKS = 1;

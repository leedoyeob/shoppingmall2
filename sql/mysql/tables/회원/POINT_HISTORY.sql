-- ============================================================================
-- 적립금내역 (POINT_HISTORY) · 회원 영역
--   적립금이 늘거나 줄어든 한 건 (잔액이 왜 이만큼인지 설명하려고)
-- 가리키는 표 (FK):
--   MEMBER_ID → 회원(MEMBER).MEMBER_ID   [FKM_POINT_MEMBER]
--   ORDER_NO → 주문(ORDERS).ORDER_NO   [FKX_POINT_ORDER]
-- 이 표를 가리키는 표:
--   적립금사용상세(POINT_USE_DETAIL).SOURCE_POINT_HISTORY_ID → POINT_HISTORY_ID   [FKM_PUSE_SOURCE]
--   적립금사용상세(POINT_USE_DETAIL).USE_POINT_HISTORY_ID → POINT_HISTORY_ID   [FKM_PUSE_USE]
-- 칸 설명은 각 칸 COMMENT (이름 · 왜 있는지), 규칙은 CHECK·UNIQUE·FK와 아래 트리거. 원본: mmd/회원.mmd
-- ============================================================================
SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs;
SET FOREIGN_KEY_CHECKS = 0;
SET SESSION sql_mode = CONCAT(@@SESSION.sql_mode, ',PIPES_AS_CONCAT');

DROP TABLE IF EXISTS `POINT_HISTORY`;
CREATE TABLE `POINT_HISTORY` (
  `POINT_HISTORY_ID` bigint NOT NULL AUTO_INCREMENT COMMENT '적립금기록ID · 적립금이 늘거나 줄어든 한 건 (잔액이 왜 이만큼인지 설명하려고)',
  `MEMBER_ID` bigint NOT NULL COMMENT '회원ID · 누구의 적립금인지',
  `ORDER_NO` varchar(20) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '주문번호 · 주문 때문에 생긴 변동이면 그 주문',
  `POINT_TYPE` varchar(10) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '변동종류 · 적립예정·적립·사용·소멸·되돌림',
  `POINT_AMOUNT` bigint NOT NULL COMMENT '변동금액 · 늘면 +, 줄면 −',
  `BALANCE_AFTER` bigint NOT NULL COMMENT '변동후잔액 · 이 건 뒤의 잔액 (지금까지 합계와 맞아야 함)',
  `REASON` varchar(100) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '이유 · 구매 적립·후기 적립·이벤트 등',
  `OCCURRED_AT` datetime NOT NULL COMMENT '일어난일시 · 언제',
  `PAY_SCHEDULED_DATE` datetime DEFAULT NULL COMMENT '지급예정일 · 적립예정이면 실제로 줄 날',
  `EXPIRE_DATE` datetime DEFAULT NULL COMMENT '만료일 · 적립된 돈이 사라지는 날 (오래된 것부터 쓰고 지나면 소멸)',
  `CREATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '만든사람 · 이 행을 누가 만들었는지 (문제가 생기면 따라가 보려고)',
  `CREATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '만든일시 · 이 행을 언제 만들었는지',
  `UPDATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '고친사람 · 이 행을 마지막으로 누가 고쳤는지',
  `UPDATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '고친일시 · 이 행을 마지막으로 언제 고쳤는지',
  PRIMARY KEY (`POINT_HISTORY_ID`),
  KEY `FKM_POINT_MEMBER` (`MEMBER_ID`),
  KEY `FKX_POINT_ORDER` (`ORDER_NO`),
  CONSTRAINT `FKM_POINT_MEMBER` FOREIGN KEY (`MEMBER_ID`) REFERENCES `MEMBER` (`MEMBER_ID`),
  CONSTRAINT `FKX_POINT_ORDER` FOREIGN KEY (`ORDER_NO`) REFERENCES `ORDERS` (`ORDER_NO`),
  CONSTRAINT `CK_POINT_BAL` CHECK ((`BALANCE_AFTER` >= 0)),
  CONSTRAINT `CK_POINT_EXPIRE` CHECK (((`EXPIRE_DATE` is null) or (`POINT_TYPE` in (_utf8mb4'적립',_utf8mb4'복원')))),
  CONSTRAINT `CK_POINT_SCHED` CHECK ((((`POINT_TYPE` = _utf8mb4'적립예정') and (`PAY_SCHEDULED_DATE` is not null)) or ((`POINT_TYPE` <> _utf8mb4'적립예정') and (`PAY_SCHEDULED_DATE` is null)))),
  CONSTRAINT `CK_POINT_SIGN` CHECK ((((`POINT_TYPE` in (_utf8mb4'적립예정',_utf8mb4'적립',_utf8mb4'복원')) and (`POINT_AMOUNT` > 0)) or ((`POINT_TYPE` in (_utf8mb4'사용',_utf8mb4'소멸')) and (`POINT_AMOUNT` < 0)))),
  CONSTRAINT `CK_POINT_TYPE` CHECK ((`POINT_TYPE` in (_utf8mb4'적립예정',_utf8mb4'적립',_utf8mb4'사용',_utf8mb4'소멸',_utf8mb4'복원')))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_as_cs COMMENT='적립금내역';

-- 트리거 4개
DELIMITER //
DROP TRIGGER IF EXISTS `TRG_POINT_BALANCE`//
CREATE TRIGGER `TRG_POINT_BALANCE` BEFORE INSERT ON `POINT_HISTORY` FOR EACH ROW main: BEGIN
    DECLARE v_lock DECIMAL(20,4);
    DECLARE v_sum DECIMAL(20,4);
    
    IF IFNULL(@load_mode, 0) = 1 THEN LEAVE main; END IF;
    SELECT MEMBER_ID INTO v_lock FROM MEMBER WHERE MEMBER_ID = NEW.MEMBER_ID FOR UPDATE;
    SELECT IFNULL(SUM(POINT_AMOUNT), 0) INTO v_sum FROM POINT_HISTORY WHERE MEMBER_ID = NEW.MEMBER_ID AND POINT_TYPE <> '적립예정';
    IF NEW.BALANCE_AFTER <> v_sum + CASE WHEN NEW.POINT_TYPE = '적립예정' THEN 0 ELSE NEW.POINT_AMOUNT END THEN
        SET @err_msg = IFNULL(SUBSTRING('-20316 ' || ('TRG_POINT_BALANCE 처리후잔액이 맞지 않음: 지금 잔액 ' || IFNULL(v_sum, '') || ', 이번 ' || IFNULL(NEW.POINT_TYPE, '') || ' ' || IFNULL(NEW.POINT_AMOUNT, '') || ' → '
            || (v_sum + CASE WHEN NEW.POINT_TYPE = '적립예정' THEN 0 ELSE NEW.POINT_AMOUNT END) || '이어야 함 (넣은 값 ' || IFNULL(NEW.BALANCE_AFTER, '') || ')'), 1, 128), '-20316 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;

END//

DROP TRIGGER IF EXISTS `TRG_POINT_TOTAL_SYNC`//
CREATE TRIGGER `TRG_POINT_TOTAL_SYNC` AFTER INSERT ON `POINT_HISTORY` FOR EACH ROW main: BEGIN
    
    DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN GET DIAGNOSTICS CONDITION 1 @err_text = MESSAGE_TEXT; SET @g_point_sync_on = 0; SET @err_text = SUBSTRING(@err_text, 1, 128); RESIGNAL SET MESSAGE_TEXT = @err_text; END;
    
    IF IFNULL(@load_mode, 0) = 1 THEN LEAVE main; END IF;
    SET @g_point_sync_on = 1;
    UPDATE MEMBER SET TOTAL_POINT = NEW.BALANCE_AFTER WHERE MEMBER_ID = NEW.MEMBER_ID;
    SET @g_point_sync_on = 0;
END//

DROP TRIGGER IF EXISTS `TRG_POINT_HISTORY_GUARD_U`//
CREATE TRIGGER `TRG_POINT_HISTORY_GUARD_U` BEFORE UPDATE ON `POINT_HISTORY` FOR EACH ROW main: BEGIN
    
     IF IFNULL(@load_mode, 0) = 0 THEN SET @err_msg = IFNULL(SUBSTRING('-20317 ' || ('TRG_POINT_HISTORY_GUARD 적립금내역은 고치거나 지우지 않음 (정정은 복원·소멸 새 행)'), 1, 128), '-20317 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg; END IF; 
END//

DROP TRIGGER IF EXISTS `TRG_POINT_HISTORY_GUARD_D`//
CREATE TRIGGER `TRG_POINT_HISTORY_GUARD_D` BEFORE DELETE ON `POINT_HISTORY` FOR EACH ROW main: BEGIN
    
     IF IFNULL(@load_mode, 0) = 0 THEN SET @err_msg = IFNULL(SUBSTRING('-20317 ' || ('TRG_POINT_HISTORY_GUARD 적립금내역은 고치거나 지우지 않음 (정정은 복원·소멸 새 행)'), 1, 128), '-20317 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg; END IF; 
END//

DELIMITER ;
SET FOREIGN_KEY_CHECKS = 1;

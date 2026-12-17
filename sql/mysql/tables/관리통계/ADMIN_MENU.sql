-- ============================================================================
-- 관리자메뉴권한 (ADMIN_MENU) · 관리통계 영역
--   권한을 받은 관리자
-- 가리키는 표 (FK):
--   ADMIN_ID → 관리자(ADMIN).ADMIN_ID   [FK_AM_ADMIN]
-- 칸 설명은 각 칸 COMMENT (이름 · 왜 있는지), 규칙은 CHECK·UNIQUE·FK와 아래 트리거. 원본: mmd/관리통계.mmd
-- ============================================================================
SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs;
SET FOREIGN_KEY_CHECKS = 0;
SET SESSION sql_mode = CONCAT(@@SESSION.sql_mode, ',PIPES_AS_CONCAT');

DROP TABLE IF EXISTS `ADMIN_MENU`;
CREATE TABLE `ADMIN_MENU` (
  `ADMIN_ID` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '관리자ID · 권한을 받은 관리자',
  `MENU` varchar(20) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '메뉴 · 주문·결제·배송·상품·회원·알림·통계·손익통계·비용관리·관리자 중 어느 메뉴인지 (메뉴마다 따로 줘서 필요한 만큼만 보게)',
  `ACCESS_LEVEL` varchar(10) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '권한수준 · 보기만 하는지(조회) 바꿀 수도 있는지(처리)',
  `CREATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '만든사람 · 이 행을 누가 만들었는지 (문제가 생기면 따라가 보려고)',
  `CREATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '만든일시 · 이 행을 언제 만들었는지',
  `UPDATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '고친사람 · 이 행을 마지막으로 누가 고쳤는지',
  `UPDATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '고친일시 · 이 행을 마지막으로 언제 고쳤는지',
  PRIMARY KEY (`ADMIN_ID`,`MENU`),
  CONSTRAINT `FK_AM_ADMIN` FOREIGN KEY (`ADMIN_ID`) REFERENCES `ADMIN` (`ADMIN_ID`),
  CONSTRAINT `CK_AM_LEVEL` CHECK ((`ACCESS_LEVEL` in (_utf8mb4'조회',_utf8mb4'처리'))),
  CONSTRAINT `CK_AM_MENU` CHECK ((`MENU` in (_utf8mb4'주문',_utf8mb4'결제',_utf8mb4'배송',_utf8mb4'상품',_utf8mb4'회원',_utf8mb4'알림',_utf8mb4'통계',_utf8mb4'손익통계',_utf8mb4'비용관리',_utf8mb4'관리자')))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_as_cs COMMENT='관리자메뉴권한';

-- 트리거 9개
DELIMITER //
DROP TRIGGER IF EXISTS `TRG_AM_ACTOR_I`//
CREATE TRIGGER `TRG_AM_ACTOR_I` BEFORE INSERT ON `ADMIN_MENU` FOR EACH ROW main: BEGIN
    DECLARE v_actor VARCHAR(50) DEFAULT @admin_id;
    DECLARE v_cnt DECIMAL(20,4);
    
    IF v_actor IS NULL THEN
        SET @err_msg = IFNULL(SUBSTRING('-20202 ' || ('TRG_AM_ACTOR 누가 했는지 모름: @admin_id 지정 없이 권한 변경'), 1, 128), '-20202 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    SELECT COUNT(*) INTO v_cnt FROM ADMIN A
     WHERE A.ADMIN_ID = v_actor AND A.ADMIN_STATUS = '재직'
       AND (A.ACCOUNT_TYPE = '시스템' OR EXISTS (SELECT 1 FROM ADMIN_MENU M WHERE M.ADMIN_ID = A.ADMIN_ID AND M.MENU = '관리자' AND M.ACCESS_LEVEL = '처리'));
    IF v_cnt = 0 THEN
        SET @err_msg = IFNULL(SUBSTRING('-20204 ' || ('TRG_AM_ACTOR 권한 관리 권한 없음: 관리자 메뉴 처리 권한이 있는 재직자(또는 시스템)만'), 1, 128), '-20204 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;

END//

DROP TRIGGER IF EXISTS `TRG_AM_ROW_I`//
CREATE TRIGGER `TRG_AM_ROW_I` BEFORE INSERT ON `ADMIN_MENU` FOR EACH ROW main: BEGIN
    DECLARE v_cnt DECIMAL(20,4);
    
    IF 1 OR 0 THEN
        SELECT COUNT(*) INTO v_cnt FROM ADMIN WHERE ADMIN_ID = NEW.ADMIN_ID AND ACCOUNT_TYPE = '사람' AND ADMIN_STATUS = '재직';
        IF v_cnt = 0 THEN
            SET @err_msg = IFNULL(SUBSTRING('-20203 ' || ('TRG_AM_ROW 받을 수 없는 계정: 재직 중인 사람 계정만 권한을 받음'), 1, 128), '-20203 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
        IF 1 THEN SET NEW.CREATED_BY = @admin_id; END IF;
        SET NEW.UPDATED_BY = @admin_id; SET NEW.UPDATED_AT = NOW();
    END IF;

END//

DROP TRIGGER IF EXISTS `TRG_AM_LOG_I`//
CREATE TRIGGER `TRG_AM_LOG_I` AFTER INSERT ON `ADMIN_MENU` FOR EACH ROW main: BEGIN
    
    
    IF 1 THEN CALL PR_ADMIN_LOG('권한부여', NEW.MENU, NEW.ADMIN_ID, NULL, NEW.ACCESS_LEVEL);
    ELSEIF 0 THEN CALL PR_ADMIN_LOG('권한변경', NEW.MENU, NEW.ADMIN_ID, NULL, NEW.ACCESS_LEVEL);
    ELSE CALL PR_ADMIN_LOG('권한회수', NULL, NULL, NULL, NULL);
    END IF;

END//

DROP TRIGGER IF EXISTS `TRG_AM_ACTOR_U`//
CREATE TRIGGER `TRG_AM_ACTOR_U` BEFORE UPDATE ON `ADMIN_MENU` FOR EACH ROW main: BEGIN
    DECLARE v_actor VARCHAR(50) DEFAULT @admin_id;
    DECLARE v_cnt DECIMAL(20,4);
    
    IF v_actor IS NULL THEN
        SET @err_msg = IFNULL(SUBSTRING('-20202 ' || ('TRG_AM_ACTOR 누가 했는지 모름: @admin_id 지정 없이 권한 변경'), 1, 128), '-20202 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    SELECT COUNT(*) INTO v_cnt FROM ADMIN A
     WHERE A.ADMIN_ID = v_actor AND A.ADMIN_STATUS = '재직'
       AND (A.ACCOUNT_TYPE = '시스템' OR EXISTS (SELECT 1 FROM ADMIN_MENU M WHERE M.ADMIN_ID = A.ADMIN_ID AND M.MENU = '관리자' AND M.ACCESS_LEVEL = '처리'));
    IF v_cnt = 0 THEN
        SET @err_msg = IFNULL(SUBSTRING('-20204 ' || ('TRG_AM_ACTOR 권한 관리 권한 없음: 관리자 메뉴 처리 권한이 있는 재직자(또는 시스템)만'), 1, 128), '-20204 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;

END//

DROP TRIGGER IF EXISTS `TRG_AM_ROW_U`//
CREATE TRIGGER `TRG_AM_ROW_U` BEFORE UPDATE ON `ADMIN_MENU` FOR EACH ROW main: BEGIN
    DECLARE v_cnt DECIMAL(20,4);
    
    IF 0 OR 1 THEN
        SELECT COUNT(*) INTO v_cnt FROM ADMIN WHERE ADMIN_ID = NEW.ADMIN_ID AND ACCOUNT_TYPE = '사람' AND ADMIN_STATUS = '재직';
        IF v_cnt = 0 THEN
            SET @err_msg = IFNULL(SUBSTRING('-20203 ' || ('TRG_AM_ROW 받을 수 없는 계정: 재직 중인 사람 계정만 권한을 받음'), 1, 128), '-20203 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
        IF 0 THEN SET NEW.CREATED_BY = @admin_id; END IF;
        SET NEW.UPDATED_BY = @admin_id; SET NEW.UPDATED_AT = NOW();
    END IF;

END//

DROP TRIGGER IF EXISTS `TRG_AM_LOG_U`//
CREATE TRIGGER `TRG_AM_LOG_U` AFTER UPDATE ON `ADMIN_MENU` FOR EACH ROW main: BEGIN
    
    
    IF 0 THEN CALL PR_ADMIN_LOG('권한부여', NEW.MENU, NEW.ADMIN_ID, NULL, NEW.ACCESS_LEVEL);
    ELSEIF 1 THEN CALL PR_ADMIN_LOG('권한변경', NEW.MENU, NEW.ADMIN_ID, OLD.ACCESS_LEVEL, NEW.ACCESS_LEVEL);
    ELSE CALL PR_ADMIN_LOG('권한회수', OLD.MENU, OLD.ADMIN_ID, OLD.ACCESS_LEVEL, NULL);
    END IF;

END//

DROP TRIGGER IF EXISTS `TRG_AM_ACTOR_D`//
CREATE TRIGGER `TRG_AM_ACTOR_D` BEFORE DELETE ON `ADMIN_MENU` FOR EACH ROW main: BEGIN
    DECLARE v_actor VARCHAR(50) DEFAULT @admin_id;
    DECLARE v_cnt DECIMAL(20,4);
    
    IF v_actor IS NULL THEN
        SET @err_msg = IFNULL(SUBSTRING('-20202 ' || ('TRG_AM_ACTOR 누가 했는지 모름: @admin_id 지정 없이 권한 변경'), 1, 128), '-20202 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    SELECT COUNT(*) INTO v_cnt FROM ADMIN A
     WHERE A.ADMIN_ID = v_actor AND A.ADMIN_STATUS = '재직'
       AND (A.ACCOUNT_TYPE = '시스템' OR EXISTS (SELECT 1 FROM ADMIN_MENU M WHERE M.ADMIN_ID = A.ADMIN_ID AND M.MENU = '관리자' AND M.ACCESS_LEVEL = '처리'));
    IF v_cnt = 0 THEN
        SET @err_msg = IFNULL(SUBSTRING('-20204 ' || ('TRG_AM_ACTOR 권한 관리 권한 없음: 관리자 메뉴 처리 권한이 있는 재직자(또는 시스템)만'), 1, 128), '-20204 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;

END//

DROP TRIGGER IF EXISTS `TRG_AM_ROW_D`//
CREATE TRIGGER `TRG_AM_ROW_D` BEFORE DELETE ON `ADMIN_MENU` FOR EACH ROW main: BEGIN
    DECLARE v_cnt DECIMAL(20,4);
    
    IF 0 OR 0 THEN
        SELECT COUNT(*) INTO v_cnt FROM ADMIN WHERE ADMIN_ID = NULL AND ACCOUNT_TYPE = '사람' AND ADMIN_STATUS = '재직';
        IF v_cnt = 0 THEN
            SET @err_msg = IFNULL(SUBSTRING('-20203 ' || ('TRG_AM_ROW 받을 수 없는 계정: 재직 중인 사람 계정만 권한을 받음'), 1, 128), '-20203 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
        IF 0 THEN DO 0; END IF;
        DO 0; DO 0;
    END IF;

END//

DROP TRIGGER IF EXISTS `TRG_AM_LOG_D`//
CREATE TRIGGER `TRG_AM_LOG_D` AFTER DELETE ON `ADMIN_MENU` FOR EACH ROW main: BEGIN
    
    
    IF 0 THEN CALL PR_ADMIN_LOG('권한부여', NULL, NULL, NULL, NULL);
    ELSEIF 0 THEN CALL PR_ADMIN_LOG('권한변경', NULL, NULL, OLD.ACCESS_LEVEL, NULL);
    ELSE CALL PR_ADMIN_LOG('권한회수', OLD.MENU, OLD.ADMIN_ID, OLD.ACCESS_LEVEL, NULL);
    END IF;

END//

DELIMITER ;
SET FOREIGN_KEY_CHECKS = 1;

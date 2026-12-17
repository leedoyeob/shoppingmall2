-- ============================================================================
-- 비판매재고이력 (NONSALE_STOCK_HISTORY) · 상품 영역
--   팔 수 없는 물건 수가 한 번 바뀐 기록 (언제 몇 개를 정상으로 돌렸는지·버렸는지 남기려고)
-- 가리키는 표 (FK):
--   PRODUCT_HISTORY_ID → 상품이력(PRODUCT_HISTORY).PRODUCT_HISTORY_ID   [FKP_NSH_PHIST]
--   NONSALE_STOCK_ID → 비판매재고(NONSALE_STOCK).NONSALE_STOCK_ID   [FKP_NSH_STOCK]
--   ADMIN_ID → 관리자(ADMIN).ADMIN_ID   [FKX_NSH_ADMIN]
-- 칸 설명은 각 칸 COMMENT (이름 · 왜 있는지), 규칙은 CHECK·UNIQUE·FK와 아래 트리거. 원본: mmd/상품.mmd
-- ============================================================================
SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs;
SET FOREIGN_KEY_CHECKS = 0;
SET SESSION sql_mode = CONCAT(@@SESSION.sql_mode, ',PIPES_AS_CONCAT');

DROP TABLE IF EXISTS `NONSALE_STOCK_HISTORY`;
CREATE TABLE `NONSALE_STOCK_HISTORY` (
  `NONSALE_HISTORY_ID` bigint NOT NULL AUTO_INCREMENT COMMENT '비판매재고이력ID · 팔 수 없는 물건 수가 한 번 바뀐 기록 (언제 몇 개를 정상으로 돌렸는지·버렸는지 남기려고)',
  `NONSALE_STOCK_ID` bigint NOT NULL COMMENT '비판매재고ID · 어느 묶음인지',
  `CHANGE_TYPE` varchar(30) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '바뀐종류 · 격리 (+, 묶음마다 처음 1번) / 정상전환 (−, 판매 재고로) / 리퍼판매 (−, B급을 리퍼관에서 팜) / 폐기 (−) / 수량정정 (±) (CHECK)',
  `CHANGE_QTY` int NOT NULL COMMENT '변동수량 · 늘면 +, 줄면 −',
  `REMAIN_AFTER` int NOT NULL COMMENT '바뀐후남은수량 · 바뀐 뒤 남은 개수',
  `PRODUCT_HISTORY_ID` bigint DEFAULT NULL COMMENT '상품이력ID · 판매 재고도 같이 바뀌었으면 그 상품이력 (두 장부가 어긋나지 않게 같은 트랜잭션)',
  `REASON` varchar(500) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '이유 · 정상으로 본 이유·버린 이유 등',
  `ADMIN_ID` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '처리관리자ID · 처리한 관리자',
  `OCCURRED_AT` datetime NOT NULL COMMENT '처리일시 · 처리한 때',
  `CREATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '만든사람 · 이 행을 누가 만들었는지 (문제가 생기면 따라가 보려고)',
  `CREATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '만든일시 · 이 행을 언제 만들었는지',
  `UPDATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '고친사람 · 이 행을 마지막으로 누가 고쳤는지',
  `UPDATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '고친일시 · 이 행을 마지막으로 언제 고쳤는지',
  PRIMARY KEY (`NONSALE_HISTORY_ID`),
  UNIQUE KEY `UQ_NSH_PHIST` (`PRODUCT_HISTORY_ID`),
  UNIQUE KEY `UX_NSH_FIRST` (((case when (`CHANGE_TYPE` = _utf8mb4'격리') then `NONSALE_STOCK_ID` end))),
  KEY `FKP_NSH_STOCK` (`NONSALE_STOCK_ID`),
  KEY `FKX_NSH_ADMIN` (`ADMIN_ID`),
  CONSTRAINT `FKP_NSH_PHIST` FOREIGN KEY (`PRODUCT_HISTORY_ID`) REFERENCES `PRODUCT_HISTORY` (`PRODUCT_HISTORY_ID`),
  CONSTRAINT `FKP_NSH_STOCK` FOREIGN KEY (`NONSALE_STOCK_ID`) REFERENCES `NONSALE_STOCK` (`NONSALE_STOCK_ID`),
  CONSTRAINT `FKX_NSH_ADMIN` FOREIGN KEY (`ADMIN_ID`) REFERENCES `ADMIN` (`ADMIN_ID`),
  CONSTRAINT `CK_NSH_TYPE` CHECK (((`CHANGE_TYPE` in (_utf8mb4'격리',_utf8mb4'정상전환',_utf8mb4'리퍼판매',_utf8mb4'폐기',_utf8mb4'수량정정')) and (`CHANGE_QTY` <> 0) and (`REMAIN_AFTER` >= 0) and ((`CHANGE_TYPE` <> _utf8mb4'격리') or (`CHANGE_QTY` > 0)) and ((`CHANGE_TYPE` not in (_utf8mb4'정상전환',_utf8mb4'리퍼판매',_utf8mb4'폐기')) or (`CHANGE_QTY` < 0))))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_as_cs COMMENT='비판매재고이력';

-- 트리거 4개
DELIMITER //
DROP TRIGGER IF EXISTS `TRG_NSH_CLAIM_SOURCE`//
CREATE TRIGGER `TRG_NSH_CLAIM_SOURCE` BEFORE INSERT ON `NONSALE_STOCK_HISTORY` FOR EACH ROW main: BEGIN
    DECLARE v_src VARCHAR(30);
    DECLARE v_cid DECIMAL(20,4);
    DECLARE v_ino DECIMAL(20,4);
    DECLARE v_pid DECIMAL(20,4);
    DECLARE v_opt DECIMAL(20,4);
    DECLARE v_st VARCHAR(20);
    DECLARE v_qty DECIMAL(20,4);
    DECLARE o_pid DECIMAL(20,4);
    DECLARE o_opt DECIMAL(20,4);
    IF (NEW.CHANGE_TYPE = '격리') THEN

    IF IFNULL(@load_mode, 0) = 1 THEN LEAVE main; END IF;
    SELECT SOURCE_TYPE, CLAIM_ID, INSPECTION_NO, PRODUCT_ID, OPTION_SEQ INTO v_src, v_cid, v_ino, v_pid, v_opt FROM NONSALE_STOCK WHERE NONSALE_STOCK_ID = NEW.NONSALE_STOCK_ID;
    IF v_src <> '반품불량' THEN LEAVE main; END IF;
    SELECT ci.INSPECTION_STATUS, ci.QUARANTINE_QTY, od.PRODUCT_ID, od.OPTION_SEQ INTO v_st, v_qty, o_pid, o_opt
      FROM CLAIM_INSPECTION ci JOIN CLAIM c ON c.CLAIM_ID = ci.CLAIM_ID
      JOIN ORDER_DETAIL od ON od.ORDER_NO = c.ORDER_NO AND od.ORDER_CODE = c.ORDER_CODE
     WHERE ci.CLAIM_ID = v_cid AND ci.INSPECTION_NO = v_ino;
    IF v_st <> '검수완료' OR NEW.CHANGE_QTY <> v_qty OR v_pid <> o_pid OR v_opt <> o_opt THEN
        SET @err_msg = IFNULL(SUBSTRING('-20541 ' || ('TRG_NSH_CLAIM_SOURCE 반품불량 격리는 검수완료한 검수의 격리수량(' || IFNULL(v_qty, '') || ')만큼, 신청한 상품 옵션으로'), 1, 128), '-20541 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;

    END IF;
END//

DROP TRIGGER IF EXISTS `TRG_NSH_SYNC`//
CREATE TRIGGER `TRG_NSH_SYNC` AFTER INSERT ON `NONSALE_STOCK_HISTORY` FOR EACH ROW main: BEGIN
    DECLARE v_remain DECIMAL(20,4);
    DECLARE v_pid DECIMAL(20,4);
    DECLARE v_opt DECIMAL(20,4);
    DECLARE v_src VARCHAR(30);
    DECLARE v_rid DECIMAL(20,4);
    DECLARE v_rln DECIMAL(20,4);
    DECLARE v_cid DECIMAL(20,4);
    DECLARE v_ino DECIMAL(20,4);
    DECLARE h_type VARCHAR(30);
    DECLARE h_qty DECIMAL(20,4);
    DECLARE h_pid DECIMAL(20,4);
    DECLARE h_opt DECIMAL(20,4);
    DECLARE v_need DECIMAL(20,4);
    DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN GET DIAGNOSTICS CONDITION 1 @err_text = MESSAGE_TEXT; SET @g_nonsale_sync_on = 0; SET @err_text = SUBSTRING(@err_text, 1, 128); RESIGNAL SET MESSAGE_TEXT = @err_text; END;
    
    IF IFNULL(@load_mode, 0) = 1 THEN LEAVE main; END IF;
    SELECT REMAIN_QTY, PRODUCT_ID, OPTION_SEQ, SOURCE_TYPE, RECEIPT_ID, RECEIPT_LINE_NO, CLAIM_ID, INSPECTION_NO
      INTO v_remain, v_pid, v_opt, v_src, v_rid, v_rln, v_cid, v_ino
      FROM NONSALE_STOCK WHERE NONSALE_STOCK_ID = NEW.NONSALE_STOCK_ID FOR UPDATE;
    IF NEW.REMAIN_AFTER <> v_remain + NEW.CHANGE_QTY THEN
        SET @err_msg = IFNULL(SUBSTRING('-20414 ' || ('TRG_NSH_SYNC 바뀐후남은수량이 맞지 않음: 지금 ' || IFNULL(v_remain, '') || ' + 변동 ' || IFNULL(NEW.CHANGE_QTY, '')), 1, 128), '-20414 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    
    IF NEW.CHANGE_TYPE = '정상전환' OR (NEW.CHANGE_TYPE = '격리' AND v_src IN ('보관중파손', '실사발견')) THEN
        IF NEW.PRODUCT_HISTORY_ID IS NULL THEN
            SET @err_msg = IFNULL(SUBSTRING('-20415 ' || ('TRG_NSH_SYNC ' || IFNULL(NEW.CHANGE_TYPE, '') || '은 같은 트랜잭션의 상품이력을 연결해야 함 (판매 재고와 비판매 재고가 같이 바뀜)'), 1, 128), '-20415 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
        SELECT CHANGE_TYPE, CHANGE_QTY, PRODUCT_ID, OPTION_SEQ INTO h_type, h_qty, h_pid, h_opt FROM PRODUCT_HISTORY WHERE PRODUCT_HISTORY_ID = NEW.PRODUCT_HISTORY_ID;
        IF h_pid <> v_pid OR h_opt <> v_opt OR h_qty <> -NEW.CHANGE_QTY
           OR h_type <> CASE NEW.CHANGE_TYPE WHEN '정상전환' THEN '비판매정상전환' ELSE '비판매격리' END THEN
            SET @err_msg = IFNULL(SUBSTRING('-20415 ' || ('TRG_NSH_SYNC 연결한 상품이력의 종류·옵션·수량이 맞지 않음 (판매 재고는 반대 방향으로 같은 수)'), 1, 128), '-20415 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
    ELSEIF NEW.PRODUCT_HISTORY_ID IS NOT NULL THEN
        SET @err_msg = IFNULL(SUBSTRING('-20415 ' || ('TRG_NSH_SYNC ' || IFNULL(NEW.CHANGE_TYPE, '') || '은 판매 재고를 건드리지 않아 상품이력을 연결하지 않음'), 1, 128), '-20415 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    
    IF NEW.CHANGE_TYPE = '격리' AND v_src = '입고불량' THEN
        SELECT DEFECTIVE_QTY INTO v_need FROM STOCK_RECEIPT_LINE WHERE RECEIPT_ID = v_rid AND RECEIPT_LINE_NO = v_rln;
        IF v_need <> NEW.CHANGE_QTY THEN
            SET @err_msg = IFNULL(SUBSTRING('-20415 ' || ('TRG_NSH_SYNC 입고불량 격리 수량은 그 입고 줄의 불량수량 (' || IFNULL(v_need, '') || ')'), 1, 128), '-20415 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
    END IF;
    SET @g_nonsale_sync_on = 1;
    UPDATE NONSALE_STOCK SET REMAIN_QTY = NEW.REMAIN_AFTER WHERE NONSALE_STOCK_ID = NEW.NONSALE_STOCK_ID;
    SET @g_nonsale_sync_on = 0;
END//

DROP TRIGGER IF EXISTS `TRG_NSH_GUARD_U`//
CREATE TRIGGER `TRG_NSH_GUARD_U` BEFORE UPDATE ON `NONSALE_STOCK_HISTORY` FOR EACH ROW main: BEGIN
    
     IF IFNULL(@load_mode, 0) = 0 THEN SET @err_msg = IFNULL(SUBSTRING('-20417 ' || ('TRG_NSH_GUARD 비판매재고이력은 고치거나 지우지 않음 (정정은 수량정정 새 행)'), 1, 128), '-20417 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg; END IF; 
END//

DROP TRIGGER IF EXISTS `TRG_NSH_GUARD_D`//
CREATE TRIGGER `TRG_NSH_GUARD_D` BEFORE DELETE ON `NONSALE_STOCK_HISTORY` FOR EACH ROW main: BEGIN
    
     IF IFNULL(@load_mode, 0) = 0 THEN SET @err_msg = IFNULL(SUBSTRING('-20417 ' || ('TRG_NSH_GUARD 비판매재고이력은 고치거나 지우지 않음 (정정은 수량정정 새 행)'), 1, 128), '-20417 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg; END IF; 
END//

DELIMITER ;
SET FOREIGN_KEY_CHECKS = 1;

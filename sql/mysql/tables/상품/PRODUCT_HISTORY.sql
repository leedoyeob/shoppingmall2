-- ============================================================================
-- 상품이력 (PRODUCT_HISTORY) · 상품 영역
--   상품의 재고·가격·판매상태가 한 번 바뀐 기록
-- 가리키는 표 (FK):
--   PRODUCT_ID,OPTION_SEQ → 상품옵션(PRODUCT_OPTION).PRODUCT_ID,OPTION_SEQ   [FKP_PHIST_OPTION]
--   PRODUCT_ID → 상품(PRODUCT).PRODUCT_ID   [FKP_PHIST_PRODUCT]
--   RECEIPT_ID,RECEIPT_LINE_NO → 입고상세(STOCK_RECEIPT_LINE).RECEIPT_ID,RECEIPT_LINE_NO   [FKP_PHIST_RLINE]
--   STOCKTAKE_ID,STOCKTAKE_LINE_NO → 재고실사상세(STOCKTAKE_LINE).STOCKTAKE_ID,STOCKTAKE_LINE_NO   [FKP_PHIST_SLINE]
--   ADMIN_ID → 관리자(ADMIN).ADMIN_ID   [FKX_PHIST_ADMIN]
--   CLAIM_ID,INSPECTION_NO → 반품검수(CLAIM_INSPECTION).CLAIM_ID,INSPECTION_NO   [FKX_PHIST_CINSP]
--   CLAIM_ID → 취소교환반품(CLAIM).CLAIM_ID   [FKX_PHIST_CLAIM]
--   ORDER_NO,ORDER_CODE → 주문상세(ORDER_DETAIL).ORDER_NO,ORDER_CODE   [FKX_PHIST_ODETAIL]
-- 이 표를 가리키는 표:
--   비판매재고이력(NONSALE_STOCK_HISTORY).PRODUCT_HISTORY_ID → PRODUCT_HISTORY_ID   [FKP_NSH_PHIST]
-- 칸 설명은 각 칸 COMMENT (이름 · 왜 있는지), 규칙은 CHECK·UNIQUE·FK와 아래 트리거. 원본: mmd/상품.mmd
-- ============================================================================
SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs;
SET FOREIGN_KEY_CHECKS = 0;
SET SESSION sql_mode = CONCAT(@@SESSION.sql_mode, ',PIPES_AS_CONCAT');

DROP TABLE IF EXISTS `PRODUCT_HISTORY`;
CREATE TABLE `PRODUCT_HISTORY` (
  `PRODUCT_HISTORY_ID` bigint NOT NULL AUTO_INCREMENT COMMENT '상품이력ID · 상품의 재고·가격·판매상태가 한 번 바뀐 기록',
  `PRODUCT_ID` bigint NOT NULL COMMENT '상품ID · 어느 상품이 바뀌었는지',
  `OPTION_SEQ` int DEFAULT NULL COMMENT '옵션번호 · 어느 옵션이 바뀌었는지 (재고는 옵션마다)',
  `HISTORY_TYPE` varchar(30) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '바뀐종류 · 재고·가격·판매상태 중 무엇이 바뀌었는지',
  `CHANGE_TYPE` varchar(30) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '재고바뀐이유 · 입고·주문차감·취소복원·반품복원 같은 재고 변동 이유',
  `CHANGE_QTY` int DEFAULT NULL COMMENT '재고변동수량 · 늘면 +, 줄면 −',
  `STOCK_AFTER` int DEFAULT NULL COMMENT '바뀐후재고 · 바뀐 뒤 재고',
  `ORDER_NO` varchar(20) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '주문번호 · 주문 때문에 재고가 바뀌었다면 그 주문',
  `ORDER_CODE` int DEFAULT NULL COMMENT '줄번호 · 그 주문의 상품 줄',
  `CLAIM_ID` bigint DEFAULT NULL COMMENT '취소교환반품ID · 취소·반품·교환 때문에 바뀌었다면 그 신청',
  `INSPECTION_NO` int DEFAULT NULL COMMENT '검수번호 · 반품복원이면 어느 검수에서 되돌렸는지 (부분 검수마다 따로 되돌리려고)',
  `RECEIPT_ID` bigint DEFAULT NULL COMMENT '입고ID · 입고로 늘었다면 어느 입고인지',
  `RECEIPT_LINE_NO` int DEFAULT NULL COMMENT '입고줄번호 · 그 입고의 몇 번째 줄인지',
  `STOCKTAKE_ID` bigint DEFAULT NULL COMMENT '재고실사ID · 실사에서 차이를 맞춘 수동조정이면 어느 실사인지',
  `STOCKTAKE_LINE_NO` int DEFAULT NULL COMMENT '실사줄번호 · 그 실사의 몇 번째 줄인지',
  `ORIGINAL_PRICE` bigint DEFAULT NULL COMMENT '바뀐정가 · 이때부터 적용된 정가',
  `SALE_PRICE` bigint DEFAULT NULL COMMENT '바뀐판매가 · 이때부터 적용된 판매가',
  `BEFORE_STATUS` varchar(30) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '바뀌기전판매상태 · 바뀌기 전 판매상태',
  `AFTER_STATUS` varchar(30) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '바뀐후판매상태 · 바뀐 뒤 판매상태',
  `ACTOR` varchar(30) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '누가 · 관리자가 바꿨는지 시스템이 바꿨는지',
  `ADMIN_ID` varchar(50) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '처리관리자ID · 관리자가 바꿨다면 그 관리자',
  `REASON` varchar(500) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '바꾼이유 · 가격 변경·재고 수동 조정·폐기는 이유를 꼭 남김',
  `OCCURRED_AT` datetime NOT NULL COMMENT '바뀐일시 · 언제 바뀌었는지 (가격이면 적용 시작 시각)',
  `CREATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '만든사람 · 이 행을 누가 만들었는지 (문제가 생기면 따라가 보려고)',
  `CREATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '만든일시 · 이 행을 언제 만들었는지',
  `UPDATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '고친사람 · 이 행을 마지막으로 누가 고쳤는지',
  `UPDATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '고친일시 · 이 행을 마지막으로 언제 고쳤는지',
  PRIMARY KEY (`PRODUCT_HISTORY_ID`),
  UNIQUE KEY `UX_PHIST_RECEIPT` (`RECEIPT_ID`,`RECEIPT_LINE_NO`),
  UNIQUE KEY `UX_PHIST_COUNT` (`STOCKTAKE_ID`,`STOCKTAKE_LINE_NO`),
  UNIQUE KEY `UX_PHIST_SALE` (((case when (`CHANGE_TYPE` = _utf8mb4'주문차감') then `ORDER_NO` end)),((case when (`CHANGE_TYPE` = _utf8mb4'주문차감') then `ORDER_CODE` end))),
  UNIQUE KEY `UX_PHIST_CANCEL` (((case when ((`CHANGE_TYPE` = _utf8mb4'주문취소복원') and (`CLAIM_ID` is null)) then `ORDER_NO` end)),((case when ((`CHANGE_TYPE` = _utf8mb4'주문취소복원') and (`CLAIM_ID` is null)) then `ORDER_CODE` end))),
  UNIQUE KEY `UX_PHIST_CLAIM` (((case when ((`CHANGE_TYPE` in (_utf8mb4'주문취소복원',_utf8mb4'교환차감',_utf8mb4'교환취소복원')) and (`CLAIM_ID` is not null)) then `CHANGE_TYPE` end)),((case when ((`CHANGE_TYPE` in (_utf8mb4'주문취소복원',_utf8mb4'교환차감',_utf8mb4'교환취소복원')) and (`CLAIM_ID` is not null)) then `CLAIM_ID` end))),
  UNIQUE KEY `UX_PHIST_RESTOCK` (((case when (`CHANGE_TYPE` = _utf8mb4'반품복원') then `CLAIM_ID` end)),((case when (`CHANGE_TYPE` = _utf8mb4'반품복원') then `INSPECTION_NO` end))),
  KEY `FKP_PHIST_OPTION` (`PRODUCT_ID`,`OPTION_SEQ`),
  KEY `FKX_PHIST_ODETAIL` (`ORDER_NO`,`ORDER_CODE`),
  KEY `FKX_PHIST_ADMIN` (`ADMIN_ID`),
  KEY `FKX_PHIST_CINSP` (`CLAIM_ID`,`INSPECTION_NO`),
  CONSTRAINT `FKP_PHIST_OPTION` FOREIGN KEY (`PRODUCT_ID`, `OPTION_SEQ`) REFERENCES `PRODUCT_OPTION` (`PRODUCT_ID`, `OPTION_SEQ`),
  CONSTRAINT `FKP_PHIST_PRODUCT` FOREIGN KEY (`PRODUCT_ID`) REFERENCES `PRODUCT` (`PRODUCT_ID`),
  CONSTRAINT `FKP_PHIST_RLINE` FOREIGN KEY (`RECEIPT_ID`, `RECEIPT_LINE_NO`) REFERENCES `STOCK_RECEIPT_LINE` (`RECEIPT_ID`, `RECEIPT_LINE_NO`),
  CONSTRAINT `FKP_PHIST_SLINE` FOREIGN KEY (`STOCKTAKE_ID`, `STOCKTAKE_LINE_NO`) REFERENCES `STOCKTAKE_LINE` (`STOCKTAKE_ID`, `STOCKTAKE_LINE_NO`),
  CONSTRAINT `FKX_PHIST_ADMIN` FOREIGN KEY (`ADMIN_ID`) REFERENCES `ADMIN` (`ADMIN_ID`),
  CONSTRAINT `FKX_PHIST_CINSP` FOREIGN KEY (`CLAIM_ID`, `INSPECTION_NO`) REFERENCES `CLAIM_INSPECTION` (`CLAIM_ID`, `INSPECTION_NO`),
  CONSTRAINT `FKX_PHIST_CLAIM` FOREIGN KEY (`CLAIM_ID`) REFERENCES `CLAIM` (`CLAIM_ID`),
  CONSTRAINT `FKX_PHIST_ODETAIL` FOREIGN KEY (`ORDER_NO`, `ORDER_CODE`) REFERENCES `ORDER_DETAIL` (`ORDER_NO`, `ORDER_CODE`),
  CONSTRAINT `CK_PHIST_ADMIN` CHECK ((((`ACTOR` = _utf8mb4'관리자') and (`ADMIN_ID` is not null)) or ((`ACTOR` = _utf8mb4'시스템') and (`ADMIN_ID` is null)))),
  CONSTRAINT `CK_PHIST_ORDER` CHECK ((((`ORDER_NO` is null) and (`ORDER_CODE` is null)) or ((`ORDER_NO` is not null) and (`ORDER_CODE` is not null)))),
  CONSTRAINT `CK_PHIST_ORDER_NEED` CHECK (((ifnull(`CHANGE_TYPE`,_utf8mb4'-') not in (_utf8mb4'주문차감',_utf8mb4'주문취소복원',_utf8mb4'반품복원',_utf8mb4'교환차감',_utf8mb4'교환취소복원')) or (`ORDER_NO` is not null))),
  CONSTRAINT `CK_PHIST_REASON` CHECK (((`REASON` is not null) or ((`HISTORY_TYPE` <> _utf8mb4'가격') and (ifnull(`CHANGE_TYPE`,_utf8mb4'-') not in (_utf8mb4'수동조정',_utf8mb4'비판매격리'))))),
  CONSTRAINT `CK_PHIST_SHAPE` CHECK ((((`HISTORY_TYPE` = _utf8mb4'재고') and (`OPTION_SEQ` is not null) and (`CHANGE_TYPE` is not null) and (`CHANGE_QTY` is not null) and (`STOCK_AFTER` is not null) and (`CHANGE_TYPE` in (_utf8mb4'입고',_utf8mb4'주문차감',_utf8mb4'주문취소복원',_utf8mb4'반품복원',_utf8mb4'교환차감',_utf8mb4'교환취소복원',_utf8mb4'비판매격리',_utf8mb4'비판매정상전환',_utf8mb4'수동조정')) and (`CHANGE_QTY` <> 0) and (`STOCK_AFTER` >= 0) and (`ORIGINAL_PRICE` is null) and (`SALE_PRICE` is null) and (`BEFORE_STATUS` is null) and (`AFTER_STATUS` is null)) or ((`HISTORY_TYPE` = _utf8mb4'가격') and (`OPTION_SEQ` is null) and (`CHANGE_TYPE` is null) and (`CHANGE_QTY` is null) and (`STOCK_AFTER` is null) and (`ORIGINAL_PRICE` is not null) and (`SALE_PRICE` is not null) and (`SALE_PRICE` between 0 and `ORIGINAL_PRICE`) and (`BEFORE_STATUS` is null) and (`AFTER_STATUS` is null)) or ((`HISTORY_TYPE` = _utf8mb4'판매상태') and (`CHANGE_TYPE` is null) and (`CHANGE_QTY` is null) and (`STOCK_AFTER` is null) and (`ORIGINAL_PRICE` is null) and (`SALE_PRICE` is null) and (`AFTER_STATUS` is not null) and (`AFTER_STATUS` in (_utf8mb4'판매중',_utf8mb4'품절',_utf8mb4'판매중지',_utf8mb4'숨김')) and ((`BEFORE_STATUS` is null) or (`BEFORE_STATUS` in (_utf8mb4'판매중',_utf8mb4'품절',_utf8mb4'판매중지',_utf8mb4'숨김')))))),
  CONSTRAINT `CK_PHIST_SIGN` CHECK (((`CHANGE_TYPE` is null) or (`CHANGE_TYPE` = _utf8mb4'수동조정') or ((`CHANGE_TYPE` in (_utf8mb4'입고',_utf8mb4'주문취소복원',_utf8mb4'반품복원',_utf8mb4'교환취소복원',_utf8mb4'비판매정상전환')) and (`CHANGE_QTY` > 0)) or ((`CHANGE_TYPE` in (_utf8mb4'주문차감',_utf8mb4'교환차감',_utf8mb4'비판매격리')) and (`CHANGE_QTY` < 0)))),
  CONSTRAINT `CK_PHIST_SOURCE` CHECK (((((`RECEIPT_ID` is null) and (`RECEIPT_LINE_NO` is null)) or ((`RECEIPT_ID` is not null) and (`RECEIPT_LINE_NO` is not null))) and (((`STOCKTAKE_ID` is null) and (`STOCKTAKE_LINE_NO` is null)) or ((`STOCKTAKE_ID` is not null) and (`STOCKTAKE_LINE_NO` is not null))) and ((`INSPECTION_NO` is null) or (`CLAIM_ID` is not null)) and ((ifnull(`CHANGE_TYPE`,_utf8mb4'-') <> _utf8mb4'입고') or (`RECEIPT_ID` is not null)) and ((`RECEIPT_ID` is null) or (`CHANGE_TYPE` = _utf8mb4'입고')) and (((ifnull(`CHANGE_TYPE`,_utf8mb4'-') = _utf8mb4'반품복원') and (`INSPECTION_NO` is not null)) or ((ifnull(`CHANGE_TYPE`,_utf8mb4'-') <> _utf8mb4'반품복원') and (`INSPECTION_NO` is null))) and ((`STOCKTAKE_ID` is null) or (`CHANGE_TYPE` = _utf8mb4'수동조정')) and ((ifnull(`CHANGE_TYPE`,_utf8mb4'-') not in (_utf8mb4'교환차감',_utf8mb4'교환취소복원')) or (`CLAIM_ID` is not null))))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_as_cs COMMENT='상품이력';

-- 트리거 7개
DELIMITER //
DROP TRIGGER IF EXISTS `TRG_PHIST_STOCK_SOURCE`//
CREATE TRIGGER `TRG_PHIST_STOCK_SOURCE` BEFORE INSERT ON `PRODUCT_HISTORY` FOR EACH ROW main: BEGIN
    DECLARE v_pid DECIMAL(20,4);
    DECLARE v_opt DECIMAL(20,4);
    DECLARE v_a DECIMAL(20,4);
    DECLARE v_b DECIMAL(20,4);
    DECLARE v_c DECIMAL(20,4);
    DECLARE v_st VARCHAR(20);
    DECLARE EXIT HANDLER FOR NOT FOUND BEGIN  END;
    IF (NEW.RECEIPT_ID IS NOT NULL OR NEW.STOCKTAKE_ID IS NOT NULL) THEN

    IF IFNULL(@load_mode, 0) = 1 THEN LEAVE main; END IF;
    IF NEW.RECEIPT_ID IS NOT NULL THEN
        SELECT PRODUCT_ID, OPTION_SEQ, ARRIVED_QTY, DEFECTIVE_QTY, LINE_STATUS INTO v_pid, v_opt, v_a, v_b, v_st
          FROM STOCK_RECEIPT_LINE WHERE RECEIPT_ID = NEW.RECEIPT_ID AND RECEIPT_LINE_NO = NEW.RECEIPT_LINE_NO;
        IF v_st <> '입고완료' OR v_pid <> NEW.PRODUCT_ID OR v_opt <> NEW.OPTION_SEQ OR NEW.CHANGE_QTY <> v_a - v_b THEN
            SET @err_msg = IFNULL(SUBSTRING('-20408 ' || ('TRG_PHIST_STOCK_SOURCE 입고: 입고완료 줄의 같은 옵션, 수량 = 도착수량 − 불량수량 (' || (v_a - v_b) || ')'), 1, 128), '-20408 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
    END IF;
    IF NEW.STOCKTAKE_ID IS NOT NULL THEN
        SELECT PRODUCT_ID, OPTION_SEQ, COUNTED_QTY, BOOK_QTY, UNSHIPPED_QTY, LINE_STATUS INTO v_pid, v_opt, v_a, v_b, v_c, v_st
          FROM STOCKTAKE_LINE WHERE STOCKTAKE_ID = NEW.STOCKTAKE_ID AND STOCKTAKE_LINE_NO = NEW.STOCKTAKE_LINE_NO;
        IF v_st <> '센완료' OR v_pid <> NEW.PRODUCT_ID OR v_opt <> NEW.OPTION_SEQ OR NEW.CHANGE_QTY <> v_a - (v_b + v_c) THEN
            SET @err_msg = IFNULL(SUBSTRING('-20409 ' || ('TRG_PHIST_STOCK_SOURCE 실사 조정: 센완료 줄의 같은 옵션, 수량 = 센수량 − (그때재고 + 그때미출고수량) (' || (v_a - (v_b + v_c)) || ')'), 1, 128), '-20409 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
    END IF;
    END IF;
END//

DROP TRIGGER IF EXISTS `TRG_PHIST_ADMIN`//
CREATE TRIGGER `TRG_PHIST_ADMIN` BEFORE INSERT ON `PRODUCT_HISTORY` FOR EACH ROW main: BEGIN
    
     CALL PR_CHECK_ACTIVE_ADMIN(NEW.ADMIN_ID, 'TRG_PHIST_ADMIN 상품이력 처리관리자'); 
END//

DROP TRIGGER IF EXISTS `TRG_PHIST_PAID_ONLY`//
CREATE TRIGGER `TRG_PHIST_PAID_ONLY` BEFORE INSERT ON `PRODUCT_HISTORY` FOR EACH ROW main: BEGIN
    DECLARE v_n DECIMAL(20,4);
    IF (NEW.CHANGE_TYPE = '주문차감' AND NEW.ORDER_NO IS NOT NULL) THEN

    IF IFNULL(@load_mode, 0) = 1 THEN LEAVE main; END IF;
    SELECT COUNT(*) INTO v_n FROM PAYMENT WHERE ORDER_NO = NEW.ORDER_NO AND PAID_AT IS NOT NULL;
    IF v_n = 0 THEN
        SET @err_msg = IFNULL(SUBSTRING('-20519 ' || ('TRG_PHIST_PAID_ONLY 재고는 결제가 끝난 주문만 차감 (주문 ' || IFNULL(NEW.ORDER_NO, '') || '은 결제 전)'), 1, 128), '-20519 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;

    END IF;
END//

DROP TRIGGER IF EXISTS `TRG_PHIST_CLAIM_SOURCE`//
CREATE TRIGGER `TRG_PHIST_CLAIM_SOURCE` BEFORE INSERT ON `PRODUCT_HISTORY` FOR EACH ROW main: BEGIN
    DECLARE v_st VARCHAR(20);
    DECLARE v_qty DECIMAL(20,4);
    DECLARE v_pid DECIMAL(20,4);
    DECLARE v_opt DECIMAL(20,4);
    DECLARE v_ctype VARCHAR(30);
    DECLARE v_cst VARCHAR(30);
    DECLARE v_n DECIMAL(20,4);
    DECLARE EXIT HANDLER FOR NOT FOUND BEGIN  END;
    IF (NEW.CHANGE_TYPE IN ('반품복원', '교환차감', '교환취소복원')) THEN

    IF IFNULL(@load_mode, 0) = 1 THEN LEAVE main; END IF;
    IF NEW.CHANGE_TYPE = '반품복원' THEN
        SELECT ci.INSPECTION_STATUS, ci.RESTOCK_QTY, od.PRODUCT_ID, od.OPTION_SEQ INTO v_st, v_qty, v_pid, v_opt
          FROM CLAIM_INSPECTION ci JOIN CLAIM c ON c.CLAIM_ID = ci.CLAIM_ID
          JOIN ORDER_DETAIL od ON od.ORDER_NO = c.ORDER_NO AND od.ORDER_CODE = c.ORDER_CODE
         WHERE ci.CLAIM_ID = NEW.CLAIM_ID AND ci.INSPECTION_NO = NEW.INSPECTION_NO;
        IF v_st <> '검수완료' OR NEW.CHANGE_QTY <> v_qty OR NEW.PRODUCT_ID <> v_pid OR NEW.OPTION_SEQ <> v_opt THEN
            SET @err_msg = IFNULL(SUBSTRING('-20539 ' || ('TRG_PHIST_CLAIM_SOURCE 반품복원은 검수완료한 검수의 다시팔수량(' || IFNULL(v_qty, '') || ')만큼, 신청한 상품 옵션으로'), 1, 128), '-20539 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
    ELSE
        SELECT CLAIM_TYPE, CLAIM_STATUS, CLAIM_QTY, EXCHANGE_PRODUCT_ID, EXCHANGE_OPTION_SEQ INTO v_ctype, v_cst, v_qty, v_pid, v_opt
          FROM CLAIM WHERE CLAIM_ID = NEW.CLAIM_ID;
        IF v_ctype <> '교환' OR NEW.PRODUCT_ID <> v_pid OR NEW.OPTION_SEQ <> v_opt
           OR NEW.CHANGE_QTY <> CASE NEW.CHANGE_TYPE WHEN '교환차감' THEN -v_qty ELSE v_qty END THEN
            SET @err_msg = IFNULL(SUBSTRING('-20540 ' || ('TRG_PHIST_CLAIM_SOURCE 교환 재고는 교환 신청의 교환 옵션으로 신청수량(' || IFNULL(v_qty, '') || ')만큼'), 1, 128), '-20540 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
        IF NEW.CHANGE_TYPE = '교환차감' AND v_cst NOT IN ('승인', '회수중', '완료') THEN
            SET @err_msg = IFNULL(SUBSTRING('-20540 ' || ('TRG_PHIST_CLAIM_SOURCE 교환 재고는 신청을 승인할 때 뺌 (지금 ' || IFNULL(v_cst, '') || ')'), 1, 128), '-20540 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
        IF NEW.CHANGE_TYPE = '교환취소복원' THEN
            SELECT COUNT(*) INTO v_n FROM PRODUCT_HISTORY WHERE CLAIM_ID = NEW.CLAIM_ID AND CHANGE_TYPE = '교환차감';
            IF v_n = 0 THEN SET @err_msg = IFNULL(SUBSTRING('-20540 ' || ('TRG_PHIST_CLAIM_SOURCE 교환취소복원은 교환차감한 신청만'), 1, 128), '-20540 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg; END IF;
        END IF;
    END IF;
    END IF;
END//

DROP TRIGGER IF EXISTS `TRG_PHIST_STOCK_SYNC`//
CREATE TRIGGER `TRG_PHIST_STOCK_SYNC` AFTER INSERT ON `PRODUCT_HISTORY` FOR EACH ROW main: BEGIN
    DECLARE v_stock DECIMAL(20,4);
    DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN GET DIAGNOSTICS CONDITION 1 @err_text = MESSAGE_TEXT; SET @g_stock_sync_on = 0; SET @err_text = SUBSTRING(@err_text, 1, 128); RESIGNAL SET MESSAGE_TEXT = @err_text; END;
    IF (NEW.HISTORY_TYPE = '재고') THEN

    IF IFNULL(@load_mode, 0) = 1 THEN LEAVE main; END IF;
    SELECT STOCK_QTY INTO v_stock FROM PRODUCT_OPTION WHERE PRODUCT_ID = NEW.PRODUCT_ID AND OPTION_SEQ = NEW.OPTION_SEQ FOR UPDATE;
    IF NEW.STOCK_AFTER <> v_stock + NEW.CHANGE_QTY THEN
        SET @err_msg = IFNULL(SUBSTRING('-20406 ' || ('TRG_PHIST_STOCK_SYNC 변동후재고가 맞지 않음: 지금 재고 ' || IFNULL(v_stock, '') || ' + 변동 ' || IFNULL(NEW.CHANGE_QTY, '') || ' = ' || (v_stock + NEW.CHANGE_QTY) || ' (넣은 값 ' || IFNULL(NEW.STOCK_AFTER, '') || ')'), 1, 128), '-20406 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    SET @g_stock_sync_on = 1;
    UPDATE PRODUCT_OPTION SET STOCK_QTY = NEW.STOCK_AFTER WHERE PRODUCT_ID = NEW.PRODUCT_ID AND OPTION_SEQ = NEW.OPTION_SEQ;
    SET @g_stock_sync_on = 0;
    END IF;
END//

DROP TRIGGER IF EXISTS `TRG_PRODUCT_HISTORY_GUARD_U`//
CREATE TRIGGER `TRG_PRODUCT_HISTORY_GUARD_U` BEFORE UPDATE ON `PRODUCT_HISTORY` FOR EACH ROW main: BEGIN
    
     IF IFNULL(@load_mode, 0) = 0 THEN SET @err_msg = IFNULL(SUBSTRING('-20405 ' || ('TRG_PRODUCT_HISTORY_GUARD 상품이력은 고치거나 지우지 않음 (정정은 반대 방향 새 행)'), 1, 128), '-20405 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg; END IF; 
END//

DROP TRIGGER IF EXISTS `TRG_PRODUCT_HISTORY_GUARD_D`//
CREATE TRIGGER `TRG_PRODUCT_HISTORY_GUARD_D` BEFORE DELETE ON `PRODUCT_HISTORY` FOR EACH ROW main: BEGIN
    
     IF IFNULL(@load_mode, 0) = 0 THEN SET @err_msg = IFNULL(SUBSTRING('-20405 ' || ('TRG_PRODUCT_HISTORY_GUARD 상품이력은 고치거나 지우지 않음 (정정은 반대 방향 새 행)'), 1, 128), '-20405 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg; END IF; 
END//

DELIMITER ;
SET FOREIGN_KEY_CHECKS = 1;

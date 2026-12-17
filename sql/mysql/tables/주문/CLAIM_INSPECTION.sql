-- ============================================================================
-- 반품검수 (CLAIM_INSPECTION) · 주문 영역
--   어느 반품·교환 신청의 검수인지
-- 가리키는 표 (FK):
--   ADMIN_ID → 관리자(ADMIN).ADMIN_ID   [FK_CINSP_ADMIN]
--   CLAIM_ID → 취소교환반품(CLAIM).CLAIM_ID   [FK_CINSP_CLAIM]
--   INSPECTION_GRADE → 반품상품등급(RETURN_GRADE).GRADE_CODE   [FK_CINSP_GRADE]
--   DISPATCH_ITEM_ID → 발송상품(DISPATCH_ITEM).DISPATCH_ITEM_ID   [FKX_CINSP_DITEM]
-- 이 표를 가리키는 표:
--   비판매재고(NONSALE_STOCK).CLAIM_ID,INSPECTION_NO → CLAIM_ID,INSPECTION_NO   [FKX_NS_CINSP]
--   상품이력(PRODUCT_HISTORY).CLAIM_ID,INSPECTION_NO → CLAIM_ID,INSPECTION_NO   [FKX_PHIST_CINSP]
-- 칸 설명은 각 칸 COMMENT (이름 · 왜 있는지), 규칙은 CHECK·UNIQUE·FK와 아래 트리거. 원본: mmd/주문.mmd
-- ============================================================================
SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs;
SET FOREIGN_KEY_CHECKS = 0;
SET SESSION sql_mode = CONCAT(@@SESSION.sql_mode, ',PIPES_AS_CONCAT');

DROP TABLE IF EXISTS `CLAIM_INSPECTION`;
CREATE TABLE `CLAIM_INSPECTION` (
  `CLAIM_ID` bigint NOT NULL COMMENT '취소교환반품ID · 어느 반품·교환 신청의 검수인지',
  `INSPECTION_NO` int NOT NULL COMMENT '검수번호 · 한 신청 안에서 몇 번째 검수인지 (회수 상자가 나눠 오거나 같은 상자를 나눠 검수할 수 있어서)',
  `DISPATCH_ITEM_ID` bigint NOT NULL COMMENT '회수상품ID · 검수한 상품이 어느 회수 상자의 어느 상품 줄인지 (회수 개수보다 많이 검수하지 못하게)',
  `INSPECTED_QTY` int NOT NULL COMMENT '검수수량 · 이번에 확인한 개수',
  `INSPECTION_RESULT` varchar(30) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '검수결과 · 돌아온 상품 상태',
  `INSPECTION_GRADE` varchar(10) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '반품등급 · 다시 팔지·어디서 얼마에 팔지 정하는 등급 (A·B·C)',
  `RESTOCK_QTY` int NOT NULL DEFAULT '0' COMMENT '다시팔수량 · 판매 가능 재고로 되돌릴 개수 (상품이력 반품복원이 이 수만큼 1번)',
  `QUARANTINE_QTY` int NOT NULL DEFAULT '0' COMMENT '격리수량 · 팔 수 없어 따로 둘 개수 (상품 영역 비판매재고 반품불량이 이 수만큼)',
  `HOLD_QTY` int NOT NULL DEFAULT '0' COMMENT '보류수량 · 아직 판단 못 한 개수',
  `RESALE_PRICE` bigint DEFAULT NULL COMMENT '리퍼가격 · B급처럼 리퍼관에서 싸게 팔 때의 가격',
  `INSPECTION_STATUS` varchar(20) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '검수상태 · 검수중이면 수량을 고칠 수 있고, 검수완료면 고칠 수 없음 (재고가 이 수량대로 움직였으니, 트리거 -20045)',
  `INSPECTION_MEMO` varchar(500) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '검수메모 · 검수할 때 본 것 (얼룩 위치, 빠진 구성품 등)',
  `ADMIN_ID` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '검수관리자ID · 검수한 관리자',
  `INSPECTED_AT` datetime DEFAULT NULL COMMENT '검수완료일시 · 검수를 끝낸 때',
  `CREATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '만든사람 · 이 행을 누가 만들었는지 (문제가 생기면 따라가 보려고)',
  `CREATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '만든일시 · 이 행을 언제 만들었는지',
  `UPDATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '고친사람 · 이 행을 마지막으로 누가 고쳤는지',
  `UPDATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '고친일시 · 이 행을 마지막으로 언제 고쳤는지',
  PRIMARY KEY (`CLAIM_ID`,`INSPECTION_NO`),
  KEY `FK_CINSP_GRADE` (`INSPECTION_GRADE`),
  KEY `FK_CINSP_ADMIN` (`ADMIN_ID`),
  KEY `FKX_CINSP_DITEM` (`DISPATCH_ITEM_ID`),
  CONSTRAINT `FK_CINSP_ADMIN` FOREIGN KEY (`ADMIN_ID`) REFERENCES `ADMIN` (`ADMIN_ID`),
  CONSTRAINT `FK_CINSP_CLAIM` FOREIGN KEY (`CLAIM_ID`) REFERENCES `CLAIM` (`CLAIM_ID`),
  CONSTRAINT `FK_CINSP_GRADE` FOREIGN KEY (`INSPECTION_GRADE`) REFERENCES `RETURN_GRADE` (`GRADE_CODE`),
  CONSTRAINT `FKX_CINSP_DITEM` FOREIGN KEY (`DISPATCH_ITEM_ID`) REFERENCES `DISPATCH_ITEM` (`DISPATCH_ITEM_ID`),
  CONSTRAINT `CK_CINSP_QTY` CHECK (((`INSPECTED_QTY` >= 1) and (`RESTOCK_QTY` >= 0) and (`QUARANTINE_QTY` >= 0) and (`HOLD_QTY` >= 0) and (((`RESTOCK_QTY` + `QUARANTINE_QTY`) + `HOLD_QTY`) = `INSPECTED_QTY`) and ((`INSPECTION_STATUS` <> _utf8mb4'검수완료') or ((`HOLD_QTY` = 0) and (`INSPECTION_GRADE` is not null) and (`INSPECTED_AT` is not null))) and ((`RESTOCK_QTY` = 0) or (`INSPECTION_RESULT` = _utf8mb4'정상')) and ((`RESALE_PRICE` is null) or ((`QUARANTINE_QTY` > 0) and (`RESALE_PRICE` >= 0))))),
  CONSTRAINT `CK_CINSP_RESULT` CHECK (((`INSPECTION_RESULT` in (_utf8mb4'정상',_utf8mb4'불량',_utf8mb4'오염·훼손',_utf8mb4'구성품누락')) and (`INSPECTION_STATUS` in (_utf8mb4'검수중',_utf8mb4'검수완료'))))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_as_cs COMMENT='반품검수';

-- 트리거 5개
DELIMITER //
DROP TRIGGER IF EXISTS `TRG_CINSP_ROW_I`//
CREATE TRIGGER `TRG_CINSP_ROW_I` BEFORE INSERT ON `CLAIM_INSPECTION` FOR EACH ROW main: BEGIN
    DECLARE v_yn CHAR(1);
    
    IF IFNULL(@load_mode, 0) = 1 THEN LEAVE main; END IF;
    IF (0 OR 0) AND NULL = '검수완료' THEN
        SET @err_msg = IFNULL(SUBSTRING('-20045 ' || ('TRG_CINSP_ROW 검수완료한 검수는 고치거나 지울 수 없음 (재고가 이미 그 수량대로 움직임)'), 1, 128), '-20045 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    IF NOT 0 AND NEW.RESTOCK_QTY > 0 THEN
        SELECT IFNULL(MAX(RESTOCK_YN), 'N') INTO v_yn FROM RETURN_GRADE WHERE GRADE_CODE = NEW.INSPECTION_GRADE;
        IF v_yn <> 'Y' THEN
            SET @err_msg = IFNULL(SUBSTRING('-20044 ' || ('TRG_CINSP_ROW 다시팔수량은 정상 재고로 되돌리는 등급(정상재고여부 Y)일 때만'), 1, 128), '-20044 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
    END IF;

END//

DROP TRIGGER IF EXISTS `TRG_CINSP_PICKUP_I`//
CREATE TRIGGER `TRG_CINSP_PICKUP_I` BEFORE INSERT ON `CLAIM_INSPECTION` FOR EACH ROW main: BEGIN
    DECLARE v_type VARCHAR(20);
    DECLARE v_claim DECIMAL(20,4);
    DECLARE v_qty DECIMAL(20,4);
    DECLARE v_sum DECIMAL(20,4);
    DECLARE EXIT HANDLER FOR NOT FOUND BEGIN  END;
    
    IF IFNULL(@load_mode, 0) = 1 THEN LEAVE main; END IF;
    SELECT d.SHIPMENT_TYPE, i.CLAIM_ID, i.QUANTITY INTO v_type, v_claim, v_qty
      FROM DISPATCH_ITEM i JOIN DISPATCH d ON d.DISPATCH_ID = i.DISPATCH_ID WHERE i.DISPATCH_ITEM_ID = NEW.DISPATCH_ITEM_ID;
    SELECT QUANTITY INTO v_qty FROM DISPATCH_ITEM WHERE DISPATCH_ITEM_ID = NEW.DISPATCH_ITEM_ID FOR UPDATE;
    IF v_type <> '회수' OR IFNULL(v_claim, -1) <> NEW.CLAIM_ID THEN
        SET @err_msg = IFNULL(SUBSTRING('-20538 ' || ('TRG_CINSP_PICKUP 검수는 이 신청의 회수 상자에 든 상품 줄만'), 1, 128), '-20538 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    SELECT IFNULL(SUM(INSPECTED_QTY), 0) INTO v_sum FROM CLAIM_INSPECTION
     WHERE DISPATCH_ITEM_ID = NEW.DISPATCH_ITEM_ID AND NOT (CLAIM_ID = NEW.CLAIM_ID AND INSPECTION_NO = NEW.INSPECTION_NO);
    IF v_sum + NEW.INSPECTED_QTY > v_qty THEN
        SET @err_msg = IFNULL(SUBSTRING('-20538 ' || ('TRG_CINSP_PICKUP 검수수량 합계(' || (v_sum + NEW.INSPECTED_QTY) || ')가 회수한 개수(' || IFNULL(v_qty, '') || ')보다 많음'), 1, 128), '-20538 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
END//

DROP TRIGGER IF EXISTS `TRG_CINSP_ROW_U`//
CREATE TRIGGER `TRG_CINSP_ROW_U` BEFORE UPDATE ON `CLAIM_INSPECTION` FOR EACH ROW main: BEGIN
    DECLARE v_yn CHAR(1);
    
    IF IFNULL(@load_mode, 0) = 1 THEN LEAVE main; END IF;
    IF (1 OR 0) AND OLD.INSPECTION_STATUS = '검수완료' THEN
        SET @err_msg = IFNULL(SUBSTRING('-20045 ' || ('TRG_CINSP_ROW 검수완료한 검수는 고치거나 지울 수 없음 (재고가 이미 그 수량대로 움직임)'), 1, 128), '-20045 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    IF NOT 0 AND NEW.RESTOCK_QTY > 0 THEN
        SELECT IFNULL(MAX(RESTOCK_YN), 'N') INTO v_yn FROM RETURN_GRADE WHERE GRADE_CODE = NEW.INSPECTION_GRADE;
        IF v_yn <> 'Y' THEN
            SET @err_msg = IFNULL(SUBSTRING('-20044 ' || ('TRG_CINSP_ROW 다시팔수량은 정상 재고로 되돌리는 등급(정상재고여부 Y)일 때만'), 1, 128), '-20044 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
    END IF;

END//

DROP TRIGGER IF EXISTS `TRG_CINSP_PICKUP_U`//
CREATE TRIGGER `TRG_CINSP_PICKUP_U` BEFORE UPDATE ON `CLAIM_INSPECTION` FOR EACH ROW main: BEGIN
    DECLARE v_type VARCHAR(20);
    DECLARE v_claim DECIMAL(20,4);
    DECLARE v_qty DECIMAL(20,4);
    DECLARE v_sum DECIMAL(20,4);
    DECLARE EXIT HANDLER FOR NOT FOUND BEGIN  END;
    IF (NOT (NEW.DISPATCH_ITEM_ID <=> OLD.DISPATCH_ITEM_ID) OR NOT (NEW.INSPECTED_QTY <=> OLD.INSPECTED_QTY)) THEN

    IF IFNULL(@load_mode, 0) = 1 THEN LEAVE main; END IF;
    SELECT d.SHIPMENT_TYPE, i.CLAIM_ID, i.QUANTITY INTO v_type, v_claim, v_qty
      FROM DISPATCH_ITEM i JOIN DISPATCH d ON d.DISPATCH_ID = i.DISPATCH_ID WHERE i.DISPATCH_ITEM_ID = NEW.DISPATCH_ITEM_ID;
    SELECT QUANTITY INTO v_qty FROM DISPATCH_ITEM WHERE DISPATCH_ITEM_ID = NEW.DISPATCH_ITEM_ID FOR UPDATE;
    IF v_type <> '회수' OR IFNULL(v_claim, -1) <> NEW.CLAIM_ID THEN
        SET @err_msg = IFNULL(SUBSTRING('-20538 ' || ('TRG_CINSP_PICKUP 검수는 이 신청의 회수 상자에 든 상품 줄만'), 1, 128), '-20538 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    SELECT IFNULL(SUM(INSPECTED_QTY), 0) INTO v_sum FROM CLAIM_INSPECTION
     WHERE DISPATCH_ITEM_ID = NEW.DISPATCH_ITEM_ID AND NOT (CLAIM_ID = NEW.CLAIM_ID AND INSPECTION_NO = NEW.INSPECTION_NO);
    IF v_sum + NEW.INSPECTED_QTY > v_qty THEN
        SET @err_msg = IFNULL(SUBSTRING('-20538 ' || ('TRG_CINSP_PICKUP 검수수량 합계(' || (v_sum + NEW.INSPECTED_QTY) || ')가 회수한 개수(' || IFNULL(v_qty, '') || ')보다 많음'), 1, 128), '-20538 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    END IF;
END//

DROP TRIGGER IF EXISTS `TRG_CINSP_ROW_D`//
CREATE TRIGGER `TRG_CINSP_ROW_D` BEFORE DELETE ON `CLAIM_INSPECTION` FOR EACH ROW main: BEGIN
    DECLARE v_yn CHAR(1);
    
    IF IFNULL(@load_mode, 0) = 1 THEN LEAVE main; END IF;
    IF (0 OR 1) AND OLD.INSPECTION_STATUS = '검수완료' THEN
        SET @err_msg = IFNULL(SUBSTRING('-20045 ' || ('TRG_CINSP_ROW 검수완료한 검수는 고치거나 지울 수 없음 (재고가 이미 그 수량대로 움직임)'), 1, 128), '-20045 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    IF NOT 1 AND NULL > 0 THEN
        SELECT IFNULL(MAX(RESTOCK_YN), 'N') INTO v_yn FROM RETURN_GRADE WHERE GRADE_CODE = NULL;
        IF v_yn <> 'Y' THEN
            SET @err_msg = IFNULL(SUBSTRING('-20044 ' || ('TRG_CINSP_ROW 다시팔수량은 정상 재고로 되돌리는 등급(정상재고여부 Y)일 때만'), 1, 128), '-20044 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
    END IF;

END//

DELIMITER ;
SET FOREIGN_KEY_CHECKS = 1;

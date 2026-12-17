-- ============================================================================
-- 재고실사상세 (STOCKTAKE_LINE) · 상품 영역
--   어느 실사의 줄인지
-- 가리키는 표 (FK):
--   PRODUCT_ID,OPTION_SEQ → 상품옵션(PRODUCT_OPTION).PRODUCT_ID,OPTION_SEQ   [FKP_SLINE_OPTION]
--   STOCKTAKE_ID → 재고실사(STOCKTAKE).STOCKTAKE_ID   [FKP_SLINE_STOCKTAKE]
--   ADMIN_ID → 관리자(ADMIN).ADMIN_ID   [FKX_SLINE_ADMIN]
-- 이 표를 가리키는 표:
--   비판매재고(NONSALE_STOCK).STOCKTAKE_ID,STOCKTAKE_LINE_NO → STOCKTAKE_ID,STOCKTAKE_LINE_NO   [FKP_NS_SLINE]
--   상품이력(PRODUCT_HISTORY).STOCKTAKE_ID,STOCKTAKE_LINE_NO → STOCKTAKE_ID,STOCKTAKE_LINE_NO   [FKP_PHIST_SLINE]
-- 칸 설명은 각 칸 COMMENT (이름 · 왜 있는지), 규칙은 CHECK·UNIQUE·FK와 아래 트리거. 원본: mmd/상품.mmd
-- ============================================================================
SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs;
SET FOREIGN_KEY_CHECKS = 0;
SET SESSION sql_mode = CONCAT(@@SESSION.sql_mode, ',PIPES_AS_CONCAT');

DROP TABLE IF EXISTS `STOCKTAKE_LINE`;
CREATE TABLE `STOCKTAKE_LINE` (
  `STOCKTAKE_ID` bigint NOT NULL COMMENT '재고실사ID · 어느 실사의 줄인지',
  `STOCKTAKE_LINE_NO` int NOT NULL COMMENT '실사줄번호 · 그 실사의 몇 번째 줄인지',
  `PRODUCT_ID` bigint NOT NULL COMMENT '상품ID · 센 상품',
  `OPTION_SEQ` int NOT NULL COMMENT '옵션번호 · 센 옵션',
  `COUNTED_AT` datetime NOT NULL COMMENT '센일시 · 다 센 때',
  `BOOK_QTY` int NOT NULL COMMENT '그때재고 · 센 순간의 판매 가능 재고 (상품옵션.재고)',
  `UNSHIPPED_QTY` int NOT NULL COMMENT '그때미출고수량 · 센 순간 결제됐지만 아직 상자가 안 나가 선반에 있는 개수 (이걸 빼먹으면 늘 부족으로 나옴)',
  `COUNTED_QTY` int NOT NULL COMMENT '센수량 · 선반에서 실제로 센 개수 (비판매 구역 물건은 빼고)',
  `LINE_STATUS` varchar(20) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '줄상태 · 센완료 / 조정완료 / 조정불필요 / 취소 (CHECK)',
  `ADJUST_REASON` varchar(500) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '조정이유 · 차이가 난 이유 (분실·오입고·파손 등)',
  `ADMIN_ID` varchar(50) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '조정관리자ID · 차이를 승인한 관리자',
  `ADJUSTED_AT` datetime DEFAULT NULL COMMENT '조정일시 · 재고에 반영한 때',
  `CREATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '만든사람 · 이 행을 누가 만들었는지 (문제가 생기면 따라가 보려고)',
  `CREATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '만든일시 · 이 행을 언제 만들었는지',
  `UPDATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '고친사람 · 이 행을 마지막으로 누가 고쳤는지',
  `UPDATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '고친일시 · 이 행을 마지막으로 언제 고쳤는지',
  PRIMARY KEY (`STOCKTAKE_ID`,`STOCKTAKE_LINE_NO`),
  UNIQUE KEY `UQ_SLINE_OPTION` (`STOCKTAKE_ID`,`PRODUCT_ID`,`OPTION_SEQ`),
  KEY `FKP_SLINE_OPTION` (`PRODUCT_ID`,`OPTION_SEQ`),
  KEY `FKX_SLINE_ADMIN` (`ADMIN_ID`),
  CONSTRAINT `FKP_SLINE_OPTION` FOREIGN KEY (`PRODUCT_ID`, `OPTION_SEQ`) REFERENCES `PRODUCT_OPTION` (`PRODUCT_ID`, `OPTION_SEQ`),
  CONSTRAINT `FKP_SLINE_STOCKTAKE` FOREIGN KEY (`STOCKTAKE_ID`) REFERENCES `STOCKTAKE` (`STOCKTAKE_ID`),
  CONSTRAINT `FKX_SLINE_ADMIN` FOREIGN KEY (`ADMIN_ID`) REFERENCES `ADMIN` (`ADMIN_ID`),
  CONSTRAINT `CK_SLINE_QTY` CHECK (((`BOOK_QTY` >= 0) and (`UNSHIPPED_QTY` >= 0) and (`COUNTED_QTY` >= 0))),
  CONSTRAINT `CK_SLINE_STATUS` CHECK (((`LINE_STATUS` in (_utf8mb4'센완료',_utf8mb4'조정완료',_utf8mb4'조정불필요',_utf8mb4'취소')) and ((`LINE_STATUS` <> _utf8mb4'조정불필요') or (`COUNTED_QTY` = (`BOOK_QTY` + `UNSHIPPED_QTY`))) and ((`LINE_STATUS` <> _utf8mb4'조정완료') or ((`COUNTED_QTY` <> (`BOOK_QTY` + `UNSHIPPED_QTY`)) and (`ADJUST_REASON` is not null) and (`ADMIN_ID` is not null) and (`ADJUSTED_AT` is not null)))))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_as_cs COMMENT='재고실사상세';

-- 트리거 2개
DELIMITER //
DROP TRIGGER IF EXISTS `TRG_SLINE_LOCK_U`//
CREATE TRIGGER `TRG_SLINE_LOCK_U` BEFORE UPDATE ON `STOCKTAKE_LINE` FOR EACH ROW main: BEGIN
    
    
    IF IFNULL(@load_mode, 0) = 0 AND OLD.LINE_STATUS IN ('조정완료', '조정불필요') THEN
        SET @err_msg = IFNULL(SUBSTRING('-20413 ' || ('TRG_SLINE_LOCK 차이를 처리한 실사 줄은 고칠 수 없음'), 1, 128), '-20413 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    
    IF 1 AND NEW.LINE_STATUS = '조정완료' AND IFNULL(@load_mode, 0) = 0 THEN
        BEGIN DECLARE v_cnt DECIMAL(20,4);

            SELECT COUNT(*) INTO v_cnt FROM PRODUCT_HISTORY WHERE STOCKTAKE_ID = NEW.STOCKTAKE_ID AND STOCKTAKE_LINE_NO = NEW.STOCKTAKE_LINE_NO;
            IF v_cnt = 0 THEN SET @err_msg = IFNULL(SUBSTRING('-20413 ' || ('TRG_SLINE_LOCK 조정완료 전에 이 줄의 수동조정 상품이력을 먼저 넣어야 함'), 1, 128), '-20413 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg; END IF;
        END;
    END IF;

END//

DROP TRIGGER IF EXISTS `TRG_SLINE_LOCK_D`//
CREATE TRIGGER `TRG_SLINE_LOCK_D` BEFORE DELETE ON `STOCKTAKE_LINE` FOR EACH ROW main: BEGIN
    
    
    IF IFNULL(@load_mode, 0) = 0 AND OLD.LINE_STATUS IN ('조정완료', '조정불필요') THEN
        SET @err_msg = IFNULL(SUBSTRING('-20413 ' || ('TRG_SLINE_LOCK 차이를 처리한 실사 줄은 고칠 수 없음'), 1, 128), '-20413 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    
    IF 0 AND NULL = '조정완료' AND IFNULL(@load_mode, 0) = 0 THEN
        BEGIN DECLARE v_cnt DECIMAL(20,4);

            SELECT COUNT(*) INTO v_cnt FROM PRODUCT_HISTORY WHERE STOCKTAKE_ID = NULL AND STOCKTAKE_LINE_NO = NULL;
            IF v_cnt = 0 THEN SET @err_msg = IFNULL(SUBSTRING('-20413 ' || ('TRG_SLINE_LOCK 조정완료 전에 이 줄의 수동조정 상품이력을 먼저 넣어야 함'), 1, 128), '-20413 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg; END IF;
        END;
    END IF;

END//

DELIMITER ;
SET FOREIGN_KEY_CHECKS = 1;

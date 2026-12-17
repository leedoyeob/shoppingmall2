-- ============================================================================
-- 비판매재고 (NONSALE_STOCK) · 상품 영역
--   같은 이유로 따로 둔 물건 한 묶음 (정상으로 돌리거나 버릴 때까지 추적하려고)
-- 가리키는 표 (FK):
--   PRODUCT_ID,OPTION_SEQ → 상품옵션(PRODUCT_OPTION).PRODUCT_ID,OPTION_SEQ   [FKP_NS_OPTION]
--   RECEIPT_ID,RECEIPT_LINE_NO → 입고상세(STOCK_RECEIPT_LINE).RECEIPT_ID,RECEIPT_LINE_NO   [FKP_NS_RLINE]
--   STOCKTAKE_ID,STOCKTAKE_LINE_NO → 재고실사상세(STOCKTAKE_LINE).STOCKTAKE_ID,STOCKTAKE_LINE_NO   [FKP_NS_SLINE]
--   ADMIN_ID → 관리자(ADMIN).ADMIN_ID   [FKX_NS_ADMIN]
--   CLAIM_ID,INSPECTION_NO → 반품검수(CLAIM_INSPECTION).CLAIM_ID,INSPECTION_NO   [FKX_NS_CINSP]
-- 이 표를 가리키는 표:
--   비판매재고이력(NONSALE_STOCK_HISTORY).NONSALE_STOCK_ID → NONSALE_STOCK_ID   [FKP_NSH_STOCK]
-- 칸 설명은 각 칸 COMMENT (이름 · 왜 있는지), 규칙은 CHECK·UNIQUE·FK와 아래 트리거. 원본: mmd/상품.mmd
-- ============================================================================
SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs;
SET FOREIGN_KEY_CHECKS = 0;
SET SESSION sql_mode = CONCAT(@@SESSION.sql_mode, ',PIPES_AS_CONCAT');

DROP TABLE IF EXISTS `NONSALE_STOCK`;
CREATE TABLE `NONSALE_STOCK` (
  `NONSALE_STOCK_ID` bigint NOT NULL AUTO_INCREMENT COMMENT '비판매재고ID · 같은 이유로 따로 둔 물건 한 묶음 (정상으로 돌리거나 버릴 때까지 추적하려고)',
  `PRODUCT_ID` bigint NOT NULL COMMENT '상품ID · 어느 상품인지',
  `OPTION_SEQ` int NOT NULL COMMENT '옵션번호 · 어느 옵션인지',
  `SOURCE_TYPE` varchar(30) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '생긴이유 · 입고불량 (입고 줄) / 반품불량 (반품검수) / 보관중파손 (연결 없음, 판매 재고에서 뺌) / 실사발견 (실사 줄, 판매 재고에서 뺌) (CHECK)',
  `RECEIPT_ID` bigint DEFAULT NULL COMMENT '입고ID · 입고불량이면 어느 입고인지',
  `RECEIPT_LINE_NO` int DEFAULT NULL COMMENT '입고줄번호 · 그 입고 줄',
  `CLAIM_ID` bigint DEFAULT NULL COMMENT '취소교환반품ID · 반품불량이면 어느 신청인지',
  `INSPECTION_NO` int DEFAULT NULL COMMENT '검수번호 · 그 신청의 검수',
  `STOCKTAKE_ID` bigint DEFAULT NULL COMMENT '재고실사ID · 실사발견이면 어느 실사인지',
  `STOCKTAKE_LINE_NO` int DEFAULT NULL COMMENT '실사줄번호 · 그 실사 줄',
  `REMAIN_QTY` int NOT NULL DEFAULT '0' COMMENT '남은수량 · 지금 남은 개수 (비판매재고이력을 넣을 때 트리거가 맞춤, 직접 못 고침 -20416)',
  `REASON` varchar(500) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '격리이유 · 왜 팔 수 없는지 (얼룩·구성품 빠짐·B급 등)',
  `QUARANTINED_AT` datetime NOT NULL COMMENT '격리일시 · 따로 둔 때',
  `ADMIN_ID` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '등록관리자ID · 따로 두기로 한 관리자',
  `CREATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '만든사람 · 이 행을 누가 만들었는지 (문제가 생기면 따라가 보려고)',
  `CREATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '만든일시 · 이 행을 언제 만들었는지',
  `UPDATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '고친사람 · 이 행을 마지막으로 누가 고쳤는지',
  `UPDATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '고친일시 · 이 행을 마지막으로 언제 고쳤는지',
  PRIMARY KEY (`NONSALE_STOCK_ID`),
  UNIQUE KEY `UX_NS_RLINE` (`RECEIPT_ID`,`RECEIPT_LINE_NO`),
  UNIQUE KEY `UX_NS_INSPECT` (`CLAIM_ID`,`INSPECTION_NO`),
  KEY `FKP_NS_OPTION` (`PRODUCT_ID`,`OPTION_SEQ`),
  KEY `FKP_NS_SLINE` (`STOCKTAKE_ID`,`STOCKTAKE_LINE_NO`),
  KEY `FKX_NS_ADMIN` (`ADMIN_ID`),
  CONSTRAINT `FKP_NS_OPTION` FOREIGN KEY (`PRODUCT_ID`, `OPTION_SEQ`) REFERENCES `PRODUCT_OPTION` (`PRODUCT_ID`, `OPTION_SEQ`),
  CONSTRAINT `FKP_NS_RLINE` FOREIGN KEY (`RECEIPT_ID`, `RECEIPT_LINE_NO`) REFERENCES `STOCK_RECEIPT_LINE` (`RECEIPT_ID`, `RECEIPT_LINE_NO`),
  CONSTRAINT `FKP_NS_SLINE` FOREIGN KEY (`STOCKTAKE_ID`, `STOCKTAKE_LINE_NO`) REFERENCES `STOCKTAKE_LINE` (`STOCKTAKE_ID`, `STOCKTAKE_LINE_NO`),
  CONSTRAINT `FKX_NS_ADMIN` FOREIGN KEY (`ADMIN_ID`) REFERENCES `ADMIN` (`ADMIN_ID`),
  CONSTRAINT `FKX_NS_CINSP` FOREIGN KEY (`CLAIM_ID`, `INSPECTION_NO`) REFERENCES `CLAIM_INSPECTION` (`CLAIM_ID`, `INSPECTION_NO`),
  CONSTRAINT `CK_NS_SOURCE` CHECK (((`REMAIN_QTY` >= 0) and (((`SOURCE_TYPE` = _utf8mb4'입고불량') and (`RECEIPT_ID` is not null) and (`RECEIPT_LINE_NO` is not null) and (`CLAIM_ID` is null) and (`INSPECTION_NO` is null) and (`STOCKTAKE_ID` is null) and (`STOCKTAKE_LINE_NO` is null)) or ((`SOURCE_TYPE` = _utf8mb4'반품불량') and (`RECEIPT_ID` is null) and (`RECEIPT_LINE_NO` is null) and (`CLAIM_ID` is not null) and (`INSPECTION_NO` is not null) and (`STOCKTAKE_ID` is null) and (`STOCKTAKE_LINE_NO` is null)) or ((`SOURCE_TYPE` = _utf8mb4'실사발견') and (`RECEIPT_ID` is null) and (`RECEIPT_LINE_NO` is null) and (`CLAIM_ID` is null) and (`INSPECTION_NO` is null) and (`STOCKTAKE_ID` is not null) and (`STOCKTAKE_LINE_NO` is not null)) or ((`SOURCE_TYPE` = _utf8mb4'보관중파손') and (`RECEIPT_ID` is null) and (`RECEIPT_LINE_NO` is null) and (`CLAIM_ID` is null) and (`INSPECTION_NO` is null) and (`STOCKTAKE_ID` is null) and (`STOCKTAKE_LINE_NO` is null)))))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_as_cs COMMENT='비판매재고';

-- 트리거 2개
DELIMITER //
DROP TRIGGER IF EXISTS `TRG_NS_REMAIN_GUARD_I`//
CREATE TRIGGER `TRG_NS_REMAIN_GUARD_I` BEFORE INSERT ON `NONSALE_STOCK` FOR EACH ROW main: BEGIN
    
    
    IF IFNULL(@load_mode, 0) = 0 AND (IFNULL(@g_nonsale_sync_on, 0) = 0) AND (1 AND NEW.REMAIN_QTY <> 0 OR 0 AND NEW.REMAIN_QTY <> NULL) THEN
        SET @err_msg = IFNULL(SUBSTRING('-20416 ' || ('TRG_NS_REMAIN_GUARD 남은수량은 직접 고치지 않음 (0으로 만들고 비판매재고이력 격리 행을 넣으면 맞춰짐)'), 1, 128), '-20416 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;

END//

DROP TRIGGER IF EXISTS `TRG_NS_REMAIN_GUARD_U`//
CREATE TRIGGER `TRG_NS_REMAIN_GUARD_U` BEFORE UPDATE ON `NONSALE_STOCK` FOR EACH ROW main: BEGIN
    
    IF (NOT (NEW.REMAIN_QTY <=> OLD.REMAIN_QTY)) THEN

    IF IFNULL(@load_mode, 0) = 0 AND (IFNULL(@g_nonsale_sync_on, 0) = 0) AND (0 AND NEW.REMAIN_QTY <> 0 OR 1 AND NEW.REMAIN_QTY <> OLD.REMAIN_QTY) THEN
        SET @err_msg = IFNULL(SUBSTRING('-20416 ' || ('TRG_NS_REMAIN_GUARD 남은수량은 직접 고치지 않음 (0으로 만들고 비판매재고이력 격리 행을 넣으면 맞춰짐)'), 1, 128), '-20416 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;

    END IF;
END//

DELIMITER ;
SET FOREIGN_KEY_CHECKS = 1;

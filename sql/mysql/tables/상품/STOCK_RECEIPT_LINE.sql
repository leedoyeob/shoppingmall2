-- ============================================================================
-- 입고상세 (STOCK_RECEIPT_LINE) · 상품 영역
--   어느 입고의 줄인지
-- 가리키는 표 (FK):
--   PRODUCT_ID,OPTION_SEQ → 상품옵션(PRODUCT_OPTION).PRODUCT_ID,OPTION_SEQ   [FKP_RLINE_OPTION]
--   RECEIPT_ID → 입고(STOCK_RECEIPT).RECEIPT_ID   [FKP_RLINE_RECEIPT]
-- 이 표를 가리키는 표:
--   비판매재고(NONSALE_STOCK).RECEIPT_ID,RECEIPT_LINE_NO → RECEIPT_ID,RECEIPT_LINE_NO   [FKP_NS_RLINE]
--   상품이력(PRODUCT_HISTORY).RECEIPT_ID,RECEIPT_LINE_NO → RECEIPT_ID,RECEIPT_LINE_NO   [FKP_PHIST_RLINE]
-- 칸 설명은 각 칸 COMMENT (이름 · 왜 있는지), 규칙은 CHECK·UNIQUE·FK와 아래 트리거. 원본: mmd/상품.mmd
-- ============================================================================
SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs;
SET FOREIGN_KEY_CHECKS = 0;
SET SESSION sql_mode = CONCAT(@@SESSION.sql_mode, ',PIPES_AS_CONCAT');

DROP TABLE IF EXISTS `STOCK_RECEIPT_LINE`;
CREATE TABLE `STOCK_RECEIPT_LINE` (
  `RECEIPT_ID` bigint NOT NULL COMMENT '입고ID · 어느 입고의 줄인지',
  `RECEIPT_LINE_NO` int NOT NULL COMMENT '입고줄번호 · 그 입고의 몇 번째 줄인지',
  `PRODUCT_ID` bigint NOT NULL COMMENT '상품ID · 들어온 상품',
  `OPTION_SEQ` int NOT NULL COMMENT '옵션번호 · 들어온 옵션',
  `EXPECTED_QTY` int NOT NULL COMMENT '예정수량 · 공급처에 요청한 개수 (덜 온 것을 찾으려고)',
  `ARRIVED_QTY` int DEFAULT NULL COMMENT '도착수량 · 이번에 실제로 도착한 개수',
  `DEFECTIVE_QTY` int NOT NULL DEFAULT '0' COMMENT '불량수량 · 도착한 것 중 불량 (판매 재고로 넣지 않고 비판매재고 입고불량으로)',
  `LINE_STATUS` varchar(20) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '줄상태 · 입고대기 / 검수중 / 입고완료 / 취소 (CHECK)',
  `INSPECTION_MEMO` varchar(500) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '검수메모 · 불량 내용·수량 차이',
  `CREATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '만든사람 · 이 행을 누가 만들었는지 (문제가 생기면 따라가 보려고)',
  `CREATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '만든일시 · 이 행을 언제 만들었는지',
  `UPDATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '고친사람 · 이 행을 마지막으로 누가 고쳤는지',
  `UPDATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '고친일시 · 이 행을 마지막으로 언제 고쳤는지',
  PRIMARY KEY (`RECEIPT_ID`,`RECEIPT_LINE_NO`),
  KEY `FKP_RLINE_OPTION` (`PRODUCT_ID`,`OPTION_SEQ`),
  CONSTRAINT `FKP_RLINE_OPTION` FOREIGN KEY (`PRODUCT_ID`, `OPTION_SEQ`) REFERENCES `PRODUCT_OPTION` (`PRODUCT_ID`, `OPTION_SEQ`),
  CONSTRAINT `FKP_RLINE_RECEIPT` FOREIGN KEY (`RECEIPT_ID`) REFERENCES `STOCK_RECEIPT` (`RECEIPT_ID`),
  CONSTRAINT `CK_RLINE_QTY` CHECK (((`EXPECTED_QTY` >= 0) and (ifnull(`ARRIVED_QTY`,0) >= 0) and (`DEFECTIVE_QTY` >= 0) and (`DEFECTIVE_QTY` <= ifnull(`ARRIVED_QTY`,0)) and ((`LINE_STATUS` <> _utf8mb4'입고완료') or (`ARRIVED_QTY` is not null)))),
  CONSTRAINT `CK_RLINE_STATUS` CHECK ((`LINE_STATUS` in (_utf8mb4'입고대기',_utf8mb4'검수중',_utf8mb4'입고완료',_utf8mb4'취소')))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_as_cs COMMENT='입고상세';

-- 트리거 2개
DELIMITER //
DROP TRIGGER IF EXISTS `TRG_RLINE_LOCK_U`//
CREATE TRIGGER `TRG_RLINE_LOCK_U` BEFORE UPDATE ON `STOCK_RECEIPT_LINE` FOR EACH ROW main: BEGIN
    
    
    IF IFNULL(@load_mode, 0) = 0 AND OLD.LINE_STATUS = '입고완료' THEN
        SET @err_msg = IFNULL(SUBSTRING('-20410 ' || ('TRG_RLINE_LOCK 입고완료 줄은 고치거나 지울 수 없음 (잘못 들어왔으면 새 줄 또는 수동조정)'), 1, 128), '-20410 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;

END//

DROP TRIGGER IF EXISTS `TRG_RLINE_LOCK_D`//
CREATE TRIGGER `TRG_RLINE_LOCK_D` BEFORE DELETE ON `STOCK_RECEIPT_LINE` FOR EACH ROW main: BEGIN
    
    
    IF IFNULL(@load_mode, 0) = 0 AND OLD.LINE_STATUS = '입고완료' THEN
        SET @err_msg = IFNULL(SUBSTRING('-20410 ' || ('TRG_RLINE_LOCK 입고완료 줄은 고치거나 지울 수 없음 (잘못 들어왔으면 새 줄 또는 수동조정)'), 1, 128), '-20410 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;

END//

DELIMITER ;
SET FOREIGN_KEY_CHECKS = 1;

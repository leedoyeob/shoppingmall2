-- ============================================================================
-- 입고 (STOCK_RECEIPT) · 상품 영역
--   공급처에서 물건이 들어오는 일 한 건 (여러 번 나눠 도착할 수 있어 줄은 입고상세에)
-- 가리키는 표 (FK):
--   ADMIN_ID → 관리자(ADMIN).ADMIN_ID   [FKX_RECEIPT_ADMIN]
-- 이 표를 가리키는 표:
--   입고상세(STOCK_RECEIPT_LINE).RECEIPT_ID → RECEIPT_ID   [FKP_RLINE_RECEIPT]
-- 칸 설명은 각 칸 COMMENT (이름 · 왜 있는지), 규칙은 CHECK·UNIQUE·FK와 아래 트리거. 원본: mmd/상품.mmd
-- ============================================================================
SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs;
SET FOREIGN_KEY_CHECKS = 0;
SET SESSION sql_mode = CONCAT(@@SESSION.sql_mode, ',PIPES_AS_CONCAT');

DROP TABLE IF EXISTS `STOCK_RECEIPT`;
CREATE TABLE `STOCK_RECEIPT` (
  `RECEIPT_ID` bigint NOT NULL AUTO_INCREMENT COMMENT '입고ID · 공급처에서 물건이 들어오는 일 한 건 (여러 번 나눠 도착할 수 있어 줄은 입고상세에)',
  `RECEIPT_NO` varchar(30) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '입고번호 · 관리자 화면·공급처와 부르는 번호',
  `SUPPLIER_NAME` varchar(100) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '공급처 · 어디서 들어오는지 (공급처 표가 없어 그때 이름을 글자로)',
  `EXPECTED_AT` datetime DEFAULT NULL COMMENT '입고예정일 · 공급처가 약속한 날 (늦는 입고를 찾으려고)',
  `RECEIPT_STATUS` varchar(20) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '입고상태 · 입고예정 / 부분입고 / 입고완료 / 취소 (CHECK)',
  `COMPLETED_AT` datetime DEFAULT NULL COMMENT '입고완료일시 · 모든 줄을 끝낸 때',
  `ADMIN_ID` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '담당관리자ID · 입고를 맡은 관리자',
  `MEMO` varchar(500) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '메모 · 늦은 이유·수량 차이 같은 내용',
  `CREATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '만든사람 · 이 행을 누가 만들었는지 (문제가 생기면 따라가 보려고)',
  `CREATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '만든일시 · 이 행을 언제 만들었는지',
  `UPDATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '고친사람 · 이 행을 마지막으로 누가 고쳤는지',
  `UPDATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '고친일시 · 이 행을 마지막으로 언제 고쳤는지',
  PRIMARY KEY (`RECEIPT_ID`),
  UNIQUE KEY `UQ_RECEIPT_NO` (`RECEIPT_NO`),
  KEY `FKX_RECEIPT_ADMIN` (`ADMIN_ID`),
  CONSTRAINT `FKX_RECEIPT_ADMIN` FOREIGN KEY (`ADMIN_ID`) REFERENCES `ADMIN` (`ADMIN_ID`),
  CONSTRAINT `CK_RECEIPT_STATUS` CHECK (((`RECEIPT_STATUS` in (_utf8mb4'입고예정',_utf8mb4'부분입고',_utf8mb4'입고완료',_utf8mb4'취소')) and ((`RECEIPT_STATUS` <> _utf8mb4'입고완료') or (`COMPLETED_AT` is not null))))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_as_cs COMMENT='입고';

-- 트리거 1개
DELIMITER //
DROP TRIGGER IF EXISTS `TRG_RECEIPT_DONE`//
CREATE TRIGGER `TRG_RECEIPT_DONE` BEFORE UPDATE ON `STOCK_RECEIPT` FOR EACH ROW main: BEGIN
    DECLARE v_cnt DECIMAL(20,4);
    IF (NOT (NEW.RECEIPT_STATUS <=> OLD.RECEIPT_STATUS)) AND (NEW.RECEIPT_STATUS IN ('입고완료', '취소')) THEN

    IF IFNULL(@load_mode, 0) = 1 THEN LEAVE main; END IF;
    IF NEW.RECEIPT_STATUS = '입고완료' THEN
        SELECT COUNT(*) INTO v_cnt FROM STOCK_RECEIPT_LINE WHERE RECEIPT_ID = NEW.RECEIPT_ID AND LINE_STATUS NOT IN ('입고완료', '취소');
    ELSE
        SELECT COUNT(*) INTO v_cnt FROM STOCK_RECEIPT_LINE WHERE RECEIPT_ID = NEW.RECEIPT_ID AND LINE_STATUS = '입고완료';
    END IF;
    IF v_cnt > 0 THEN
        SET @err_msg = IFNULL(SUBSTRING('-20411 ' || ('TRG_RECEIPT_DONE 입고완료는 모든 줄이 입고완료·취소일 때만, 입고 취소는 입고완료 줄이 없을 때만'), 1, 128), '-20411 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;

    END IF;
END//

DELIMITER ;
SET FOREIGN_KEY_CHECKS = 1;

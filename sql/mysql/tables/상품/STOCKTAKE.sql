-- ============================================================================
-- 재고실사 (STOCKTAKE) · 상품 영역
--   선반을 세는 작업 한 번 (옵션마다 줄은 재고실사상세에)
-- 가리키는 표 (FK):
--   ADMIN_ID → 관리자(ADMIN).ADMIN_ID   [FKX_STAKE_ADMIN]
-- 이 표를 가리키는 표:
--   재고실사상세(STOCKTAKE_LINE).STOCKTAKE_ID → STOCKTAKE_ID   [FKP_SLINE_STOCKTAKE]
-- 칸 설명은 각 칸 COMMENT (이름 · 왜 있는지), 규칙은 CHECK·UNIQUE·FK와 아래 트리거. 원본: mmd/상품.mmd
-- ============================================================================
SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs;
SET FOREIGN_KEY_CHECKS = 0;
SET SESSION sql_mode = CONCAT(@@SESSION.sql_mode, ',PIPES_AS_CONCAT');

DROP TABLE IF EXISTS `STOCKTAKE`;
CREATE TABLE `STOCKTAKE` (
  `STOCKTAKE_ID` bigint NOT NULL AUTO_INCREMENT COMMENT '재고실사ID · 선반을 세는 작업 한 번 (옵션마다 줄은 재고실사상세에)',
  `STOCKTAKE_NO` varchar(30) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '실사번호 · 관리자 화면에서 부르는 번호',
  `STARTED_AT` datetime NOT NULL COMMENT '시작일시 · 세기 시작한 때',
  `COMPLETED_AT` datetime DEFAULT NULL COMMENT '끝일시 · 다 센 때',
  `STOCKTAKE_STATUS` varchar(20) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '실사상태 · 진행중 / 완료 / 취소 (CHECK)',
  `ADMIN_ID` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '담당관리자ID · 실사를 맡은 관리자',
  `MEMO` varchar(500) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '메모 · 센 범위·이유 (예 월말 전체, 반품 많은 옵션만)',
  `CREATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '만든사람 · 이 행을 누가 만들었는지 (문제가 생기면 따라가 보려고)',
  `CREATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '만든일시 · 이 행을 언제 만들었는지',
  `UPDATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '고친사람 · 이 행을 마지막으로 누가 고쳤는지',
  `UPDATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '고친일시 · 이 행을 마지막으로 언제 고쳤는지',
  PRIMARY KEY (`STOCKTAKE_ID`),
  UNIQUE KEY `UQ_STOCKTAKE_NO` (`STOCKTAKE_NO`),
  KEY `FKX_STAKE_ADMIN` (`ADMIN_ID`),
  CONSTRAINT `FKX_STAKE_ADMIN` FOREIGN KEY (`ADMIN_ID`) REFERENCES `ADMIN` (`ADMIN_ID`),
  CONSTRAINT `CK_STOCKTAKE_STATUS` CHECK (((`STOCKTAKE_STATUS` in (_utf8mb4'진행중',_utf8mb4'완료',_utf8mb4'취소')) and ((`STOCKTAKE_STATUS` <> _utf8mb4'완료') or (`COMPLETED_AT` is not null))))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_as_cs COMMENT='재고실사';

-- 트리거 1개
DELIMITER //
DROP TRIGGER IF EXISTS `TRG_STOCKTAKE_DONE`//
CREATE TRIGGER `TRG_STOCKTAKE_DONE` BEFORE UPDATE ON `STOCKTAKE` FOR EACH ROW main: BEGIN
    DECLARE v_cnt DECIMAL(20,4);
    IF (NOT (NEW.STOCKTAKE_STATUS <=> OLD.STOCKTAKE_STATUS)) AND (NEW.STOCKTAKE_STATUS = '완료') THEN

    IF IFNULL(@load_mode, 0) = 1 THEN LEAVE main; END IF;
    SELECT COUNT(*) INTO v_cnt FROM STOCKTAKE_LINE WHERE STOCKTAKE_ID = NEW.STOCKTAKE_ID AND LINE_STATUS NOT IN ('조정완료', '조정불필요', '취소');
    IF v_cnt > 0 THEN SET @err_msg = IFNULL(SUBSTRING('-20412 ' || ('TRG_STOCKTAKE_DONE 차이를 처리하지 않은 줄이 있어 실사를 끝낼 수 없음'), 1, 128), '-20412 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg; END IF;

    END IF;
END//

DELIMITER ;
SET FOREIGN_KEY_CHECKS = 1;

-- ============================================================================
-- 택배계약 (CARRIER_CONTRACT) · 배송 영역
--   택배사와 맺은 계약 한 건
-- 가리키는 표 (FK):
--   CARRIER_CODE → 택배사(CARRIER).CARRIER_CODE   [FK_CONTRACT_CARRIER]
-- 칸 설명은 각 칸 COMMENT (이름 · 왜 있는지), 규칙은 CHECK·UNIQUE·FK와 아래 트리거. 원본: mmd/배송.mmd
-- ============================================================================
SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs;
SET FOREIGN_KEY_CHECKS = 0;
SET SESSION sql_mode = CONCAT(@@SESSION.sql_mode, ',PIPES_AS_CONCAT');

DROP TABLE IF EXISTS `CARRIER_CONTRACT`;
CREATE TABLE `CARRIER_CONTRACT` (
  `CONTRACT_ID` bigint NOT NULL AUTO_INCREMENT COMMENT '택배계약ID · 택배사와 맺은 계약 한 건',
  `CARRIER_CODE` varchar(10) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '택배사코드 · 어느 택배사와의 계약인지',
  `START_DATE` datetime NOT NULL COMMENT '계약시작일 · 이날부터 이 조건으로 보냄',
  `END_DATE` datetime DEFAULT NULL COMMENT '계약끝일 · 이날까지 이 조건',
  `BOX_FARE` bigint NOT NULL COMMENT '상자당운임 · 기본 크기 상자 하나를 보낼 때 택배사에 내는 돈 (고객이 낸 배송비와 비교해 배송에서 남는지 보려고)',
  `PICKUP_FARE` bigint NOT NULL COMMENT '회수운임 · 반품·교환 상자를 고객 집에서 가져올 때 내는 돈',
  `JEJU_EXTRA_FARE` bigint NOT NULL DEFAULT '0' COMMENT '제주추가운임 · 제주로 보낼 때 택배사가 더 받는 돈',
  `ISLAND_EXTRA_FARE` bigint NOT NULL DEFAULT '0' COMMENT '도서산간추가운임 · 울릉 같은 섬·산간으로 보낼 때 더 받는 돈',
  `PICKUP_CUTOFF` varchar(5) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '집하마감시각 · 이 시각 전에 넘긴 상자는 그날 가져감 (고객에게 약속할 발송일을 정하는 기준)',
  `PICKUP_VISIT_DAYS` int NOT NULL COMMENT '회수방문일수 · 회수를 요청하면 며칠 안에 고객 집에 가는지 (반품 신청한 고객에게 언제 가지러 오는지 안내하려고)',
  `LOSS_LIMIT` bigint NOT NULL COMMENT '분실보상한도 · 상자를 잃어버리거나 부쉈을 때 택배사가 물어 주는 최대 금액 (배송문제 처리 때 얼마까지 받을 수 있는지)',
  `SETTLE_CYCLE` varchar(10) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '정산주기 · 운임을 언제 묶어서 내는지 (기타비용에 택배운임을 넣는 때)',
  `MANAGER_NAME` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '담당자이름 · 집하 누락·분실이 생겼을 때 바로 연락할 택배 영업소 담당자',
  `MANAGER_PHONE` varchar(20) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '담당자연락처 · 그 담당자 번호',
  `MEMO` varchar(500) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '계약메모 · 위 칸에 없는 조건 (예 부피 큰 상자 추가 운임)',
  `CREATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '만든사람 · 이 행을 누가 만들었는지 (문제가 생기면 따라가 보려고)',
  `CREATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '만든일시 · 이 행을 언제 만들었는지',
  `UPDATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '고친사람 · 이 행을 마지막으로 누가 고쳤는지',
  `UPDATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '고친일시 · 이 행을 마지막으로 언제 고쳤는지',
  PRIMARY KEY (`CONTRACT_ID`),
  KEY `IX_CONTRACT_CARRIER` (`CARRIER_CODE`,`START_DATE`),
  CONSTRAINT `FK_CONTRACT_CARRIER` FOREIGN KEY (`CARRIER_CODE`) REFERENCES `CARRIER` (`CARRIER_CODE`),
  CONSTRAINT `CK_CONTRACT_CUTOFF` CHECK (regexp_like(`PICKUP_CUTOFF`,_utf8mb4'^([01][0-9]|2[0-3]):[0-5][0-9]$')),
  CONSTRAINT `CK_CONTRACT_DAY` CHECK (((`START_DATE` = cast(`START_DATE` as date)) and ((`END_DATE` is null) or (`END_DATE` = cast(`END_DATE` as date))))),
  CONSTRAINT `CK_CONTRACT_FARE` CHECK (((`BOX_FARE` >= 0) and (`PICKUP_FARE` >= 0) and (`JEJU_EXTRA_FARE` >= 0) and (`ISLAND_EXTRA_FARE` >= 0) and (`LOSS_LIMIT` >= 0))),
  CONSTRAINT `CK_CONTRACT_PERIOD` CHECK (((`END_DATE` is null) or (`END_DATE` >= `START_DATE`))),
  CONSTRAINT `CK_CONTRACT_PHONE` CHECK (regexp_like(`MANAGER_PHONE`,_utf8mb4'^[0-9-]+$')),
  CONSTRAINT `CK_CONTRACT_SETTLE` CHECK ((`SETTLE_CYCLE` in (_utf8mb4'월말',_utf8mb4'보름'))),
  CONSTRAINT `CK_CONTRACT_VISIT` CHECK ((`PICKUP_VISIT_DAYS` >= 1))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_as_cs COMMENT='택배계약';

-- 트리거 4개
DELIMITER //
DROP TRIGGER IF EXISTS `TRG_CONTRACT_ROW_I`//
CREATE TRIGGER `TRG_CONTRACT_ROW_I` BEFORE INSERT ON `CARRIER_CONTRACT` FOR EACH ROW main: BEGIN
    DECLARE v_type VARCHAR(10);
    DECLARE EXIT HANDLER FOR NOT FOUND BEGIN  END;
    
    SELECT CARRIER_TYPE INTO v_type FROM CARRIER WHERE CARRIER_CODE = NEW.CARRIER_CODE FOR UPDATE;
    IF v_type <> '택배' THEN
        SET @err_msg = IFNULL(SUBSTRING('-20143 ' || ('TRG_CONTRACT_ROW 택배계약: 퀵업체는 계약을 넣지 않음 (택배 구분 택배사만)'), 1, 128), '-20143 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
END//

DROP TRIGGER IF EXISTS `TRG_CONTRACT_OVERLAP_I`//
CREATE TRIGGER `TRG_CONTRACT_OVERLAP_I` AFTER INSERT ON `CARRIER_CONTRACT` FOR EACH ROW main: BEGIN
    DECLARE v_cnt DECIMAL(20,4);
    
    SELECT COUNT(*) INTO v_cnt FROM CARRIER_CONTRACT A JOIN CARRIER_CONTRACT B
        ON A.CARRIER_CODE = B.CARRIER_CODE AND A.CONTRACT_ID < B.CONTRACT_ID
       AND A.START_DATE <= IFNULL(B.END_DATE, DATE '9999-12-31') AND B.START_DATE <= IFNULL(A.END_DATE, DATE '9999-12-31');
    IF v_cnt > 0 THEN
        SET @err_msg = IFNULL(SUBSTRING('-20144 ' || ('TRG_CONTRACT_OVERLAP 택배계약: 같은 택배사의 계약 기간이 겹침 (예전 계약의 계약끝일을 먼저 정해야 함)'), 1, 128), '-20144 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;

END//

DROP TRIGGER IF EXISTS `TRG_CONTRACT_ROW_U`//
CREATE TRIGGER `TRG_CONTRACT_ROW_U` BEFORE UPDATE ON `CARRIER_CONTRACT` FOR EACH ROW main: BEGIN
    DECLARE v_type VARCHAR(10);
    DECLARE EXIT HANDLER FOR NOT FOUND BEGIN  END;
    IF (NOT (NEW.CARRIER_CODE <=> OLD.CARRIER_CODE) OR NOT (NEW.START_DATE <=> OLD.START_DATE) OR NOT (NEW.END_DATE <=> OLD.END_DATE)) THEN

    SELECT CARRIER_TYPE INTO v_type FROM CARRIER WHERE CARRIER_CODE = NEW.CARRIER_CODE FOR UPDATE;
    IF v_type <> '택배' THEN
        SET @err_msg = IFNULL(SUBSTRING('-20143 ' || ('TRG_CONTRACT_ROW 택배계약: 퀵업체는 계약을 넣지 않음 (택배 구분 택배사만)'), 1, 128), '-20143 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    END IF;
END//

DROP TRIGGER IF EXISTS `TRG_CONTRACT_OVERLAP_U`//
CREATE TRIGGER `TRG_CONTRACT_OVERLAP_U` AFTER UPDATE ON `CARRIER_CONTRACT` FOR EACH ROW main: BEGIN
    DECLARE v_cnt DECIMAL(20,4);
    IF (NOT (NEW.CARRIER_CODE <=> OLD.CARRIER_CODE) OR NOT (NEW.START_DATE <=> OLD.START_DATE) OR NOT (NEW.END_DATE <=> OLD.END_DATE)) THEN

    SELECT COUNT(*) INTO v_cnt FROM CARRIER_CONTRACT A JOIN CARRIER_CONTRACT B
        ON A.CARRIER_CODE = B.CARRIER_CODE AND A.CONTRACT_ID < B.CONTRACT_ID
       AND A.START_DATE <= IFNULL(B.END_DATE, DATE '9999-12-31') AND B.START_DATE <= IFNULL(A.END_DATE, DATE '9999-12-31');
    IF v_cnt > 0 THEN
        SET @err_msg = IFNULL(SUBSTRING('-20144 ' || ('TRG_CONTRACT_OVERLAP 택배계약: 같은 택배사의 계약 기간이 겹침 (예전 계약의 계약끝일을 먼저 정해야 함)'), 1, 128), '-20144 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;

    END IF;
END//

DELIMITER ;
SET FOREIGN_KEY_CHECKS = 1;

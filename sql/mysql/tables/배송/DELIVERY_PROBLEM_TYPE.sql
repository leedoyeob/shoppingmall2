-- ============================================================================
-- 배송문제유형 (DELIVERY_PROBLEM_TYPE) · 배송 영역
--   배송 문제 종류 번호 (택배사 오류 코드와 맞추기 쉽게 영문)
-- 이 표를 가리키는 표:
--   배송문제(DELIVERY_PROBLEM).PROBLEM_TYPE_CODE → PROBLEM_TYPE_CODE   [FK_DP_TYPE]
--   배송문제처리단계(DELIVERY_PROBLEM_STEP).PROBLEM_TYPE_CODE → PROBLEM_TYPE_CODE   [FK_DPS_TYPE]
-- 칸 설명은 각 칸 COMMENT (이름 · 왜 있는지), 규칙은 CHECK·UNIQUE·FK와 아래 트리거. 원본: mmd/배송.mmd
-- ============================================================================
SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs;
SET FOREIGN_KEY_CHECKS = 0;
SET SESSION sql_mode = CONCAT(@@SESSION.sql_mode, ',PIPES_AS_CONCAT');

DROP TABLE IF EXISTS `DELIVERY_PROBLEM_TYPE`;
CREATE TABLE `DELIVERY_PROBLEM_TYPE` (
  `PROBLEM_TYPE_CODE` varchar(30) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '문제종류코드 · 배송 문제 종류 번호 (택배사 오류 코드와 맞추기 쉽게 영문)',
  `PROBLEM_TYPE_NAME` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '문제종류이름 · 수취인 부재·파손 같은 이름',
  `CATEGORY` varchar(20) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '큰분류 · 수취인·주소·물류·상품·시스템 중 어디 문제인지',
  `SCOPE` varchar(10) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '문제범위 · 상자 전체 문제인지 상품 하나 문제인지',
  `NEEDS_RESEND_YN` char(1) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '다시보내야하나 · 이 문제가 나면 다시 보내야 하는 종류인지 (안 보낸 건을 찾으려고)',
  `DEFAULT_RESPONSIBLE` varchar(20) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '기본책임 · 보통 누구 책임인지 (고객·판매자·택배사)',
  `BEFORE_SHIP_YN` char(1) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '발송전가능여부 · 보내기 전에도 생길 수 있는 문제인지 (주소 오류 등)',
  `USE_YN` char(1) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '사용여부 · 더 쓰지 않는 종류를 지우지 않고 멈추려고',
  `CREATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '만든사람 · 이 행을 누가 만들었는지 (문제가 생기면 따라가 보려고)',
  `CREATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '만든일시 · 이 행을 언제 만들었는지',
  `UPDATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '고친사람 · 이 행을 마지막으로 누가 고쳤는지',
  `UPDATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '고친일시 · 이 행을 마지막으로 언제 고쳤는지',
  PRIMARY KEY (`PROBLEM_TYPE_CODE`),
  UNIQUE KEY `UQ_DPT_NAME` (`PROBLEM_TYPE_NAME`),
  CONSTRAINT `CK_DPT_CATEGORY` CHECK ((`CATEGORY` in (_utf8mb4'수취인',_utf8mb4'주소',_utf8mb4'물류',_utf8mb4'상품',_utf8mb4'시스템'))),
  CONSTRAINT `CK_DPT_RESP` CHECK (((`DEFAULT_RESPONSIBLE` is null) or (`DEFAULT_RESPONSIBLE` in (_utf8mb4'고객',_utf8mb4'판매자',_utf8mb4'택배사')))),
  CONSTRAINT `CK_DPT_SCOPE` CHECK ((`SCOPE` in (_utf8mb4'상자',_utf8mb4'상품'))),
  CONSTRAINT `CK_DPT_YN` CHECK (((`NEEDS_RESEND_YN` in (_utf8mb4'Y',_utf8mb4'N')) and (`USE_YN` in (_utf8mb4'Y',_utf8mb4'N')) and (`BEFORE_SHIP_YN` in (_utf8mb4'Y',_utf8mb4'N'))))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_as_cs COMMENT='배송문제유형';

-- 트리거 1개
DELIMITER //
DROP TRIGGER IF EXISTS `TRG_DPT_LOCK`//
CREATE TRIGGER `TRG_DPT_LOCK` BEFORE UPDATE ON `DELIVERY_PROBLEM_TYPE` FOR EACH ROW main: BEGIN
    DECLARE v_n DECIMAL(20,4);
    IF (NOT (NEW.PROBLEM_TYPE_NAME <=> OLD.PROBLEM_TYPE_NAME) OR NOT (NEW.CATEGORY <=> OLD.CATEGORY) OR NOT (NEW.SCOPE <=> OLD.SCOPE)) THEN

    IF (IFNULL(@delivery_load, 0) = 1) THEN LEAVE main; END IF;
    IF NEW.PROBLEM_TYPE_NAME = OLD.PROBLEM_TYPE_NAME AND NEW.CATEGORY = OLD.CATEGORY AND NEW.SCOPE = OLD.SCOPE THEN LEAVE main; END IF;
    SELECT COUNT(*) INTO v_n FROM DELIVERY_PROBLEM WHERE PROBLEM_TYPE_CODE = OLD.PROBLEM_TYPE_CODE;
    IF v_n > 0 THEN
        SET @err_msg = IFNULL(SUBSTRING('-20146 ' || ('TRG_DPT_LOCK 이미 쓴 문제 유형은 이름·큰분류·범위를 못 바꿈 (예전 문제의 뜻이 바뀜, 새 코드를 만들고 이 코드는 사용여부 N)'), 1, 128), '-20146 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;

    END IF;
END//

DELIMITER ;
SET FOREIGN_KEY_CHECKS = 1;

-- ============================================================================
-- 계좌인증이력 (ACCOUNT_VERIFY_HISTORY) · 회원 영역
--   계좌 확인 과정에서 일어난 일 한 건 (확인 과정을 증명하려고)
-- 가리키는 표 (FK):
--   ACCOUNT_VERIFY_ID → 계좌인증요청(ACCOUNT_VERIFICATION).ACCOUNT_VERIFY_ID   [FKM_AVH_REQUEST]
-- 칸 설명은 각 칸 COMMENT (이름 · 왜 있는지), 규칙은 CHECK·UNIQUE·FK와 아래 트리거. 원본: mmd/회원.mmd
-- ============================================================================
SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs;
SET FOREIGN_KEY_CHECKS = 0;
SET SESSION sql_mode = CONCAT(@@SESSION.sql_mode, ',PIPES_AS_CONCAT');

DROP TABLE IF EXISTS `ACCOUNT_VERIFY_HISTORY`;
CREATE TABLE `ACCOUNT_VERIFY_HISTORY` (
  `ACCOUNT_VERIFY_HISTORY_ID` bigint NOT NULL AUTO_INCREMENT COMMENT '계좌인증기록ID · 계좌 확인 과정에서 일어난 일 한 건 (확인 과정을 증명하려고)',
  `ACCOUNT_VERIFY_ID` bigint NOT NULL COMMENT '계좌인증요청ID · 어느 확인 요청인지',
  `EVENT_TYPE` varchar(30) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '일어난일 · 요청·송금·코드 입력·성공·실패·만료·취소',
  `BEFORE_STATUS` varchar(20) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '바뀌기전상태 · 바뀌기 전 확인 상태',
  `AFTER_STATUS` varchar(20) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '바뀐후상태 · 바뀐 뒤 확인 상태',
  `ATTEMPT_NO` int DEFAULT NULL COMMENT '입력차례 · 몇 번째 코드 입력인지',
  `RESULT` varchar(20) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '결과 · 성공·실패',
  `FAIL_REASON_CODE` varchar(30) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '실패이유 · 코드 틀림·만료 등',
  `ACTOR_TYPE` varchar(20) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '누가 · 회원·비회원·시스템·관리자·은행 중 누가',
  `ACCESS_IP` varchar(45) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '접속IP · 어디서 했는지',
  `PROVIDER_RESPONSE_ID` varchar(100) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '은행응답번호 · 은행 쪽 응답 번호',
  `OCCURRED_AT` datetime NOT NULL COMMENT '일어난일시 · 언제',
  `CREATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '만든사람 · 이 행을 누가 만들었는지 (문제가 생기면 따라가 보려고)',
  `CREATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '만든일시 · 이 행을 언제 만들었는지',
  `UPDATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '고친사람 · 이 행을 마지막으로 누가 고쳤는지',
  `UPDATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '고친일시 · 이 행을 마지막으로 언제 고쳤는지',
  PRIMARY KEY (`ACCOUNT_VERIFY_HISTORY_ID`),
  KEY `IX_AVH_REQUEST` (`ACCOUNT_VERIFY_ID`,`OCCURRED_AT`),
  CONSTRAINT `FKM_AVH_REQUEST` FOREIGN KEY (`ACCOUNT_VERIFY_ID`) REFERENCES `ACCOUNT_VERIFICATION` (`ACCOUNT_VERIFY_ID`),
  CONSTRAINT `CK_AVH_VALUES` CHECK (((`EVENT_TYPE` in (_utf8mb4'요청',_utf8mb4'송금완료',_utf8mb4'코드입력',_utf8mb4'인증성공',_utf8mb4'인증실패',_utf8mb4'만료',_utf8mb4'취소')) and (`AFTER_STATUS` in (_utf8mb4'요청',_utf8mb4'송금완료',_utf8mb4'인증완료',_utf8mb4'실패',_utf8mb4'만료',_utf8mb4'취소')) and (`RESULT` in (_utf8mb4'성공',_utf8mb4'실패')) and ((`RESULT` = _utf8mb4'성공') or (`FAIL_REASON_CODE` is not null)) and (`ACTOR_TYPE` in (_utf8mb4'회원',_utf8mb4'비회원',_utf8mb4'시스템',_utf8mb4'관리자',_utf8mb4'인증기관')) and ((`ATTEMPT_NO` is null) or (`ATTEMPT_NO` >= 1))))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_as_cs COMMENT='계좌인증이력';

-- 트리거 3개
DELIMITER //
DROP TRIGGER IF EXISTS `TRG_AVH_GUARD_I`//
CREATE TRIGGER `TRG_AVH_GUARD_I` BEFORE INSERT ON `ACCOUNT_VERIFY_HISTORY` FOR EACH ROW main: BEGIN
    DECLARE v_status VARCHAR(20);
    DECLARE EXIT HANDLER FOR NOT FOUND BEGIN  END;
    
    IF 0 OR 0 THEN
        SET @err_msg = IFNULL(SUBSTRING('-20311 ' || ('TRG_AVH_GUARD 계좌인증이력은 고치거나 지우지 않음 (append-only)'), 1, 128), '-20311 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    SELECT VERIFY_STATUS INTO v_status FROM ACCOUNT_VERIFICATION WHERE ACCOUNT_VERIFY_ID = NEW.ACCOUNT_VERIFY_ID;
    IF v_status <> NEW.AFTER_STATUS THEN
        SET @err_msg = IFNULL(SUBSTRING('-20312 ' || ('TRG_AVH_GUARD 변경후상태가 인증 요청의 지금 상태와 다름 (요청 상태 변경과 이력은 한 트랜잭션)'), 1, 128), '-20312 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
END//

DROP TRIGGER IF EXISTS `TRG_AVH_GUARD_U`//
CREATE TRIGGER `TRG_AVH_GUARD_U` BEFORE UPDATE ON `ACCOUNT_VERIFY_HISTORY` FOR EACH ROW main: BEGIN
    DECLARE v_status VARCHAR(20);
    DECLARE EXIT HANDLER FOR NOT FOUND BEGIN  END;
    
    IF 1 OR 0 THEN
        SET @err_msg = IFNULL(SUBSTRING('-20311 ' || ('TRG_AVH_GUARD 계좌인증이력은 고치거나 지우지 않음 (append-only)'), 1, 128), '-20311 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    SELECT VERIFY_STATUS INTO v_status FROM ACCOUNT_VERIFICATION WHERE ACCOUNT_VERIFY_ID = NEW.ACCOUNT_VERIFY_ID;
    IF v_status <> NEW.AFTER_STATUS THEN
        SET @err_msg = IFNULL(SUBSTRING('-20312 ' || ('TRG_AVH_GUARD 변경후상태가 인증 요청의 지금 상태와 다름 (요청 상태 변경과 이력은 한 트랜잭션)'), 1, 128), '-20312 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
END//

DROP TRIGGER IF EXISTS `TRG_AVH_GUARD_D`//
CREATE TRIGGER `TRG_AVH_GUARD_D` BEFORE DELETE ON `ACCOUNT_VERIFY_HISTORY` FOR EACH ROW main: BEGIN
    DECLARE v_status VARCHAR(20);
    DECLARE EXIT HANDLER FOR NOT FOUND BEGIN  END;
    
    IF 0 OR 1 THEN
        SET @err_msg = IFNULL(SUBSTRING('-20311 ' || ('TRG_AVH_GUARD 계좌인증이력은 고치거나 지우지 않음 (append-only)'), 1, 128), '-20311 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    SELECT VERIFY_STATUS INTO v_status FROM ACCOUNT_VERIFICATION WHERE ACCOUNT_VERIFY_ID = NULL;
    IF v_status <> NULL THEN
        SET @err_msg = IFNULL(SUBSTRING('-20312 ' || ('TRG_AVH_GUARD 변경후상태가 인증 요청의 지금 상태와 다름 (요청 상태 변경과 이력은 한 트랜잭션)'), 1, 128), '-20312 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
END//

DELIMITER ;
SET FOREIGN_KEY_CHECKS = 1;

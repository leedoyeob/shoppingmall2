-- ============================================================================
-- 로그인이력 (LOGIN_HISTORY) · 회원 영역
--   로그인을 한 번 시도한 기록 (남이 맞혀 보는 시도·낯선 기기를 찾으려고)
-- 가리키는 표 (FK):
--   MEMBER_ID → 회원(MEMBER).MEMBER_ID   [FKM_LOGIN_MEMBER]
-- 칸 설명은 각 칸 COMMENT (이름 · 왜 있는지), 규칙은 CHECK·UNIQUE·FK와 아래 트리거. 원본: mmd/회원.mmd
-- ============================================================================
SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs;
SET FOREIGN_KEY_CHECKS = 0;
SET SESSION sql_mode = CONCAT(@@SESSION.sql_mode, ',PIPES_AS_CONCAT');

DROP TABLE IF EXISTS `LOGIN_HISTORY`;
CREATE TABLE `LOGIN_HISTORY` (
  `LOGIN_HISTORY_ID` bigint NOT NULL AUTO_INCREMENT COMMENT '로그인기록ID · 로그인을 한 번 시도한 기록 (남이 맞혀 보는 시도·낯선 기기를 찾으려고)',
  `MEMBER_ID` bigint NOT NULL COMMENT '회원ID · 로그인한 회원',
  `LOGIN_AT` datetime NOT NULL COMMENT '시도일시 · 로그인을 시도한 때',
  `LOGIN_METHOD` varchar(10) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '로그인방법 · 아이디인지 카카오·네이버 등인지',
  `LOGIN_SUCCESS_YN` char(1) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '성공여부 · 성공했는지',
  `FAIL_REASON` varchar(20) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '실패이유 · 비밀번호 틀림·잠김·휴면 등',
  `ACCESS_IP` varchar(45) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '접속IP · 평소와 다른 곳에서 접속했는지 보려고',
  `USER_AGENT` varchar(500) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '기기정보 · 처음 보는 기기면 알려 주려고',
  `CREATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '만든사람 · 이 행을 누가 만들었는지 (문제가 생기면 따라가 보려고)',
  `CREATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '만든일시 · 이 행을 언제 만들었는지',
  `UPDATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '고친사람 · 이 행을 마지막으로 누가 고쳤는지',
  `UPDATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '고친일시 · 이 행을 마지막으로 언제 고쳤는지',
  PRIMARY KEY (`LOGIN_HISTORY_ID`),
  KEY `IX_LOGIN_MEMBER` (`MEMBER_ID`,`LOGIN_AT`),
  KEY `IX_LOGIN_AT` (`LOGIN_AT`),
  CONSTRAINT `FKM_LOGIN_MEMBER` FOREIGN KEY (`MEMBER_ID`) REFERENCES `MEMBER` (`MEMBER_ID`),
  CONSTRAINT `CK_LOGIN_FAIL` CHECK ((((`LOGIN_SUCCESS_YN` = _utf8mb4'Y') and (`FAIL_REASON` is null)) or ((`LOGIN_SUCCESS_YN` = _utf8mb4'N') and (`FAIL_REASON` is not null) and (`FAIL_REASON` in (_utf8mb4'비번오류',_utf8mb4'잠김',_utf8mb4'휴면',_utf8mb4'탈퇴',_utf8mb4'정지'))))),
  CONSTRAINT `CK_LOGIN_METHOD` CHECK ((`LOGIN_METHOD` in (_utf8mb4'자체로그인',_utf8mb4'카카오',_utf8mb4'네이버',_utf8mb4'구글',_utf8mb4'애플')))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_as_cs COMMENT='로그인이력';

-- 트리거 3개
DELIMITER //
DROP TRIGGER IF EXISTS `TRG_LOGIN_LAST`//
CREATE TRIGGER `TRG_LOGIN_LAST` AFTER INSERT ON `LOGIN_HISTORY` FOR EACH ROW main: BEGIN
    
    IF (NEW.LOGIN_SUCCESS_YN = 'Y') THEN

    UPDATE MEMBER SET LAST_LOGIN_AT = GREATEST(IFNULL(LAST_LOGIN_AT, NEW.LOGIN_AT), NEW.LOGIN_AT) WHERE MEMBER_ID = NEW.MEMBER_ID;

    END IF;
END//

DROP TRIGGER IF EXISTS `TRG_LOGIN_HISTORY_GUARD_U`//
CREATE TRIGGER `TRG_LOGIN_HISTORY_GUARD_U` BEFORE UPDATE ON `LOGIN_HISTORY` FOR EACH ROW main: BEGIN
    
     IF IFNULL(@load_mode, 0) = 0 THEN SET @err_msg = IFNULL(SUBSTRING('-20317 ' || ('TRG_LOGIN_HISTORY_GUARD 로그인이력은 고치거나 지우지 않음'), 1, 128), '-20317 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg; END IF; 
END//

DROP TRIGGER IF EXISTS `TRG_LOGIN_HISTORY_GUARD_D`//
CREATE TRIGGER `TRG_LOGIN_HISTORY_GUARD_D` BEFORE DELETE ON `LOGIN_HISTORY` FOR EACH ROW main: BEGIN
    
     IF IFNULL(@load_mode, 0) = 0 THEN SET @err_msg = IFNULL(SUBSTRING('-20317 ' || ('TRG_LOGIN_HISTORY_GUARD 로그인이력은 고치거나 지우지 않음'), 1, 128), '-20317 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg; END IF; 
END//

DELIMITER ;
SET FOREIGN_KEY_CHECKS = 1;

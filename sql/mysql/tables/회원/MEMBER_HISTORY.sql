-- ============================================================================
-- 회원이력 (MEMBER_HISTORY) · 회원 영역
--   회원 정보·등급·상태가 바뀐 기록 한 건 (언제 누가 무엇을 바꿨는지)
-- 가리키는 표 (FK):
--   MEMBER_ID → 회원(MEMBER).MEMBER_ID   [FKM_MHIST_MEMBER]
--   ADMIN_ID → 관리자(ADMIN).ADMIN_ID   [FKX_MHIST_ADMIN]
-- 칸 설명은 각 칸 COMMENT (이름 · 왜 있는지), 규칙은 CHECK·UNIQUE·FK와 아래 트리거. 원본: mmd/회원.mmd
-- ============================================================================
SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs;
SET FOREIGN_KEY_CHECKS = 0;
SET SESSION sql_mode = CONCAT(@@SESSION.sql_mode, ',PIPES_AS_CONCAT');

DROP TABLE IF EXISTS `MEMBER_HISTORY`;
CREATE TABLE `MEMBER_HISTORY` (
  `MEMBER_HISTORY_ID` bigint NOT NULL COMMENT '회원기록ID · 회원 정보·등급·상태가 바뀐 기록 한 건 (언제 누가 무엇을 바꿨는지)',
  `MEMBER_ID` bigint NOT NULL COMMENT '회원ID · 바뀐 회원',
  `HISTORY_TYPE` varchar(10) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '바뀐종류 · 정보·등급·상태 변경, 개인정보 파기 중 무엇인지',
  `TARGET_ITEM` varchar(30) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '바뀐항목 · 휴대폰·이메일·비밀번호처럼 바뀐 칸',
  `BEFORE_VALUE` varchar(200) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '바뀌기전값 · 바뀌기 전 값 (가려서 저장)',
  `AFTER_VALUE` varchar(200) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '바뀐후값 · 바뀐 뒤 값 (가려서 저장)',
  `ACTOR` varchar(10) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '누가 · 본인·관리자·시스템 중 누가 바꿨는지',
  `ADMIN_ID` varchar(50) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '처리관리자ID · 관리자가 바꿨다면 그 관리자',
  `REASON` varchar(500) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '이유 · 관리자가 바꾼 이유',
  `ACCESS_IP` varchar(45) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '접속IP · 어디서 바꿨는지',
  `OCCURRED_AT` datetime NOT NULL COMMENT '바뀐일시 · 언제 바뀌었는지',
  `CREATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '만든사람 · 이 행을 누가 만들었는지 (문제가 생기면 따라가 보려고)',
  `CREATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '만든일시 · 이 행을 언제 만들었는지',
  `UPDATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '고친사람 · 이 행을 마지막으로 누가 고쳤는지',
  `UPDATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '고친일시 · 이 행을 마지막으로 언제 고쳤는지',
  PRIMARY KEY (`MEMBER_HISTORY_ID`),
  KEY `IX_MHIST_MEMBER` (`MEMBER_ID`,`OCCURRED_AT`),
  KEY `FKX_MHIST_ADMIN` (`ADMIN_ID`),
  CONSTRAINT `FKM_MHIST_MEMBER` FOREIGN KEY (`MEMBER_ID`) REFERENCES `MEMBER` (`MEMBER_ID`),
  CONSTRAINT `FKX_MHIST_ADMIN` FOREIGN KEY (`ADMIN_ID`) REFERENCES `ADMIN` (`ADMIN_ID`),
  CONSTRAINT `CK_MHIST_ADMIN` CHECK ((((`ACTOR` = _utf8mb4'관리자') and (`ADMIN_ID` is not null)) or ((`ACTOR` in (_utf8mb4'본인',_utf8mb4'시스템')) and (`ADMIN_ID` is null)))),
  CONSTRAINT `CK_MHIST_TYPE` CHECK ((`HISTORY_TYPE` in (_utf8mb4'정보변경',_utf8mb4'등급변경',_utf8mb4'상태변경',_utf8mb4'파기')))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_as_cs COMMENT='회원이력';

-- 트리거 3개
DELIMITER //
DROP TRIGGER IF EXISTS `TRG_MHIST_ADMIN`//
CREATE TRIGGER `TRG_MHIST_ADMIN` BEFORE INSERT ON `MEMBER_HISTORY` FOR EACH ROW main: BEGIN
    
     CALL PR_CHECK_ACTIVE_ADMIN(NEW.ADMIN_ID, 'TRG_MHIST_ADMIN 회원이력 처리관리자'); 
END//

DROP TRIGGER IF EXISTS `TRG_MEMBER_HISTORY_GUARD_U`//
CREATE TRIGGER `TRG_MEMBER_HISTORY_GUARD_U` BEFORE UPDATE ON `MEMBER_HISTORY` FOR EACH ROW main: BEGIN
    
     IF IFNULL(@load_mode, 0) = 0 THEN SET @err_msg = IFNULL(SUBSTRING('-20317 ' || ('TRG_MEMBER_HISTORY_GUARD 회원이력은 고치거나 지우지 않음'), 1, 128), '-20317 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg; END IF; 
END//

DROP TRIGGER IF EXISTS `TRG_MEMBER_HISTORY_GUARD_D`//
CREATE TRIGGER `TRG_MEMBER_HISTORY_GUARD_D` BEFORE DELETE ON `MEMBER_HISTORY` FOR EACH ROW main: BEGIN
    
     IF IFNULL(@load_mode, 0) = 0 THEN SET @err_msg = IFNULL(SUBSTRING('-20317 ' || ('TRG_MEMBER_HISTORY_GUARD 회원이력은 고치거나 지우지 않음'), 1, 128), '-20317 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg; END IF; 
END//

DELIMITER ;
SET FOREIGN_KEY_CHECKS = 1;

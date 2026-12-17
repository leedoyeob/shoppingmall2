-- ============================================================================
-- 본인인증이력 (AUTH_HISTORY) · 회원 영역
--   회원 본인 인증을 한 번 시도한 기록 (반복 시도를 찾고 휴면 해제 근거로)
-- 가리키는 표 (FK):
--   MEMBER_ID → 회원(MEMBER).MEMBER_ID   [FKM_AUTH_MEMBER]
-- 칸 설명은 각 칸 COMMENT (이름 · 왜 있는지), 규칙은 CHECK·UNIQUE·FK와 아래 트리거. 원본: mmd/회원.mmd
-- ============================================================================
SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs;
SET FOREIGN_KEY_CHECKS = 0;
SET SESSION sql_mode = CONCAT(@@SESSION.sql_mode, ',PIPES_AS_CONCAT');

DROP TABLE IF EXISTS `AUTH_HISTORY`;
CREATE TABLE `AUTH_HISTORY` (
  `AUTH_HISTORY_ID` bigint NOT NULL AUTO_INCREMENT COMMENT '본인인증기록ID · 회원 본인 인증을 한 번 시도한 기록 (반복 시도를 찾고 휴면 해제 근거로)',
  `MEMBER_ID` bigint NOT NULL COMMENT '회원ID · 인증한 회원',
  `AUTH_METHOD` varchar(20) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '인증방법 · 휴대폰·간편인증 중 무엇으로 했는지',
  `AUTH_PURPOSE` varchar(30) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '인증목적 · 가입·비밀번호 찾기·휴면 해제·주문 조회 중 무엇을 하려고 했는지',
  `AUTH_SUCCESS_YN` char(1) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '성공여부 · 성공했는지 (실패도 남겨 반복 시도를 찾으려고)',
  `AUTH_AT` datetime NOT NULL COMMENT '인증일시 · 인증한 때',
  `CREATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '만든사람 · 이 행을 누가 만들었는지 (문제가 생기면 따라가 보려고)',
  `CREATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '만든일시 · 이 행을 언제 만들었는지',
  `UPDATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '고친사람 · 이 행을 마지막으로 누가 고쳤는지',
  `UPDATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '고친일시 · 이 행을 마지막으로 언제 고쳤는지',
  PRIMARY KEY (`AUTH_HISTORY_ID`),
  KEY `IX_AUTH_MEMBER` (`MEMBER_ID`,`AUTH_AT`),
  CONSTRAINT `FKM_AUTH_MEMBER` FOREIGN KEY (`MEMBER_ID`) REFERENCES `MEMBER` (`MEMBER_ID`),
  CONSTRAINT `CK_AUTH_VALUES` CHECK (((`AUTH_METHOD` in (_utf8mb4'휴대폰',_utf8mb4'간편인증')) and (`AUTH_PURPOSE` in (_utf8mb4'가입',_utf8mb4'비번찾기',_utf8mb4'휴면해제',_utf8mb4'주문조회')) and (`AUTH_SUCCESS_YN` in (_utf8mb4'Y',_utf8mb4'N'))))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_as_cs COMMENT='본인인증이력';

-- 트리거 2개
DELIMITER //
DROP TRIGGER IF EXISTS `TRG_AUTH_HISTORY_GUARD_U`//
CREATE TRIGGER `TRG_AUTH_HISTORY_GUARD_U` BEFORE UPDATE ON `AUTH_HISTORY` FOR EACH ROW main: BEGIN
    
     IF IFNULL(@load_mode, 0) = 0 THEN SET @err_msg = IFNULL(SUBSTRING('-20317 ' || ('TRG_AUTH_HISTORY_GUARD 본인인증이력은 고치거나 지우지 않음'), 1, 128), '-20317 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg; END IF; 
END//

DROP TRIGGER IF EXISTS `TRG_AUTH_HISTORY_GUARD_D`//
CREATE TRIGGER `TRG_AUTH_HISTORY_GUARD_D` BEFORE DELETE ON `AUTH_HISTORY` FOR EACH ROW main: BEGIN
    
     IF IFNULL(@load_mode, 0) = 0 THEN SET @err_msg = IFNULL(SUBSTRING('-20317 ' || ('TRG_AUTH_HISTORY_GUARD 본인인증이력은 고치거나 지우지 않음'), 1, 128), '-20317 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg; END IF; 
END//

DELIMITER ;
SET FOREIGN_KEY_CHECKS = 1;

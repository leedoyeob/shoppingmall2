-- ============================================================================
-- 비회원휴대전화인증이력 (GUEST_PHONE_AUTH) · 회원 영역
--   비회원 휴대폰 인증을 한 번 시도한 기록 (반복 시도·도용을 찾으려고)
-- 가리키는 표 (FK):
--   GUEST_ID → 비회원(GUEST).GUEST_ID   [FKM_GAUTH_GUEST]
-- 칸 설명은 각 칸 COMMENT (이름 · 왜 있는지), 규칙은 CHECK·UNIQUE·FK와 아래 트리거. 원본: mmd/회원.mmd
-- ============================================================================
SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs;
SET FOREIGN_KEY_CHECKS = 0;
SET SESSION sql_mode = CONCAT(@@SESSION.sql_mode, ',PIPES_AS_CONCAT');

DROP TABLE IF EXISTS `GUEST_PHONE_AUTH`;
CREATE TABLE `GUEST_PHONE_AUTH` (
  `GUEST_PHONE_AUTH_ID` bigint NOT NULL AUTO_INCREMENT COMMENT '휴대폰인증기록ID · 비회원 휴대폰 인증을 한 번 시도한 기록 (반복 시도·도용을 찾으려고)',
  `GUEST_ID` bigint NOT NULL COMMENT '비회원ID · 어느 비회원의 인증인지',
  `AUTH_PURPOSE` varchar(20) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '인증목적 · 주문 전·주문 조회·취소 신청 중 무엇을 하려고 인증했는지',
  `AUTH_METHOD` varchar(20) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '인증방법 · 문자 인증번호 등',
  `SUCCESS_YN` char(1) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '성공여부 · 인증에 성공했는지',
  `REQUESTED_AT` datetime NOT NULL COMMENT '요청일시 · 인증번호를 보낸 때',
  `VERIFIED_AT` datetime DEFAULT NULL COMMENT '성공일시 · 인증에 성공한 때',
  `EXPIRES_AT` datetime NOT NULL COMMENT '만료일시 · 인증번호를 쓸 수 있는 마지막 때',
  `ATTEMPT_COUNT` int NOT NULL COMMENT '시도횟수 · 몇 번 입력했는지 (너무 많으면 막으려고)',
  `PROVIDER_TX_ID` varchar(100) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '인증거래번호 · 인증 회사의 거래 번호',
  `ACCESS_IP` varchar(45) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '접속IP · 이상한 시도를 찾으려고',
  `CREATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '만든사람 · 이 행을 누가 만들었는지 (문제가 생기면 따라가 보려고)',
  `CREATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '만든일시 · 이 행을 언제 만들었는지',
  `UPDATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '고친사람 · 이 행을 마지막으로 누가 고쳤는지',
  `UPDATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '고친일시 · 이 행을 마지막으로 언제 고쳤는지',
  PRIMARY KEY (`GUEST_PHONE_AUTH_ID`),
  KEY `IX_GAUTH_GUEST` (`GUEST_ID`,`REQUESTED_AT`),
  CONSTRAINT `FKM_GAUTH_GUEST` FOREIGN KEY (`GUEST_ID`) REFERENCES `GUEST` (`GUEST_ID`),
  CONSTRAINT `CK_GAUTH_DONE` CHECK ((((`SUCCESS_YN` = _utf8mb4'Y') and (`VERIFIED_AT` is not null) and (`VERIFIED_AT` <= `EXPIRES_AT`)) or ((`SUCCESS_YN` = _utf8mb4'N') and (`VERIFIED_AT` is null)))),
  CONSTRAINT `CK_GAUTH_VALUES` CHECK (((`AUTH_PURPOSE` in (_utf8mb4'주문전',_utf8mb4'주문조회',_utf8mb4'취소신청')) and (`SUCCESS_YN` in (_utf8mb4'Y',_utf8mb4'N')) and (`ATTEMPT_COUNT` >= 0) and (`EXPIRES_AT` > `REQUESTED_AT`)))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_as_cs COMMENT='비회원휴대전화인증이력';

-- 트리거 2개
DELIMITER //
DROP TRIGGER IF EXISTS `TRG_GUEST_PHONE_AUTH_GUARD_U`//
CREATE TRIGGER `TRG_GUEST_PHONE_AUTH_GUARD_U` BEFORE UPDATE ON `GUEST_PHONE_AUTH` FOR EACH ROW main: BEGIN
    
     IF IFNULL(@load_mode, 0) = 0 THEN SET @err_msg = IFNULL(SUBSTRING('-20317 ' || ('TRG_GUEST_PHONE_AUTH_GUARD 비회원휴대전화인증이력은 고치거나 지우지 않음'), 1, 128), '-20317 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg; END IF; 
END//

DROP TRIGGER IF EXISTS `TRG_GUEST_PHONE_AUTH_GUARD_D`//
CREATE TRIGGER `TRG_GUEST_PHONE_AUTH_GUARD_D` BEFORE DELETE ON `GUEST_PHONE_AUTH` FOR EACH ROW main: BEGIN
    
     IF IFNULL(@load_mode, 0) = 0 THEN SET @err_msg = IFNULL(SUBSTRING('-20317 ' || ('TRG_GUEST_PHONE_AUTH_GUARD 비회원휴대전화인증이력은 고치거나 지우지 않음'), 1, 128), '-20317 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg; END IF; 
END//

DELIMITER ;
SET FOREIGN_KEY_CHECKS = 1;

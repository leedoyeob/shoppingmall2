-- ============================================================================
-- 비회원 (GUEST) · 회원 영역
--   로그인 없이 주문한 사람의 정보를 주문 한 건마다 새로 만든 것 (같은 번호여도 다른 주문과 합치지 않음)
-- 이 표를 가리키는 표:
--   계좌인증요청(ACCOUNT_VERIFICATION).GUEST_ID → GUEST_ID   [FKM_AVR_GUEST]
--   상담(CONSULTATION).GUEST_ID → GUEST_ID   [FKM_CONSULT_GUEST]
--   비회원휴대전화인증이력(GUEST_PHONE_AUTH).GUEST_ID → GUEST_ID   [FKM_GAUTH_GUEST]
--   알림발송(NOTIFICATION).GUEST_ID → GUEST_ID   [FKX_NOTI_GUEST]
--   주문(ORDERS).GUEST_ID → GUEST_ID   [FKX_ORDERS_GUEST]
--   약관동의이력(TERMS_AGREEMENT).GUEST_ID → GUEST_ID   [FKM_TAGREE_GUEST]
-- 칸 설명은 각 칸 COMMENT (이름 · 왜 있는지), 규칙은 CHECK·UNIQUE·FK와 아래 트리거. 원본: mmd/회원.mmd
-- ============================================================================
SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs;
SET FOREIGN_KEY_CHECKS = 0;
SET SESSION sql_mode = CONCAT(@@SESSION.sql_mode, ',PIPES_AS_CONCAT');

DROP TABLE IF EXISTS `GUEST`;
CREATE TABLE `GUEST` (
  `GUEST_ID` bigint NOT NULL AUTO_INCREMENT COMMENT '비회원ID · 로그인 없이 주문한 사람의 정보를 주문 한 건마다 새로 만든 것 (같은 번호여도 다른 주문과 합치지 않음)',
  `GUEST_STATUS` varchar(10) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '비회원상태 · 주문 진행 중인지 개인정보를 지웠는지',
  `GUEST_NAME` varchar(50) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '이름 · 주문 당시 이름 (보관 기간이 끝나면 지움)',
  `GUEST_PHONE` varchar(20) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '휴대폰 · 휴대폰 인증을 마친 번호',
  `GUEST_EMAIL` varchar(100) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '이메일 · 주문 확인 메일을 받을 주소',
  `PHONE_VERIFIED_YN` char(1) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'N' COMMENT '휴대폰인증여부 · 본인 휴대폰인지 확인해야 주문을 만들 수 있어서',
  `PHONE_VERIFIED_AT` datetime DEFAULT NULL COMMENT '휴대폰인증일시 · 인증에 성공한 때',
  `PHONE_AUTH_TX_ID` varchar(100) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '인증거래번호 · 인증 회사의 거래 번호 (인증번호 자체는 저장하지 않고 이것으로 증명)',
  `PRIVACY_PURGE_DATE` datetime DEFAULT NULL COMMENT '개인정보파기예정일 · 이날이 지나면 이름·연락처를 지움',
  `PRIVACY_PURGED_AT` datetime DEFAULT NULL COMMENT '개인정보파기일시 · 실제로 지운 때',
  `CREATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '만든사람 · 이 행을 누가 만들었는지 (문제가 생기면 따라가 보려고)',
  `CREATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '만든일시 · 이 행을 언제 만들었는지',
  `UPDATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '고친사람 · 이 행을 마지막으로 누가 고쳤는지',
  `UPDATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '고친일시 · 이 행을 마지막으로 언제 고쳤는지',
  PRIMARY KEY (`GUEST_ID`),
  CONSTRAINT `CK_GUEST_PHONE` CHECK (((`PHONE_VERIFIED_YN` in (_utf8mb4'Y',_utf8mb4'N')) and (((`PHONE_VERIFIED_YN` = _utf8mb4'Y') and (`PHONE_VERIFIED_AT` is not null)) or ((`PHONE_VERIFIED_YN` = _utf8mb4'N') and (`PHONE_VERIFIED_AT` is null))))),
  CONSTRAINT `CK_GUEST_PURGE` CHECK ((((`GUEST_STATUS` = _utf8mb4'개인정보파기완료') and (`PRIVACY_PURGED_AT` is not null)) or ((`GUEST_STATUS` = _utf8mb4'주문진행') and (`PRIVACY_PURGED_AT` is null) and (`GUEST_NAME` is not null) and (`GUEST_PHONE` is not null)))),
  CONSTRAINT `CK_GUEST_STATUS` CHECK ((`GUEST_STATUS` in (_utf8mb4'주문진행',_utf8mb4'개인정보파기완료')))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_as_cs COMMENT='비회원';

-- 트리거 1개
DELIMITER //
DROP TRIGGER IF EXISTS `TRG_GUEST_PURGED_END`//
CREATE TRIGGER `TRG_GUEST_PURGED_END` BEFORE UPDATE ON `GUEST` FOR EACH ROW BEGIN
    IF OLD.GUEST_STATUS = '개인정보파기완료' AND NOT (NEW.GUEST_STATUS <=> OLD.GUEST_STATUS) AND IFNULL(@load_mode, 0) = 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = '-20319 TRG_GUEST_PURGED_END 개인정보를 파기한 비회원은 되돌릴 수 없음';
    END IF;
END//

DELIMITER ;
SET FOREIGN_KEY_CHECKS = 1;

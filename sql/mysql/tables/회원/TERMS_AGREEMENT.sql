-- ============================================================================
-- 약관동의이력 (TERMS_AGREEMENT) · 회원 영역
--   약관에 동의·거부·철회한 기록 한 건 (분쟁 때 증거, 철회도 새 기록으로)
-- 가리키는 표 (FK):
--   GUEST_ID → 비회원(GUEST).GUEST_ID   [FKM_TAGREE_GUEST]
--   MEMBER_ID → 회원(MEMBER).MEMBER_ID   [FKM_TAGREE_MEMBER]
--   TERMS_ID → 약관(TERMS).TERMS_ID   [FKM_TAGREE_TERMS]
-- 칸 설명은 각 칸 COMMENT (이름 · 왜 있는지), 규칙은 CHECK·UNIQUE·FK와 아래 트리거. 원본: mmd/회원.mmd
-- ============================================================================
SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs;
SET FOREIGN_KEY_CHECKS = 0;
SET SESSION sql_mode = CONCAT(@@SESSION.sql_mode, ',PIPES_AS_CONCAT');

DROP TABLE IF EXISTS `TERMS_AGREEMENT`;
CREATE TABLE `TERMS_AGREEMENT` (
  `TERMS_AGREE_ID` bigint NOT NULL AUTO_INCREMENT COMMENT '약관동의기록ID · 약관에 동의·거부·철회한 기록 한 건 (분쟁 때 증거, 철회도 새 기록으로)',
  `MEMBER_ID` bigint DEFAULT NULL COMMENT '회원ID · 동의한 회원',
  `GUEST_ID` bigint DEFAULT NULL COMMENT '비회원ID · 동의한 비회원 (비회원 주문 때)',
  `TERMS_ID` bigint NOT NULL COMMENT '약관ID · 어느 약관 어느 버전에 동의했는지',
  `AGREE_STATUS` varchar(10) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '동의상태 · 동의·거부·철회',
  `MARKETING_CHANNEL` varchar(10) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '광고수신채널 · 광고를 받겠다는 채널 (문자·이메일·앱 알림마다 따로)',
  `AGREED_AT` datetime NOT NULL COMMENT '동의일시 · 동의한 때 (분쟁 때 증거)',
  `AGREE_IP` varchar(45) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '동의IP · 동의할 때 접속한 곳',
  `AGREE_PATH` varchar(20) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '동의한곳 · 가입·비회원 주문·마이페이지 중 어디서 동의했는지',
  `MARKETING_RECONFIRM_AT` datetime DEFAULT NULL COMMENT '광고동의재안내일시 · 광고 수신 동의를 다시 확인해 달라고 안내한 때 (법으로 2년마다)',
  `WITHDRAWN_AT` datetime DEFAULT NULL COMMENT '철회일시 · 동의를 거둬들인 때',
  `CREATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '만든사람 · 이 행을 누가 만들었는지 (문제가 생기면 따라가 보려고)',
  `CREATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '만든일시 · 이 행을 언제 만들었는지',
  `UPDATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '고친사람 · 이 행을 마지막으로 누가 고쳤는지',
  `UPDATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '고친일시 · 이 행을 마지막으로 언제 고쳤는지',
  PRIMARY KEY (`TERMS_AGREE_ID`),
  KEY `IX_TAGREE_MEMBER` (`MEMBER_ID`,`TERMS_ID`),
  KEY `IX_TAGREE_GUEST` (`GUEST_ID`),
  KEY `FKM_TAGREE_TERMS` (`TERMS_ID`),
  CONSTRAINT `FKM_TAGREE_GUEST` FOREIGN KEY (`GUEST_ID`) REFERENCES `GUEST` (`GUEST_ID`),
  CONSTRAINT `FKM_TAGREE_MEMBER` FOREIGN KEY (`MEMBER_ID`) REFERENCES `MEMBER` (`MEMBER_ID`),
  CONSTRAINT `FKM_TAGREE_TERMS` FOREIGN KEY (`TERMS_ID`) REFERENCES `TERMS` (`TERMS_ID`),
  CONSTRAINT `CK_TAGREE_CHANNEL` CHECK (((`MARKETING_CHANNEL` is null) or (`MARKETING_CHANNEL` in (_utf8mb4'SMS',_utf8mb4'이메일',_utf8mb4'앱푸시')))),
  CONSTRAINT `CK_TAGREE_OWNER` CHECK ((((`MEMBER_ID` is not null) and (`GUEST_ID` is null)) or ((`MEMBER_ID` is null) and (`GUEST_ID` is not null)))),
  CONSTRAINT `CK_TAGREE_PATH` CHECK (((`AGREE_PATH` in (_utf8mb4'가입',_utf8mb4'비회원 주문',_utf8mb4'마이페이지')) and ((`GUEST_ID` is null) or (`AGREE_PATH` = _utf8mb4'비회원 주문')))),
  CONSTRAINT `CK_TAGREE_STATUS` CHECK ((`AGREE_STATUS` in (_utf8mb4'동의',_utf8mb4'거부',_utf8mb4'철회'))),
  CONSTRAINT `CK_TAGREE_WITHDRAW` CHECK ((((`AGREE_STATUS` = _utf8mb4'철회') and (`WITHDRAWN_AT` is not null)) or ((`AGREE_STATUS` <> _utf8mb4'철회') and (`WITHDRAWN_AT` is null))))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_as_cs COMMENT='약관동의이력';

-- 트리거 2개
DELIMITER //
DROP TRIGGER IF EXISTS `TRG_TERMS_AGREEMENT_GUARD_U`//
CREATE TRIGGER `TRG_TERMS_AGREEMENT_GUARD_U` BEFORE UPDATE ON `TERMS_AGREEMENT` FOR EACH ROW main: BEGIN
    
     IF IFNULL(@load_mode, 0) = 0 THEN SET @err_msg = IFNULL(SUBSTRING('-20317 ' || ('TRG_TERMS_AGREEMENT_GUARD 약관동의이력은 고치거나 지우지 않음 (철회는 새 행)'), 1, 128), '-20317 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg; END IF; 
END//

DROP TRIGGER IF EXISTS `TRG_TERMS_AGREEMENT_GUARD_D`//
CREATE TRIGGER `TRG_TERMS_AGREEMENT_GUARD_D` BEFORE DELETE ON `TERMS_AGREEMENT` FOR EACH ROW main: BEGIN
    
     IF IFNULL(@load_mode, 0) = 0 THEN SET @err_msg = IFNULL(SUBSTRING('-20317 ' || ('TRG_TERMS_AGREEMENT_GUARD 약관동의이력은 고치거나 지우지 않음 (철회는 새 행)'), 1, 128), '-20317 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg; END IF; 
END//

DELIMITER ;
SET FOREIGN_KEY_CHECKS = 1;

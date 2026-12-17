-- ============================================================================
-- 관심상품 (INTEREST) · 상품 영역
--   회원이 찜하거나 재입고 알림을 신청하거나 최근에 본 상품 한 건
-- 가리키는 표 (FK):
--   PRODUCT_ID,OPTION_SEQ → 상품옵션(PRODUCT_OPTION).PRODUCT_ID,OPTION_SEQ   [FKP_INTEREST_OPTION]
--   PRODUCT_ID → 상품(PRODUCT).PRODUCT_ID   [FKP_INTEREST_PRODUCT]
--   MEMBER_ID → 회원(MEMBER).MEMBER_ID   [FKX_INTEREST_MEMBER]
-- 이 표를 가리키는 표:
--   알림발송(NOTIFICATION).INTEREST_ID → INTEREST_ID   [FKX_NOTI_INTEREST]
-- 칸 설명은 각 칸 COMMENT (이름 · 왜 있는지), 규칙은 CHECK·UNIQUE·FK와 아래 트리거. 원본: mmd/상품.mmd
-- ============================================================================
SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs;
SET FOREIGN_KEY_CHECKS = 0;
SET SESSION sql_mode = CONCAT(@@SESSION.sql_mode, ',PIPES_AS_CONCAT');

DROP TABLE IF EXISTS `INTEREST`;
CREATE TABLE `INTEREST` (
  `INTEREST_ID` bigint NOT NULL AUTO_INCREMENT COMMENT '관심상품ID · 회원이 찜하거나 재입고 알림을 신청하거나 최근에 본 상품 한 건',
  `MEMBER_ID` bigint NOT NULL COMMENT '회원ID · 누가 저장했는지 (회원만)',
  `PRODUCT_ID` bigint NOT NULL COMMENT '상품ID · 저장한 상품',
  `OPTION_SEQ` int DEFAULT NULL COMMENT '옵션번호 · 재입고 알림이면 기다리는 색상·사이즈',
  `INTEREST_TYPE` varchar(30) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '관심종류 · 찜인지 재입고 알림인지 최근 본 상품인지',
  `ALERT_STATUS` varchar(30) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '알림상태 · 재입고 알림을 아직 기다리는지, 보냈는지, 취소했는지 (한 번만 보내려고)',
  `CREATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '만든사람 · 이 행을 누가 만들었는지 (문제가 생기면 따라가 보려고)',
  `CREATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '만든일시 · 이 행을 언제 만들었는지',
  `UPDATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '고친사람 · 이 행을 마지막으로 누가 고쳤는지',
  `UPDATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '고친일시 · 이 행을 마지막으로 언제 고쳤는지',
  PRIMARY KEY (`INTEREST_ID`),
  UNIQUE KEY `UX_INTEREST_WISH` (((case when (`INTEREST_TYPE` = _utf8mb4'찜') then `MEMBER_ID` end)),((case when (`INTEREST_TYPE` = _utf8mb4'찜') then `PRODUCT_ID` end))),
  UNIQUE KEY `UX_INTEREST_RECENT` (((case when (`INTEREST_TYPE` = _utf8mb4'최근본상품') then `MEMBER_ID` end)),((case when (`INTEREST_TYPE` = _utf8mb4'최근본상품') then `PRODUCT_ID` end))),
  UNIQUE KEY `UX_INTEREST_ALERT` (((case when ((`INTEREST_TYPE` = _utf8mb4'재입고알림') and (`ALERT_STATUS` = _utf8mb4'대기')) then `MEMBER_ID` end)),((case when ((`INTEREST_TYPE` = _utf8mb4'재입고알림') and (`ALERT_STATUS` = _utf8mb4'대기')) then `PRODUCT_ID` end)),((case when ((`INTEREST_TYPE` = _utf8mb4'재입고알림') and (`ALERT_STATUS` = _utf8mb4'대기')) then `OPTION_SEQ` end))),
  KEY `FKP_INTEREST_OPTION` (`PRODUCT_ID`,`OPTION_SEQ`),
  KEY `FKX_INTEREST_MEMBER` (`MEMBER_ID`),
  CONSTRAINT `FKP_INTEREST_OPTION` FOREIGN KEY (`PRODUCT_ID`, `OPTION_SEQ`) REFERENCES `PRODUCT_OPTION` (`PRODUCT_ID`, `OPTION_SEQ`),
  CONSTRAINT `FKP_INTEREST_PRODUCT` FOREIGN KEY (`PRODUCT_ID`) REFERENCES `PRODUCT` (`PRODUCT_ID`),
  CONSTRAINT `FKX_INTEREST_MEMBER` FOREIGN KEY (`MEMBER_ID`) REFERENCES `MEMBER` (`MEMBER_ID`),
  CONSTRAINT `CK_INTEREST_SHAPE` CHECK ((((`INTEREST_TYPE` = _utf8mb4'재입고알림') and (`OPTION_SEQ` is not null) and (`ALERT_STATUS` is not null) and (`ALERT_STATUS` in (_utf8mb4'대기',_utf8mb4'발송완료',_utf8mb4'취소'))) or ((`INTEREST_TYPE` in (_utf8mb4'찜',_utf8mb4'최근본상품')) and (`OPTION_SEQ` is null) and (`ALERT_STATUS` is null))))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_as_cs COMMENT='관심상품';

-- 트리거 1개
DELIMITER //
DROP TRIGGER IF EXISTS `TRG_INTEREST_SENT_END`//
CREATE TRIGGER `TRG_INTEREST_SENT_END` BEFORE UPDATE ON `INTEREST` FOR EACH ROW BEGIN
    IF OLD.ALERT_STATUS = '발송완료' AND NOT (NEW.ALERT_STATUS <=> OLD.ALERT_STATUS) AND IFNULL(@load_mode, 0) = 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = '-20422 TRG_INTEREST_SENT_END 발송완료한 재입고 알림은 되돌리지 않음 (다시 받으려면 새로 신청)';
    END IF;
END//

DELIMITER ;
SET FOREIGN_KEY_CHECKS = 1;

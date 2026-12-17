-- ============================================================================
-- 장바구니담기이력 (CART_ADD_HISTORY) · 주문 영역
--   장바구니에 담은 한 번
-- 가리키는 표 (FK):
--   MEMBER_ID → 회원(MEMBER).MEMBER_ID   [FKX_CARTADD_MEMBER]
--   PRODUCT_ID,OPTION_SEQ → 상품옵션(PRODUCT_OPTION).PRODUCT_ID,OPTION_SEQ   [FKX_CARTADD_OPTION]
-- 칸 설명은 각 칸 COMMENT (이름 · 왜 있는지), 규칙은 CHECK·UNIQUE·FK와 아래 트리거. 원본: mmd/주문.mmd
-- ============================================================================
SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs;
SET FOREIGN_KEY_CHECKS = 0;
SET SESSION sql_mode = CONCAT(@@SESSION.sql_mode, ',PIPES_AS_CONCAT');

DROP TABLE IF EXISTS `CART_ADD_HISTORY`;
CREATE TABLE `CART_ADD_HISTORY` (
  `CART_ADD_ID` bigint NOT NULL AUTO_INCREMENT COMMENT '담기기록ID · 장바구니에 담은 한 번',
  `MEMBER_ID` bigint DEFAULT NULL COMMENT '회원ID · 담은 회원',
  `GUEST_KEY` varchar(100) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '비회원쿠키 · 담은 비회원의 브라우저 값',
  `PRODUCT_ID` bigint NOT NULL COMMENT '상품ID · 담은 상품',
  `OPTION_SEQ` int NOT NULL COMMENT '옵션번호 · 담은 옵션',
  `QUANTITY` int NOT NULL COMMENT '담은수량 · 이번에 늘린 개수',
  `ADD_CHANNEL` varchar(30) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '담은채널 · PC·모바일·앱 중 어디서 담았는지',
  `ADDED_AT` datetime NOT NULL COMMENT '담은일시 · 담은 때',
  `CREATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '만든사람 · 이 행을 누가 만들었는지 (문제가 생기면 따라가 보려고)',
  `CREATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '만든일시 · 이 행을 언제 만들었는지',
  `UPDATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '고친사람 · 이 행을 마지막으로 누가 고쳤는지',
  `UPDATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '고친일시 · 이 행을 마지막으로 언제 고쳤는지',
  PRIMARY KEY (`CART_ADD_ID`),
  KEY `IX_CARTADD_DATE` (`ADDED_AT`,`PRODUCT_ID`),
  KEY `FKX_CARTADD_MEMBER` (`MEMBER_ID`),
  KEY `FKX_CARTADD_OPTION` (`PRODUCT_ID`,`OPTION_SEQ`),
  CONSTRAINT `FKX_CARTADD_MEMBER` FOREIGN KEY (`MEMBER_ID`) REFERENCES `MEMBER` (`MEMBER_ID`),
  CONSTRAINT `FKX_CARTADD_OPTION` FOREIGN KEY (`PRODUCT_ID`, `OPTION_SEQ`) REFERENCES `PRODUCT_OPTION` (`PRODUCT_ID`, `OPTION_SEQ`),
  CONSTRAINT `CK_CARTADD_CHANNEL` CHECK ((`ADD_CHANNEL` in (_utf8mb4'PC웹',_utf8mb4'모바일웹',_utf8mb4'앱'))),
  CONSTRAINT `CK_CARTADD_QTY` CHECK ((`QUANTITY` >= 1)),
  CONSTRAINT `CK_CARTADD_WHO` CHECK ((((`MEMBER_ID` is null) and (`GUEST_KEY` is not null)) or ((`MEMBER_ID` is not null) and (`GUEST_KEY` is null))))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_as_cs COMMENT='장바구니담기이력';

-- 트리거 2개
DELIMITER //
DROP TRIGGER IF EXISTS `TRG_CARTADD_GUARD_U`//
CREATE TRIGGER `TRG_CARTADD_GUARD_U` BEFORE UPDATE ON `CART_ADD_HISTORY` FOR EACH ROW main: BEGIN
    
    
    SET @err_msg = IFNULL(SUBSTRING('-20038 ' || ('TRG_CARTADD_GUARD 기록 수정 금지: 장바구니담기이력은 고치거나 지우지 않음'), 1, 128), '-20038 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;

END//

DROP TRIGGER IF EXISTS `TRG_CARTADD_GUARD_D`//
CREATE TRIGGER `TRG_CARTADD_GUARD_D` BEFORE DELETE ON `CART_ADD_HISTORY` FOR EACH ROW main: BEGIN
    
    
    SET @err_msg = IFNULL(SUBSTRING('-20038 ' || ('TRG_CARTADD_GUARD 기록 수정 금지: 장바구니담기이력은 고치거나 지우지 않음'), 1, 128), '-20038 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;

END//

DELIMITER ;
SET FOREIGN_KEY_CHECKS = 1;

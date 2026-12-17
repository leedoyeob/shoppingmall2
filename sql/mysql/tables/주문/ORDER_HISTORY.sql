-- ============================================================================
-- 주문이력 (ORDER_HISTORY) · 주문 영역
--   주문에 일어난 변화 한 건 (나중에 무슨 일이 있었는지 되짚어 보려고)
-- 가리키는 표 (FK):
--   ADMIN_ID → 관리자(ADMIN).ADMIN_ID   [FK_OHIST_ADMIN]
--   CLAIM_ID → 취소교환반품(CLAIM).CLAIM_ID   [FK_OHIST_CLAIM]
--   ORDER_NO,ORDER_CODE → 주문상세(ORDER_DETAIL).ORDER_NO,ORDER_CODE   [FK_OHIST_ODETAIL]
--   ORDER_NO → 주문(ORDERS).ORDER_NO   [FK_OHIST_ORDER]
-- 칸 설명은 각 칸 COMMENT (이름 · 왜 있는지), 규칙은 CHECK·UNIQUE·FK와 아래 트리거. 원본: mmd/주문.mmd
-- ============================================================================
SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs;
SET FOREIGN_KEY_CHECKS = 0;
SET SESSION sql_mode = CONCAT(@@SESSION.sql_mode, ',PIPES_AS_CONCAT');

DROP TABLE IF EXISTS `ORDER_HISTORY`;
CREATE TABLE `ORDER_HISTORY` (
  `ORDER_HISTORY_ID` bigint NOT NULL COMMENT '주문이력ID · 주문에 일어난 변화 한 건 (나중에 무슨 일이 있었는지 되짚어 보려고)',
  `ORDER_NO` varchar(20) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '주문번호 · 바뀐 주문',
  `ORDER_CODE` int DEFAULT NULL COMMENT '줄번호 · 바뀐 상품 줄 (주문 전체 변화면 비어 있음)',
  `CLAIM_ID` bigint DEFAULT NULL COMMENT '취소교환반품ID · 취소·교환·반품 때문에 바뀌었다면 그 신청',
  `HISTORY_TYPE` varchar(30) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '바뀐종류 · 무엇이 바뀌었는지 (주문상태·줄상태·신청상태·정보변경 등)',
  `TARGET_ITEM` varchar(50) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '바뀐항목 · 정보변경이면 어떤 칸이 바뀌었는지',
  `BEFORE_VALUE` varchar(500) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '바뀌기전값 · 바뀌기 전 값 (개인정보는 가려서)',
  `AFTER_VALUE` varchar(500) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '바뀐후값 · 바뀐 뒤 값 (개인정보는 가려서)',
  `ACTOR` varchar(30) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '누가 · 고객·관리자·시스템 중 누가 바꿨는지',
  `ADMIN_ID` varchar(50) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '처리관리자ID · 관리자가 바꿨다면 그 관리자',
  `REASON` varchar(500) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '바꾼이유 · 왜 바꿨는지',
  `ACCESS_IP` varchar(45) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '접속IP · 어디서 바꿨는지 (분쟁·보안 확인용)',
  `OCCURRED_AT` datetime DEFAULT NULL COMMENT '바뀐일시 · 언제 바뀌었는지',
  `CREATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '만든사람 · 이 행을 누가 만들었는지 (문제가 생기면 따라가 보려고)',
  `CREATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '만든일시 · 이 행을 언제 만들었는지',
  `UPDATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '고친사람 · 이 행을 마지막으로 누가 고쳤는지',
  `UPDATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '고친일시 · 이 행을 마지막으로 언제 고쳤는지',
  PRIMARY KEY (`ORDER_HISTORY_ID`),
  KEY `FK_OHIST_ODETAIL` (`ORDER_NO`,`ORDER_CODE`),
  KEY `FK_OHIST_CLAIM` (`CLAIM_ID`),
  KEY `FK_OHIST_ADMIN` (`ADMIN_ID`),
  CONSTRAINT `FK_OHIST_ADMIN` FOREIGN KEY (`ADMIN_ID`) REFERENCES `ADMIN` (`ADMIN_ID`),
  CONSTRAINT `FK_OHIST_CLAIM` FOREIGN KEY (`CLAIM_ID`) REFERENCES `CLAIM` (`CLAIM_ID`),
  CONSTRAINT `FK_OHIST_ODETAIL` FOREIGN KEY (`ORDER_NO`, `ORDER_CODE`) REFERENCES `ORDER_DETAIL` (`ORDER_NO`, `ORDER_CODE`),
  CONSTRAINT `FK_OHIST_ORDER` FOREIGN KEY (`ORDER_NO`) REFERENCES `ORDERS` (`ORDER_NO`),
  CONSTRAINT `CK_OHIST_ADMIN` CHECK (((`ACTOR` <> _utf8mb4'관리자') or (`ADMIN_ID` is not null)))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_as_cs COMMENT='주문이력';

-- 트리거 2개
DELIMITER //
DROP TRIGGER IF EXISTS `TRG_ORDER_HISTORY_GUARD_U`//
CREATE TRIGGER `TRG_ORDER_HISTORY_GUARD_U` BEFORE UPDATE ON `ORDER_HISTORY` FOR EACH ROW main: BEGIN
    
     IF IFNULL(@load_mode, 0) = 0 THEN SET @err_msg = IFNULL(SUBSTRING('-20043 ' || ('TRG_ORDER_HISTORY_GUARD 주문이력은 고치거나 지우지 않음'), 1, 128), '-20043 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg; END IF; 
END//

DROP TRIGGER IF EXISTS `TRG_ORDER_HISTORY_GUARD_D`//
CREATE TRIGGER `TRG_ORDER_HISTORY_GUARD_D` BEFORE DELETE ON `ORDER_HISTORY` FOR EACH ROW main: BEGIN
    
     IF IFNULL(@load_mode, 0) = 0 THEN SET @err_msg = IFNULL(SUBSTRING('-20043 ' || ('TRG_ORDER_HISTORY_GUARD 주문이력은 고치거나 지우지 않음'), 1, 128), '-20043 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg; END IF; 
END//

DELIMITER ;
SET FOREIGN_KEY_CHECKS = 1;

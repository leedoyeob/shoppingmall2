-- ============================================================================
-- 사이즈실측 (SIZE_SPEC) · 상품 영역
--   어느 상품의 실측인지
-- 가리키는 표 (FK):
--   PRODUCT_ID → 상품(PRODUCT).PRODUCT_ID   [FKP_SIZE_PRODUCT]
-- 칸 설명은 각 칸 COMMENT (이름 · 왜 있는지), 규칙은 CHECK·UNIQUE·FK와 아래 트리거. 원본: mmd/상품.mmd
-- ============================================================================
SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs;
SET FOREIGN_KEY_CHECKS = 0;
SET SESSION sql_mode = CONCAT(@@SESSION.sql_mode, ',PIPES_AS_CONCAT');

DROP TABLE IF EXISTS `SIZE_SPEC`;
CREATE TABLE `SIZE_SPEC` (
  `PRODUCT_ID` bigint NOT NULL COMMENT '상품ID · 어느 상품의 실측인지',
  `SIZE_NAME` varchar(10) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '사이즈 · 어느 사이즈의 실측인지 (색상과 상관없이 사이즈마다 한 줄)',
  `TOTAL_LENGTH` decimal(5,1) DEFAULT NULL COMMENT '총장 · 옷 전체 길이(cm)',
  `CHEST` decimal(5,1) DEFAULT NULL COMMENT '가슴단면 · 상의 가슴 너비(cm)',
  `SHOULDER` decimal(5,1) DEFAULT NULL COMMENT '어깨너비 · 상의 어깨 너비(cm)',
  `SLEEVE` decimal(5,1) DEFAULT NULL COMMENT '소매길이 · 상의 소매 길이(cm)',
  `WAIST` decimal(5,1) DEFAULT NULL COMMENT '허리단면 · 하의 허리 너비(cm)',
  `THIGH` decimal(5,1) DEFAULT NULL COMMENT '허벅지단면 · 하의 허벅지 너비(cm)',
  `RISE` decimal(5,1) DEFAULT NULL COMMENT '밑위 · 하의 밑위 길이(cm)',
  `HEM` decimal(5,1) DEFAULT NULL COMMENT '밑단단면 · 하의 밑단 너비(cm)',
  `CREATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '만든사람 · 이 행을 누가 만들었는지 (문제가 생기면 따라가 보려고)',
  `CREATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '만든일시 · 이 행을 언제 만들었는지',
  `UPDATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '고친사람 · 이 행을 마지막으로 누가 고쳤는지',
  `UPDATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '고친일시 · 이 행을 마지막으로 언제 고쳤는지',
  PRIMARY KEY (`PRODUCT_ID`,`SIZE_NAME`),
  CONSTRAINT `FKP_SIZE_PRODUCT` FOREIGN KEY (`PRODUCT_ID`) REFERENCES `PRODUCT` (`PRODUCT_ID`),
  CONSTRAINT `CK_SIZE_POSITIVE` CHECK (((ifnull(`TOTAL_LENGTH`,1) > 0) and (ifnull(`CHEST`,1) > 0) and (ifnull(`SHOULDER`,1) > 0) and (ifnull(`SLEEVE`,1) > 0) and (ifnull(`WAIST`,1) > 0) and (ifnull(`THIGH`,1) > 0) and (ifnull(`RISE`,1) > 0) and (ifnull(`HEM`,1) > 0)))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_as_cs COMMENT='사이즈실측';

-- 트리거 2개
DELIMITER //
DROP TRIGGER IF EXISTS `TRG_SIZE_SPEC_RULES_I`//
CREATE TRIGGER `TRG_SIZE_SPEC_RULES_I` BEFORE INSERT ON `SIZE_SPEC` FOR EACH ROW main: BEGIN
    DECLARE v_cnt DECIMAL(20,4);
    
    SELECT COUNT(*) INTO v_cnt FROM PRODUCT_OPTION WHERE PRODUCT_ID = NEW.PRODUCT_ID AND SIZE_NAME = NEW.SIZE_NAME;
    IF v_cnt = 0 THEN SET @err_msg = IFNULL(SUBSTRING('-20404 ' || ('TRG_SIZE_SPEC_RULES 그 상품 옵션에 없는 사이즈의 실측'), 1, 128), '-20404 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg; END IF;

END//

DROP TRIGGER IF EXISTS `TRG_SIZE_SPEC_RULES_U`//
CREATE TRIGGER `TRG_SIZE_SPEC_RULES_U` BEFORE UPDATE ON `SIZE_SPEC` FOR EACH ROW main: BEGIN
    DECLARE v_cnt DECIMAL(20,4);
    IF (NOT (NEW.PRODUCT_ID <=> OLD.PRODUCT_ID) OR NOT (NEW.SIZE_NAME <=> OLD.SIZE_NAME)) THEN

    SELECT COUNT(*) INTO v_cnt FROM PRODUCT_OPTION WHERE PRODUCT_ID = NEW.PRODUCT_ID AND SIZE_NAME = NEW.SIZE_NAME;
    IF v_cnt = 0 THEN SET @err_msg = IFNULL(SUBSTRING('-20404 ' || ('TRG_SIZE_SPEC_RULES 그 상품 옵션에 없는 사이즈의 실측'), 1, 128), '-20404 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg; END IF;

    END IF;
END//

DELIMITER ;
SET FOREIGN_KEY_CHECKS = 1;

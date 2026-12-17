-- ============================================================================
-- 카테고리 (CATEGORY) · 상품 영역
--   상품을 상의·티셔츠처럼 묶는 분류 하나
-- 가리키는 표 (FK):
--   PARENT_CATEGORY_ID → 카테고리(CATEGORY).CATEGORY_ID   [FKP_CAT_PARENT]
-- 이 표를 가리키는 표:
--   카테고리(CATEGORY).PARENT_CATEGORY_ID → CATEGORY_ID   [FKP_CAT_PARENT]
--   쿠폰(COUPON).TARGET_CATEGORY_ID → CATEGORY_ID   [FKX_COUPON_CAT]
--   상품(PRODUCT).CATEGORY_ID → CATEGORY_ID   [FKP_PRODUCT_CAT]
-- 칸 설명은 각 칸 COMMENT (이름 · 왜 있는지), 규칙은 CHECK·UNIQUE·FK와 아래 트리거. 원본: mmd/상품.mmd
-- ============================================================================
SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs;
SET FOREIGN_KEY_CHECKS = 0;
SET SESSION sql_mode = CONCAT(@@SESSION.sql_mode, ',PIPES_AS_CONCAT');

DROP TABLE IF EXISTS `CATEGORY`;
CREATE TABLE `CATEGORY` (
  `CATEGORY_ID` bigint NOT NULL AUTO_INCREMENT COMMENT '카테고리ID · 상품을 상의·티셔츠처럼 묶는 분류 하나',
  `PARENT_CATEGORY_ID` bigint DEFAULT NULL COMMENT '상위카테고리ID · 티셔츠의 상위가 상의인 것처럼 메뉴 단계를 만들려고 (대분류면 비어 있음)',
  `DEPTH` int NOT NULL COMMENT '단계 · 대분류(1)인지 소분류(2)인지',
  `CATEGORY_CODE` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '카테고리코드 · 카테고리 주소(URL)와 외부 연동에 쓰는 고정 코드 (이름을 바꿔도 주소가 바뀌지 않게, 예 /category/OUTER-JK)',
  `CATEGORY_NAME` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '카테고리이름 · 메뉴에 보이는 이름',
  `SORT_ORDER` int NOT NULL COMMENT '표시순서 · 같은 단계에서 메뉴에 보이는 순서',
  `USE_YN` char(1) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '사용여부 · 메뉴에서 숨길지',
  `CREATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '만든사람 · 이 행을 누가 만들었는지 (문제가 생기면 따라가 보려고)',
  `CREATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '만든일시 · 이 행을 언제 만들었는지',
  `UPDATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '고친사람 · 이 행을 마지막으로 누가 고쳤는지',
  `UPDATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '고친일시 · 이 행을 마지막으로 언제 고쳤는지',
  PRIMARY KEY (`CATEGORY_ID`),
  UNIQUE KEY `UQ_CATEGORY_CODE` (`CATEGORY_CODE`),
  KEY `FKP_CAT_PARENT` (`PARENT_CATEGORY_ID`),
  CONSTRAINT `FKP_CAT_PARENT` FOREIGN KEY (`PARENT_CATEGORY_ID`) REFERENCES `CATEGORY` (`CATEGORY_ID`),
  CONSTRAINT `CK_CAT_DEPTH` CHECK ((((`DEPTH` = 1) and (`PARENT_CATEGORY_ID` is null)) or ((`DEPTH` = 2) and (`PARENT_CATEGORY_ID` is not null)))),
  CONSTRAINT `CK_CAT_YN` CHECK ((`USE_YN` in (_utf8mb4'Y',_utf8mb4'N'))),
  CONSTRAINT `CK_CATEGORY_CODE` CHECK (regexp_like(`CATEGORY_CODE`,_utf8mb4'^[A-Z0-9]+(-[A-Z0-9]+)*$',_utf8mb4'c'))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_as_cs COMMENT='카테고리';

-- 트리거 2개
DELIMITER //
DROP TRIGGER IF EXISTS `TRG_CATEGORY_CODE_LOCK`//
CREATE TRIGGER `TRG_CATEGORY_CODE_LOCK` BEFORE UPDATE ON `CATEGORY` FOR EACH ROW BEGIN
    IF IFNULL(@load_mode, 0) = 0 AND NOT (NEW.CATEGORY_CODE <=> OLD.CATEGORY_CODE) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = '-20418 TRG_CATEGORY_CODE_LOCK 카테고리코드는 주소(URL)라 바꾸지 않음 (이름만 바꾸거나, 새 카테고리를 만들고 이 카테고리는 사용여부 N)';
    END IF;
END//

DROP TRIGGER IF EXISTS `TRG_CATEGORY_NO_DELETE`//
CREATE TRIGGER `TRG_CATEGORY_NO_DELETE` BEFORE DELETE ON `CATEGORY` FOR EACH ROW BEGIN
    IF IFNULL(@load_mode, 0) = 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = '-20419 TRG_CATEGORY_NO_DELETE 카테고리는 지우지 않음 (사용여부 N으로 숨김)';
    END IF;
END//

DELIMITER ;
SET FOREIGN_KEY_CHECKS = 1;

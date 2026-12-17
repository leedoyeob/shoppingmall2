-- ============================================================================
-- 연관상품 (RELATED_PRODUCT) · 상품 영역
--   이 상품의 상세 화면에
-- 가리키는 표 (FK):
--   PRODUCT_ID → 상품(PRODUCT).PRODUCT_ID   [FKP_REL_BASE]
--   RELATED_PRODUCT_ID → 상품(PRODUCT).PRODUCT_ID   [FKP_REL_TARGET]
-- 칸 설명은 각 칸 COMMENT (이름 · 왜 있는지), 규칙은 CHECK·UNIQUE·FK와 아래 트리거. 원본: mmd/상품.mmd
-- ============================================================================
SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs;
SET FOREIGN_KEY_CHECKS = 0;
SET SESSION sql_mode = CONCAT(@@SESSION.sql_mode, ',PIPES_AS_CONCAT');

DROP TABLE IF EXISTS `RELATED_PRODUCT`;
CREATE TABLE `RELATED_PRODUCT` (
  `PRODUCT_ID` bigint NOT NULL COMMENT '상품ID · 이 상품의 상세 화면에',
  `RELATED_PRODUCT_ID` bigint NOT NULL COMMENT '함께보여줄상품ID · 함께 보여 줄 상품 (비슷한 상품·같이 입기 좋은 상품으로 구매를 늘리려고)',
  `RELATION_TYPE` varchar(30) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '연관종류 · 비슷한 상품인지 코디 상품인지',
  `SORT_ORDER` int NOT NULL COMMENT '표시순서 · 보이는 순서',
  `CREATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '만든사람 · 이 행을 누가 만들었는지 (문제가 생기면 따라가 보려고)',
  `CREATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '만든일시 · 이 행을 언제 만들었는지',
  `UPDATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '고친사람 · 이 행을 마지막으로 누가 고쳤는지',
  `UPDATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '고친일시 · 이 행을 마지막으로 언제 고쳤는지',
  PRIMARY KEY (`PRODUCT_ID`,`RELATED_PRODUCT_ID`),
  KEY `FKP_REL_TARGET` (`RELATED_PRODUCT_ID`),
  CONSTRAINT `FKP_REL_BASE` FOREIGN KEY (`PRODUCT_ID`) REFERENCES `PRODUCT` (`PRODUCT_ID`),
  CONSTRAINT `FKP_REL_TARGET` FOREIGN KEY (`RELATED_PRODUCT_ID`) REFERENCES `PRODUCT` (`PRODUCT_ID`),
  CONSTRAINT `CK_REL_RULE` CHECK (((`PRODUCT_ID` <> `RELATED_PRODUCT_ID`) and (`RELATION_TYPE` in (_utf8mb4'비슷한상품',_utf8mb4'코디상품'))))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_as_cs COMMENT='연관상품';
SET FOREIGN_KEY_CHECKS = 1;

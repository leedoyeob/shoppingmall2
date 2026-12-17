-- ============================================================================
-- 반품상품등급 (RETURN_GRADE) · 주문 영역
--   돌아온 상품 등급 (A·B·C)
-- 이 표를 가리키는 표:
--   반품검수(CLAIM_INSPECTION).INSPECTION_GRADE → GRADE_CODE   [FK_CINSP_GRADE]
-- 칸 설명은 각 칸 COMMENT (이름 · 왜 있는지), 규칙은 CHECK·UNIQUE·FK와 아래 트리거. 원본: mmd/주문.mmd
-- ============================================================================
SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs;
SET FOREIGN_KEY_CHECKS = 0;
SET SESSION sql_mode = CONCAT(@@SESSION.sql_mode, ',PIPES_AS_CONCAT');

DROP TABLE IF EXISTS `RETURN_GRADE`;
CREATE TABLE `RETURN_GRADE` (
  `GRADE_CODE` varchar(10) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '등급코드 · 돌아온 상품 등급 (A·B·C)',
  `GRADE_NAME` varchar(50) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '등급이름 · 등급을 사람이 알아보는 이름 (예 A급 새 상품 수준)',
  `GRADE_RULE` varchar(500) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '등급기준 · 어떤 상태면 이 등급인지 (검수자가 같은 기준으로 판정하려고)',
  `DISCOUNT_RATE` decimal(5,2) DEFAULT NULL COMMENT '재판매할인율 · 이 등급 상품을 다시 팔 때 깎아 줄 비율',
  `SALE_CHANNEL` varchar(30) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '재판매곳 · 정상몰·리퍼관·아울렛·폐기 중 어디서 팔지',
  `RESTOCK_YN` char(1) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '정상재고여부 · 정상 재고로 되돌리는 등급인지',
  `SORT_ORDER` int DEFAULT NULL COMMENT '표시순서 · 화면에 보일 순서',
  `USE_YN` char(1) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '사용여부 · 지금 쓰는 등급인지',
  `CREATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '만든사람 · 이 행을 누가 만들었는지 (문제가 생기면 따라가 보려고)',
  `CREATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '만든일시 · 이 행을 언제 만들었는지',
  `UPDATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '고친사람 · 이 행을 마지막으로 누가 고쳤는지',
  `UPDATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '고친일시 · 이 행을 마지막으로 언제 고쳤는지',
  PRIMARY KEY (`GRADE_CODE`),
  CONSTRAINT `CK_RGRADE_CHANNEL` CHECK (((`SALE_CHANNEL` is null) or (`SALE_CHANNEL` in (_utf8mb4'정상몰',_utf8mb4'리퍼관',_utf8mb4'아울렛',_utf8mb4'폐기')))),
  CONSTRAINT `CK_RGRADE_RESTOCK` CHECK (((`RESTOCK_YN` is null) or (`RESTOCK_YN` in (_utf8mb4'Y',_utf8mb4'N'))))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_as_cs COMMENT='반품상품등급';
SET FOREIGN_KEY_CHECKS = 1;

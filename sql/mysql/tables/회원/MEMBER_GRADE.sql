-- ============================================================================
-- 회원등급 (MEMBER_GRADE) · 회원 영역
--   회원 등급 하나 (구매 금액에 따라 혜택을 다르게 주려고)
-- 이 표를 가리키는 표:
--   쿠폰(COUPON).TARGET_GRADE_ID → GRADE_ID   [FKM_COUPON_GRADE]
--   회원(MEMBER).GRADE_ID → GRADE_ID   [FKM_MEMBER_GRADE]
-- 칸 설명은 각 칸 COMMENT (이름 · 왜 있는지), 규칙은 CHECK·UNIQUE·FK와 아래 트리거. 원본: mmd/회원.mmd
-- ============================================================================
SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs;
SET FOREIGN_KEY_CHECKS = 0;
SET SESSION sql_mode = CONCAT(@@SESSION.sql_mode, ',PIPES_AS_CONCAT');

DROP TABLE IF EXISTS `MEMBER_GRADE`;
CREATE TABLE `MEMBER_GRADE` (
  `GRADE_ID` bigint NOT NULL AUTO_INCREMENT COMMENT '등급ID · 회원 등급 하나 (구매 금액에 따라 혜택을 다르게 주려고)',
  `GRADE_NAME` varchar(30) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '등급이름 · 브론즈·실버·골드',
  `GRADE_STATUS` varchar(10) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '등급상태 · 쓰는 등급인지',
  `GRADE_LEVEL` int NOT NULL COMMENT '등급순서 · 높은 등급일수록 큰 숫자 (승급·강등 판단)',
  `EVAL_MONTHS` int NOT NULL COMMENT '산정개월 · 최근 몇 개월 구매로 등급을 정하는지',
  `UPGRADE_AMOUNT` bigint NOT NULL COMMENT '승급기준금액 · 이 금액 이상 사면 이 등급',
  `POINT_RATE` decimal(5,2) NOT NULL COMMENT '적립률 · 산 금액의 몇 %를 적립해 주는지',
  `DISCOUNT_RATE` decimal(5,2) NOT NULL COMMENT '할인율 · 늘 깎아 주는 비율',
  `FREE_SHIPPING_YN` char(1) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '무료배송여부 · 이 등급은 배송비를 받지 않는지',
  `CREATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '만든사람 · 이 행을 누가 만들었는지 (문제가 생기면 따라가 보려고)',
  `CREATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '만든일시 · 이 행을 언제 만들었는지',
  `UPDATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '고친사람 · 이 행을 마지막으로 누가 고쳤는지',
  `UPDATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '고친일시 · 이 행을 마지막으로 언제 고쳤는지',
  PRIMARY KEY (`GRADE_ID`),
  UNIQUE KEY `UQ_GRADE_NAME` (`GRADE_NAME`),
  UNIQUE KEY `UQ_GRADE_LEVEL` (`GRADE_LEVEL`),
  CONSTRAINT `CK_GRADE_RATE` CHECK (((`POINT_RATE` between 0 and 100) and (`DISCOUNT_RATE` between 0 and 100))),
  CONSTRAINT `CK_GRADE_RULE` CHECK (((`FREE_SHIPPING_YN` in (_utf8mb4'Y',_utf8mb4'N')) and (`EVAL_MONTHS` >= 1) and (`UPGRADE_AMOUNT` >= 0) and (`GRADE_LEVEL` >= 1))),
  CONSTRAINT `CK_GRADE_STATUS` CHECK ((`GRADE_STATUS` in (_utf8mb4'사용',_utf8mb4'사용중지')))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_as_cs COMMENT='회원등급';
SET FOREIGN_KEY_CHECKS = 1;

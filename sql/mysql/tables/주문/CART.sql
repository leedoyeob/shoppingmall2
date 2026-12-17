-- ============================================================================
-- 장바구니 (CART) · 주문 영역
--   장바구니에 담긴 상품 한 줄
-- 가리키는 표 (FK):
--   MEMBER_ID → 회원(MEMBER).MEMBER_ID   [FKX_CART_MEMBER]
--   PRODUCT_ID,OPTION_SEQ → 상품옵션(PRODUCT_OPTION).PRODUCT_ID,OPTION_SEQ   [FKX_CART_OPTION]
-- 칸 설명은 각 칸 COMMENT (이름 · 왜 있는지), 규칙은 CHECK·UNIQUE·FK와 아래 트리거. 원본: mmd/주문.mmd
-- ============================================================================
SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs;
SET FOREIGN_KEY_CHECKS = 0;
SET SESSION sql_mode = CONCAT(@@SESSION.sql_mode, ',PIPES_AS_CONCAT');

DROP TABLE IF EXISTS `CART`;
CREATE TABLE `CART` (
  `CART_ID` bigint NOT NULL AUTO_INCREMENT COMMENT '장바구니ID · 장바구니에 담긴 상품 한 줄',
  `MEMBER_ID` bigint DEFAULT NULL COMMENT '회원ID · 담은 회원 (비회원이면 비어 있음)',
  `GUEST_KEY` varchar(100) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '비회원쿠키 · 로그인 안 한 사람을 구분하는 브라우저 값 (회원이면 비어 있음)',
  `PRODUCT_ID` bigint DEFAULT NULL COMMENT '상품ID · 담은 상품',
  `OPTION_SEQ` int DEFAULT NULL COMMENT '옵션번호 · 담은 옵션',
  `QUANTITY` int DEFAULT NULL COMMENT '수량 · 담은 개수',
  `PRICE_WHEN_ADDED` bigint DEFAULT NULL COMMENT '담을때가격 · 담은 뒤 가격이 바뀌면 알려 주려고 담을 때 가격을 남김',
  `SELECTED_YN` char(1) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '주문선택여부 · 주문할 상품으로 체크했는지',
  `CREATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '만든사람 · 이 행을 누가 만들었는지 (문제가 생기면 따라가 보려고)',
  `CREATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '만든일시 · 이 행을 언제 만들었는지',
  `UPDATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '고친사람 · 이 행을 마지막으로 누가 고쳤는지',
  `UPDATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '고친일시 · 이 행을 마지막으로 언제 고쳤는지',
  PRIMARY KEY (`CART_ID`),
  UNIQUE KEY `UQ_CART_LINE` (((case when ((`MEMBER_ID` is null) and (`GUEST_KEY` is null) and (`PRODUCT_ID` is null) and (`OPTION_SEQ` is null)) then NULL else cast(ifnull(`MEMBER_ID`,-(1)) as signed) end)),((case when ((`MEMBER_ID` is null) and (`GUEST_KEY` is null) and (`PRODUCT_ID` is null) and (`OPTION_SEQ` is null)) then NULL else cast(ifnull(`GUEST_KEY`,_utf8mb4'~') as char(100) charset utf8mb4) end)),((case when ((`MEMBER_ID` is null) and (`GUEST_KEY` is null) and (`PRODUCT_ID` is null) and (`OPTION_SEQ` is null)) then NULL else cast(ifnull(`PRODUCT_ID`,-(1)) as signed) end)),((case when ((`MEMBER_ID` is null) and (`GUEST_KEY` is null) and (`PRODUCT_ID` is null) and (`OPTION_SEQ` is null)) then NULL else cast(ifnull(`OPTION_SEQ`,-(1)) as signed) end))),
  KEY `FKX_CART_MEMBER` (`MEMBER_ID`),
  KEY `FKX_CART_OPTION` (`PRODUCT_ID`,`OPTION_SEQ`),
  CONSTRAINT `FKX_CART_MEMBER` FOREIGN KEY (`MEMBER_ID`) REFERENCES `MEMBER` (`MEMBER_ID`),
  CONSTRAINT `FKX_CART_OPTION` FOREIGN KEY (`PRODUCT_ID`, `OPTION_SEQ`) REFERENCES `PRODUCT_OPTION` (`PRODUCT_ID`, `OPTION_SEQ`),
  CONSTRAINT `CK_CART_SELECTED` CHECK (((`SELECTED_YN` is null) or (`SELECTED_YN` in (_utf8mb4'Y',_utf8mb4'N'))))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_as_cs COMMENT='장바구니';
SET FOREIGN_KEY_CHECKS = 1;

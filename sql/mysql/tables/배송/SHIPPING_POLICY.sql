-- ============================================================================
-- 배송정책 (SHIPPING_POLICY) · 배송 영역
--   배송비·반품지 설정 한 줄 (기본 1줄 + 제주·섬 지역 줄)
-- 칸 설명은 각 칸 COMMENT (이름 · 왜 있는지), 규칙은 CHECK·UNIQUE·FK와 아래 트리거. 원본: mmd/배송.mmd
-- ============================================================================
SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs;
SET FOREIGN_KEY_CHECKS = 0;
SET SESSION sql_mode = CONCAT(@@SESSION.sql_mode, ',PIPES_AS_CONCAT');

DROP TABLE IF EXISTS `SHIPPING_POLICY`;
CREATE TABLE `SHIPPING_POLICY` (
  `SHIPPING_POLICY_ID` bigint NOT NULL AUTO_INCREMENT COMMENT '배송정책ID · 배송비·반품지 설정 한 줄 (기본 1줄 + 제주·섬 지역 줄)',
  `POLICY_TYPE` varchar(20) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '정책종류 · 기본 설정인지 제주·도서산간 지역 설정인지',
  `APPLIED_AT` datetime NOT NULL COMMENT '적용시작일시 · 이때부터 이 설정을 씀 (바꿀 때 새 줄을 넣어 예전 주문의 배송비를 설명할 수 있게)',
  `BASE_FEE` bigint DEFAULT NULL COMMENT '기본배송비 · 일반 배송비',
  `FREE_THRESHOLD` bigint DEFAULT NULL COMMENT '무료배송기준금액 · 이 금액 이상 사면 배송비를 받지 않음',
  `RETURN_FEE` bigint DEFAULT NULL COMMENT '반품배송비 · 고객 사정 반품 때 받는 배송비 (편도)',
  `EXCHANGE_FEE` bigint DEFAULT NULL COMMENT '교환배송비 · 고객 사정 교환 때 받는 배송비 (왕복)',
  `RETURN_ZIPCODE` varchar(5) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '반품지우편번호 · 반품을 보낼 창고 우편번호',
  `RETURN_ADDRESS` varchar(200) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '반품지주소 · 반품을 보낼 창고 주소',
  `RETURN_RECEIVER` varchar(50) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '반품지받는사람 · 반품 받는 곳 이름',
  `RETURN_PHONE` varchar(20) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '반품지연락처 · 반품 받는 곳 전화',
  `SHIPPING_GUIDE` varchar(2000) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '배송안내문구 · 상품 상세 아래 보여 줄 배송 안내',
  `RETURN_GUIDE` varchar(2000) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '반품안내문구 · 교환·반품 가능 기간과 안 되는 경우 안내',
  `ZIPCODE_FROM` varchar(5) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '구간시작우편번호 · 추가 배송비를 받는 우편번호 구간의 시작',
  `ZIPCODE_TO` varchar(5) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '구간끝우편번호 · 구간의 끝',
  `AREA_NAME` varchar(100) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '지역이름 · 제주·울릉 같은 이름',
  `EXTRA_FEE` bigint DEFAULT NULL COMMENT '지역추가배송비 · 이 지역이면 더 받는 배송비',
  `EXTRA_RETURN_FEE` bigint DEFAULT NULL COMMENT '지역반품추가배송비 · 이 지역에서 반품·교환을 가져올 때 더 받는 배송비',
  `CREATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '만든사람 · 이 행을 누가 만들었는지 (문제가 생기면 따라가 보려고)',
  `CREATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '만든일시 · 이 행을 언제 만들었는지',
  `UPDATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '고친사람 · 이 행을 마지막으로 누가 고쳤는지',
  `UPDATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '고친일시 · 이 행을 마지막으로 언제 고쳤는지',
  PRIMARY KEY (`SHIPPING_POLICY_ID`),
  CONSTRAINT `CK_SP_AREA` CHECK (((`POLICY_TYPE` = _utf8mb4'기본') or ((`ZIPCODE_FROM` is not null) and (`ZIPCODE_TO` is not null) and (`AREA_NAME` is not null) and (`EXTRA_FEE` is not null) and (`EXTRA_RETURN_FEE` is not null) and (`BASE_FEE` is null) and (`FREE_THRESHOLD` is null) and (`RETURN_FEE` is null) and (`EXCHANGE_FEE` is null) and (`RETURN_ZIPCODE` is null)))),
  CONSTRAINT `CK_SP_BASE` CHECK (((`POLICY_TYPE` <> _utf8mb4'기본') or ((`BASE_FEE` is not null) and (`FREE_THRESHOLD` is not null) and (`RETURN_FEE` is not null) and (`EXCHANGE_FEE` is not null) and (`RETURN_ZIPCODE` is not null) and (`RETURN_ADDRESS` is not null) and (`RETURN_RECEIVER` is not null) and (`RETURN_PHONE` is not null) and (`ZIPCODE_FROM` is null) and (`ZIPCODE_TO` is null) and (`AREA_NAME` is null) and (`EXTRA_FEE` is null) and (`EXTRA_RETURN_FEE` is null)))),
  CONSTRAINT `CK_SP_FEE` CHECK (((ifnull(`BASE_FEE`,0) >= 0) and (ifnull(`FREE_THRESHOLD`,0) >= 0) and (ifnull(`RETURN_FEE`,0) >= 0) and (ifnull(`EXCHANGE_FEE`,0) >= 0) and (ifnull(`EXTRA_FEE`,0) >= 0) and (ifnull(`EXTRA_RETURN_FEE`,0) >= 0))),
  CONSTRAINT `CK_SP_TYPE` CHECK ((`POLICY_TYPE` in (_utf8mb4'기본',_utf8mb4'제주',_utf8mb4'도서산간'))),
  CONSTRAINT `CK_SP_ZIP` CHECK (((`ZIPCODE_FROM` is null) or (`ZIPCODE_FROM` <= `ZIPCODE_TO`)))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_as_cs COMMENT='배송정책';
SET FOREIGN_KEY_CHECKS = 1;

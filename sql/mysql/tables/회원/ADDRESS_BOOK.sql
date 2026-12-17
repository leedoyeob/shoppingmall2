-- ============================================================================
-- 배송주소록 (ADDRESS_BOOK) · 회원 영역
--   회원이 저장해 둔 배송지 한 줄 (주문할 때 다시 입력하지 않게)
-- 가리키는 표 (FK):
--   MEMBER_ID → 회원(MEMBER).MEMBER_ID   [FKM_ADDR_MEMBER]
-- 칸 설명은 각 칸 COMMENT (이름 · 왜 있는지), 규칙은 CHECK·UNIQUE·FK와 아래 트리거. 원본: mmd/회원.mmd
-- ============================================================================
SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs;
SET FOREIGN_KEY_CHECKS = 0;
SET SESSION sql_mode = CONCAT(@@SESSION.sql_mode, ',PIPES_AS_CONCAT');

DROP TABLE IF EXISTS `ADDRESS_BOOK`;
CREATE TABLE `ADDRESS_BOOK` (
  `ADDRESS_ID` bigint NOT NULL AUTO_INCREMENT COMMENT '주소록ID · 회원이 저장해 둔 배송지 한 줄 (주문할 때 다시 입력하지 않게)',
  `MEMBER_ID` bigint NOT NULL COMMENT '회원ID · 주소록 주인',
  `DEFAULT_YN` char(1) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '기본배송지여부 · 주문서에 먼저 채울 주소인지 (회원당 하나)',
  `ADDRESS_ALIAS` varchar(30) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '별칭 · 집·회사 같은 이름',
  `RECEIVER_NAME` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '받는사람 · 택배를 받을 사람',
  `ZIPCODE` varchar(5) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '우편번호 · 우편번호',
  `BASE_ADDRESS` varchar(200) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '기본주소 · 주소 검색으로 고른 도로명 주소',
  `DETAIL_ADDRESS` varchar(200) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '상세주소 · 동·호수',
  `RECEIVER_TEL` varchar(20) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '받는사람집전화 · 추가 연락처',
  `RECEIVER_PHONE` varchar(20) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '받는사람휴대폰 · 택배 기사가 연락할 번호',
  `CREATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '만든사람 · 이 행을 누가 만들었는지 (문제가 생기면 따라가 보려고)',
  `CREATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '만든일시 · 이 행을 언제 만들었는지',
  `UPDATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '고친사람 · 이 행을 마지막으로 누가 고쳤는지',
  `UPDATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '고친일시 · 이 행을 마지막으로 언제 고쳤는지',
  PRIMARY KEY (`ADDRESS_ID`),
  UNIQUE KEY `UX_ADDR_DEFAULT` (((case when (`DEFAULT_YN` = _utf8mb4'Y') then `MEMBER_ID` end))),
  KEY `FKM_ADDR_MEMBER` (`MEMBER_ID`),
  CONSTRAINT `FKM_ADDR_MEMBER` FOREIGN KEY (`MEMBER_ID`) REFERENCES `MEMBER` (`MEMBER_ID`),
  CONSTRAINT `CK_ADDR_VALUES` CHECK (((`DEFAULT_YN` in (_utf8mb4'Y',_utf8mb4'N')) and regexp_like(`ZIPCODE`,_utf8mb4'^[0-9]{5}$') and regexp_like(`RECEIVER_PHONE`,_utf8mb4'^[0-9-]+$')))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_as_cs COMMENT='배송주소록';
SET FOREIGN_KEY_CHECKS = 1;

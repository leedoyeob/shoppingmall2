-- ============================================================================
-- 약관 (TERMS) · 회원 영역
--   약관 한 버전
-- 이 표를 가리키는 표:
--   주문(ORDERS).TERMS_ID → TERMS_ID   [FKX_ORDERS_TERMS]
--   약관동의이력(TERMS_AGREEMENT).TERMS_ID → TERMS_ID   [FKM_TAGREE_TERMS]
-- 칸 설명은 각 칸 COMMENT (이름 · 왜 있는지), 규칙은 CHECK·UNIQUE·FK와 아래 트리거. 원본: mmd/회원.mmd
-- ============================================================================
SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs;
SET FOREIGN_KEY_CHECKS = 0;
SET SESSION sql_mode = CONCAT(@@SESSION.sql_mode, ',PIPES_AS_CONCAT');

DROP TABLE IF EXISTS `TERMS`;
CREATE TABLE `TERMS` (
  `TERMS_ID` bigint NOT NULL AUTO_INCREMENT COMMENT '약관ID · 약관 한 버전',
  `TERMS_TYPE` varchar(30) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '약관종류 · 이용약관·개인정보·광고 수신·주문 안내 중 무엇인지',
  `TERMS_VERSION` int NOT NULL COMMENT '버전 · 약관을 고칠 때마다 새 버전 (누가 어느 버전에 동의했는지 남기려고)',
  `REQUIRED_YN` char(1) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '필수동의여부 · 동의해야만 가입할 수 있는 약관인지',
  `TERMS_CONTENT` mediumtext COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '약관내용 · 약관 전문',
  `TERMS_STATUS` varchar(10) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '약관상태 · 작성중·시행예정·시행중·종료',
  `EFFECTIVE_DATE` datetime NOT NULL COMMENT '시행일 · 이 버전이 적용되는 날',
  `CREATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '만든사람 · 이 행을 누가 만들었는지 (문제가 생기면 따라가 보려고)',
  `CREATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '만든일시 · 이 행을 언제 만들었는지',
  `UPDATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '고친사람 · 이 행을 마지막으로 누가 고쳤는지',
  `UPDATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '고친일시 · 이 행을 마지막으로 언제 고쳤는지',
  PRIMARY KEY (`TERMS_ID`),
  UNIQUE KEY `UQ_TERMS_VERSION` (`TERMS_TYPE`,`TERMS_VERSION`),
  CONSTRAINT `CK_TERMS_STATUS` CHECK ((`TERMS_STATUS` in (_utf8mb4'작성중',_utf8mb4'시행예정',_utf8mb4'시행중',_utf8mb4'종료'))),
  CONSTRAINT `CK_TERMS_TYPE` CHECK ((`TERMS_TYPE` in (_utf8mb4'이용약관',_utf8mb4'개인정보',_utf8mb4'쇼핑정보 수신',_utf8mb4'주문고지'))),
  CONSTRAINT `CK_TERMS_YN` CHECK (((`REQUIRED_YN` in (_utf8mb4'Y',_utf8mb4'N')) and (`TERMS_VERSION` >= 1)))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_as_cs COMMENT='약관';
SET FOREIGN_KEY_CHECKS = 1;

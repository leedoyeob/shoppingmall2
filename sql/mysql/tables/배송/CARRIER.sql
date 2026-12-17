-- ============================================================================
-- 택배사 (CARRIER) · 배송 영역
--   택배사 번호 (배송 조회 서비스와 같은 번호를 써서 바로 조회하려고)
-- 이 표를 가리키는 표:
--   택배계약(CARRIER_CONTRACT).CARRIER_CODE → CARRIER_CODE   [FK_CONTRACT_CARRIER]
--   발송(DISPATCH).CARRIER_CODE → CARRIER_CODE   [FK_DSP_CARRIER]
-- 칸 설명은 각 칸 COMMENT (이름 · 왜 있는지), 규칙은 CHECK·UNIQUE·FK와 아래 트리거. 원본: mmd/배송.mmd
-- ============================================================================
SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs;
SET FOREIGN_KEY_CHECKS = 0;
SET SESSION sql_mode = CONCAT(@@SESSION.sql_mode, ',PIPES_AS_CONCAT');

DROP TABLE IF EXISTS `CARRIER`;
CREATE TABLE `CARRIER` (
  `CARRIER_CODE` varchar(10) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '택배사코드 · 택배사 번호 (배송 조회 서비스와 같은 번호를 써서 바로 조회하려고)',
  `CARRIER_NAME` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '택배사이름 · CJ대한통운 등',
  `CARRIER_TYPE` varchar(10) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '택배사종류 · 택배인지 퀵인지',
  `CS_PHONE` varchar(30) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '고객센터번호 · 분실 문의 등 고객에게 안내할 번호',
  `TRACKING_URL_TEMPLATE` varchar(500) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '배송조회주소틀 · 운송장번호를 넣으면 조회 링크가 되는 주소',
  `USE_YN` char(1) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '사용여부 · 계약이 끝난 택배사를 지우지 않고 멈추려고 (예전 상자가 가리킴)',
  `CREATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '만든사람 · 이 행을 누가 만들었는지 (문제가 생기면 따라가 보려고)',
  `CREATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '만든일시 · 이 행을 언제 만들었는지',
  `UPDATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '고친사람 · 이 행을 마지막으로 누가 고쳤는지',
  `UPDATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '고친일시 · 이 행을 마지막으로 언제 고쳤는지',
  PRIMARY KEY (`CARRIER_CODE`),
  UNIQUE KEY `UQ_CARRIER_NAME` (`CARRIER_NAME`),
  CONSTRAINT `CK_CARRIER_PHONE` CHECK (((`CS_PHONE` is null) or regexp_like(`CS_PHONE`,_utf8mb4'^[0-9-]+$'))),
  CONSTRAINT `CK_CARRIER_TYPE` CHECK ((`CARRIER_TYPE` in (_utf8mb4'택배',_utf8mb4'퀵'))),
  CONSTRAINT `CK_CARRIER_USE` CHECK ((`USE_YN` in (_utf8mb4'Y',_utf8mb4'N')))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_as_cs COMMENT='택배사';
SET FOREIGN_KEY_CHECKS = 1;

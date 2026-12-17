-- ============================================================================
-- 배송문제처리단계 (DELIVERY_PROBLEM_STEP) · 배송 영역
--   어느 문제 종류의 처리 순서인지
-- 가리키는 표 (FK):
--   PROBLEM_TYPE_CODE → 배송문제유형(DELIVERY_PROBLEM_TYPE).PROBLEM_TYPE_CODE   [FK_DPS_TYPE]
-- 칸 설명은 각 칸 COMMENT (이름 · 왜 있는지), 규칙은 CHECK·UNIQUE·FK와 아래 트리거. 원본: mmd/배송.mmd
-- ============================================================================
SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs;
SET FOREIGN_KEY_CHECKS = 0;
SET SESSION sql_mode = CONCAT(@@SESSION.sql_mode, ',PIPES_AS_CONCAT');

DROP TABLE IF EXISTS `DELIVERY_PROBLEM_STEP`;
CREATE TABLE `DELIVERY_PROBLEM_STEP` (
  `PROBLEM_TYPE_CODE` varchar(30) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '문제종류코드 · 어느 문제 종류의 처리 순서인지',
  `STEP_NO` int NOT NULL COMMENT '단계순서 · 몇 번째로 할 일인지',
  `ACTION_TYPE` varchar(30) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '할일 · 이 단계에서 할 일 (원인 확인·문자 보내기 등)',
  `DUE_HOURS` int DEFAULT NULL COMMENT '기한시간 · 문제가 생기고 몇 시간 안에 해야 하는지 (늦은 처리를 찾으려고)',
  `REQUIRED_YN` char(1) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '꼭해야하나 · 빠뜨리면 안 되는 단계인지',
  `GUIDE` varchar(200) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '안내문구 · 담당자에게 보여 줄 설명',
  `CREATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '만든사람 · 이 행을 누가 만들었는지 (문제가 생기면 따라가 보려고)',
  `CREATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '만든일시 · 이 행을 언제 만들었는지',
  `UPDATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '고친사람 · 이 행을 마지막으로 누가 고쳤는지',
  `UPDATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '고친일시 · 이 행을 마지막으로 언제 고쳤는지',
  PRIMARY KEY (`PROBLEM_TYPE_CODE`,`STEP_NO`),
  UNIQUE KEY `UQ_DPS_ACTION` (`PROBLEM_TYPE_CODE`,`ACTION_TYPE`),
  CONSTRAINT `FK_DPS_TYPE` FOREIGN KEY (`PROBLEM_TYPE_CODE`) REFERENCES `DELIVERY_PROBLEM_TYPE` (`PROBLEM_TYPE_CODE`),
  CONSTRAINT `CK_DPS_ACTION` CHECK ((`ACTION_TYPE` in (_utf8mb4'원인확인',_utf8mb4'증빙등록',_utf8mb4'SMS발송',_utf8mb4'전화',_utf8mb4'지연알림',_utf8mb4'택배사문의',_utf8mb4'주소변경',_utf8mb4'수령장소변경',_utf8mb4'재배송일정등록',_utf8mb4'기사재배정',_utf8mb4'송장재발급',_utf8mb4'보류',_utf8mb4'재개',_utf8mb4'재발송',_utf8mb4'회수',_utf8mb4'환불',_utf8mb4'보상청구'))),
  CONSTRAINT `CK_DPS_YN` CHECK (((`REQUIRED_YN` in (_utf8mb4'Y',_utf8mb4'N')) and ((`DUE_HOURS` is null) or (`DUE_HOURS` > 0)) and (`STEP_NO` >= 1)))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_as_cs COMMENT='배송문제처리단계';
SET FOREIGN_KEY_CHECKS = 1;

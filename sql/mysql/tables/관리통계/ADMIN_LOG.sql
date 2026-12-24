-- ============================================================================
-- 관리자기록 (ADMIN_LOG) · 관리통계 영역
--   관리자가 한 일 한 건
-- 가리키는 표 (FK):
--   ADMIN_ID → 관리자(ADMIN).ADMIN_ID   [FK_AL_ADMIN]
--   TARGET_ADMIN_ID → 관리자(ADMIN).ADMIN_ID   [FK_AL_TARGET]
-- 이 표를 가리키는 표:
--   기록봉인(ADMIN_LOG_SEAL).ADMIN_LOG_ID → ADMIN_LOG_ID   [FK_ALS_LOG]
-- 칸 설명은 각 칸 COMMENT (이름 · 왜 있는지), 규칙은 CHECK·UNIQUE·FK와 아래 트리거. 원본: mmd/관리통계.mmd
-- ============================================================================
SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs;
SET FOREIGN_KEY_CHECKS = 0;
SET SESSION sql_mode = CONCAT(@@SESSION.sql_mode, ',PIPES_AS_CONCAT');

DROP TABLE IF EXISTS `ADMIN_LOG`;
CREATE TABLE `ADMIN_LOG` (
  `ADMIN_LOG_ID` bigint NOT NULL COMMENT '관리자기록ID · 관리자가 한 일 한 건',
  `ADMIN_ID` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '관리자ID · 한 사람',
  `LOG_TYPE` varchar(20) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '한일 · 로그인·조회·다운로드·등록·수정·취소·권한 변경 등',
  `MENU` varchar(20) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '메뉴 · 어느 메뉴에서 했는지',
  `TARGET_ADMIN_ID` varchar(50) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '대상관리자ID · 권한·상태를 바꿨다면 바뀐 관리자',
  `TARGET_TYPE` varchar(20) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '대상종류 · 무엇을 다뤘는지 (주문번호·회원ID·기타비용ID 등)',
  `TARGET_KEY` varchar(100) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '대상번호 · 그 번호',
  `ROW_COUNT` int DEFAULT NULL COMMENT '건수 · 몇 건을 보거나 내려받았는지',
  `OLD_VALUE` varchar(100) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '바뀌기전값 · 권한·상태가 바뀌기 전 값',
  `NEW_VALUE` varchar(100) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '바뀐후값 · 바뀐 뒤 값',
  `REASON` varchar(500) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '이유 · 개인정보 다운로드·비용 수정 같은 일의 이유 (다운로드는 꼭 적음)',
  `ACCESS_IP` varchar(45) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '접속IP · 어디서 했는지',
  `OCCURRED_AT` datetime NOT NULL COMMENT '일어난일시 · 언제 했는지 (기록은 2~3년 보관)',
  `CREATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '만든사람 · 이 행을 누가 만들었는지 (문제가 생기면 따라가 보려고)',
  `CREATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '만든일시 · 이 행을 언제 만들었는지',
  PRIMARY KEY (`ADMIN_LOG_ID`),
  KEY `FK_AL_ADMIN` (`ADMIN_ID`),
  KEY `FK_AL_TARGET` (`TARGET_ADMIN_ID`),
  CONSTRAINT `FK_AL_ADMIN` FOREIGN KEY (`ADMIN_ID`) REFERENCES `ADMIN` (`ADMIN_ID`),
  CONSTRAINT `FK_AL_TARGET` FOREIGN KEY (`TARGET_ADMIN_ID`) REFERENCES `ADMIN` (`ADMIN_ID`),
  CONSTRAINT `CK_AL_DOWNLOAD` CHECK (((`LOG_TYPE` <> _utf8mb4'다운로드') or ((`ROW_COUNT` is not null) and (`REASON` is not null)))),
  CONSTRAINT `CK_AL_MENU` CHECK (((`LOG_TYPE` not in (_utf8mb4'조회',_utf8mb4'다운로드',_utf8mb4'등록',_utf8mb4'수정',_utf8mb4'취소',_utf8mb4'인쇄',_utf8mb4'권한부여',_utf8mb4'권한변경',_utf8mb4'권한회수')) or (`MENU` is not null))),
  CONSTRAINT `CK_AL_MENU_VAL` CHECK (((`MENU` is null) or (`MENU` in (_utf8mb4'주문',_utf8mb4'결제',_utf8mb4'배송',_utf8mb4'상품',_utf8mb4'회원',_utf8mb4'알림',_utf8mb4'통계',_utf8mb4'손익통계',_utf8mb4'비용관리',_utf8mb4'관리자')))),
  CONSTRAINT `CK_AL_TARGET` CHECK (((`LOG_TYPE` not in (_utf8mb4'권한부여',_utf8mb4'권한변경',_utf8mb4'권한회수',_utf8mb4'상태변경',_utf8mb4'계정생성')) or (`TARGET_ADMIN_ID` is not null))),
  CONSTRAINT `CK_AL_TYPE` CHECK ((`LOG_TYPE` in (_utf8mb4'로그인',_utf8mb4'로그인실패',_utf8mb4'로그아웃',_utf8mb4'조회',_utf8mb4'다운로드',_utf8mb4'등록',_utf8mb4'수정',_utf8mb4'취소',_utf8mb4'인쇄',_utf8mb4'권한부여',_utf8mb4'권한변경',_utf8mb4'권한회수',_utf8mb4'상태변경',_utf8mb4'계정생성')))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_as_cs COMMENT='관리자기록';

-- 트리거 2개
DELIMITER //
DROP TRIGGER IF EXISTS `TRG_AL_GUARD_U`//
CREATE TRIGGER `TRG_AL_GUARD_U` BEFORE UPDATE ON `ADMIN_LOG` FOR EACH ROW main: BEGIN
    
    
    SET @err_msg = IFNULL(SUBSTRING('-20201 ' || ('TRG_AL_GUARD 기록 수정 금지: 관리자기록은 고치거나 지우지 않음'), 1, 128), '-20201 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;

END//

DROP TRIGGER IF EXISTS `TRG_AL_GUARD_D`//
CREATE TRIGGER `TRG_AL_GUARD_D` BEFORE DELETE ON `ADMIN_LOG` FOR EACH ROW main: BEGIN
    
    
    SET @err_msg = IFNULL(SUBSTRING('-20201 ' || ('TRG_AL_GUARD 기록 수정 금지: 관리자기록은 고치거나 지우지 않음'), 1, 128), '-20201 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;

END//

DELIMITER ;
SET FOREIGN_KEY_CHECKS = 1;

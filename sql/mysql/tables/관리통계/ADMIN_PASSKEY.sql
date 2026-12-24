-- ============================================================================
-- 관리자패스키 (ADMIN_PASSKEY) · 관리통계 영역
--   관리자가 등록한 기기 하나 (노트북 지문, 휴대폰, 보안 열쇠)
-- 가리키는 표 (FK):
--   ADMIN_ID → 관리자(ADMIN).ADMIN_ID   [FK_APK_ADMIN]
-- 칸 설명은 각 칸 COMMENT (이름 · 왜 있는지), 규칙은 CHECK·UNIQUE·FK와 아래 트리거. 원본: mmd/관리통계.mmd
-- ============================================================================
SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs;
SET FOREIGN_KEY_CHECKS = 0;
SET SESSION sql_mode = CONCAT(@@SESSION.sql_mode, ',PIPES_AS_CONCAT');

DROP TABLE IF EXISTS `ADMIN_PASSKEY`;
CREATE TABLE `ADMIN_PASSKEY` (
  `PASSKEY_ID` bigint NOT NULL AUTO_INCREMENT COMMENT '패스키ID · 관리자가 등록한 기기 하나 (노트북 지문, 휴대폰, 보안 열쇠)',
  `ADMIN_ID` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '관리자ID · 이 패스키의 주인',
  `CREDENTIAL_ID` varchar(700) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '기기열쇠번호 · 기기가 만든 열쇠 번호 (로그인할 때 어느 열쇠인지 찾으려고)',
  `PUBLIC_KEY_ENC` varchar(2000) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '공개키암호문 · 기기 서명을 확인하는 공개키',
  `SIGN_COUNT` bigint NOT NULL COMMENT '서명횟수 · 기기가 알려 준 서명 횟수 (줄어들면 복제된 열쇠)',
  `PASSKEY_NAME` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '이름 · 본인이 알아보는 이름 (예 사무실 노트북)',
  `LAST_USED_AT` datetime DEFAULT NULL COMMENT '마지막사용일시 · 마지막으로 이 패스키로 인증한 때 (안 쓰는 기기를 정리하려고)',
  `CREATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '만든사람 · 이 행을 누가 만들었는지 (문제가 생기면 따라가 보려고)',
  `CREATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '만든일시 · 이 행을 언제 만들었는지',
  `UPDATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '고친사람 · 이 행을 마지막으로 누가 고쳤는지',
  `UPDATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '고친일시 · 이 행을 마지막으로 언제 고쳤는지',
  PRIMARY KEY (`PASSKEY_ID`),
  UNIQUE KEY `UQ_APK_CREDENTIAL` (`CREDENTIAL_ID`),
  KEY `FK_APK_ADMIN` (`ADMIN_ID`),
  CONSTRAINT `FK_APK_ADMIN` FOREIGN KEY (`ADMIN_ID`) REFERENCES `ADMIN` (`ADMIN_ID`),
  CONSTRAINT `CK_APK_COUNT` CHECK ((`SIGN_COUNT` >= 0))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_as_cs COMMENT='관리자패스키';
SET FOREIGN_KEY_CHECKS = 1;

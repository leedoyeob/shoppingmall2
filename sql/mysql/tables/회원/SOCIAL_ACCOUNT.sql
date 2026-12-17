-- ============================================================================
-- 소셜계정 (SOCIAL_ACCOUNT) · 회원 영역
--   회원에 연결한 카카오·네이버 등 계정 하나 (다시 연결하면 새 줄, 연결 기록을 남기려고)
-- 가리키는 표 (FK):
--   MEMBER_ID → 회원(MEMBER).MEMBER_ID   [FKM_SOCIAL_MEMBER]
-- 칸 설명은 각 칸 COMMENT (이름 · 왜 있는지), 규칙은 CHECK·UNIQUE·FK와 아래 트리거. 원본: mmd/회원.mmd
-- ============================================================================
SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs;
SET FOREIGN_KEY_CHECKS = 0;
SET SESSION sql_mode = CONCAT(@@SESSION.sql_mode, ',PIPES_AS_CONCAT');

DROP TABLE IF EXISTS `SOCIAL_ACCOUNT`;
CREATE TABLE `SOCIAL_ACCOUNT` (
  `SOCIAL_ACCOUNT_ID` bigint NOT NULL AUTO_INCREMENT COMMENT '소셜계정ID · 회원에 연결한 카카오·네이버 등 계정 하나 (다시 연결하면 새 줄, 연결 기록을 남기려고)',
  `MEMBER_ID` bigint NOT NULL COMMENT '회원ID · 연결된 회원',
  `PROVIDER` varchar(10) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '소셜회사 · 카카오·네이버·구글·애플',
  `PROVIDER_USER_ID` varchar(100) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '소셜회원번호 · 그 회사가 준 사용자 번호 (이것으로 로그인한 사람을 찾음)',
  `LINK_STATUS` varchar(10) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '연결상태 · 연결중인지 해제했는지',
  `LINKED_AT` datetime NOT NULL COMMENT '연결일시 · 연결한 때',
  `LAST_SOCIAL_LOGIN_AT` datetime DEFAULT NULL COMMENT '마지막소셜로그인일시 · 이 소셜 계정으로 마지막 로그인한 때',
  `UNLINKED_AT` datetime DEFAULT NULL COMMENT '해제일시 · 연결을 끊은 때',
  `SOCIAL_EMAIL` varchar(100) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '소셜이메일 · 그 회사가 알려 준 이메일',
  `SOCIAL_EMAIL_VERIFIED_YN` char(1) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '소셜이메일인증여부 · 그 회사가 확인한 이메일인지',
  `SOCIAL_NICKNAME` varchar(50) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '소셜닉네임 · 그 회사의 닉네임',
  `PROFILE_IMAGE_URL` varchar(500) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '프로필사진 · 그 회사의 프로필 사진',
  `NAVER_AGE_RANGE` varchar(10) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '네이버연령대 · 네이버가 주는 나이대 (나이 확인 참고)',
  `APPLE_PRIVATE_EMAIL_YN` char(1) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '애플가린이메일여부 · 애플이 진짜 이메일을 가리고 대신 준 주소인지',
  `APPLE_FIRST_NAME` varchar(50) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '애플이름 · 애플이 처음 한 번만 주는 이름이라 받아 둠',
  `APPLE_REFRESH_TOKEN` varchar(500) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '애플연결값 · 탈퇴 때 애플 연결을 끊는 데 필요한 값 (암호화)',
  `CREATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '만든사람 · 이 행을 누가 만들었는지 (문제가 생기면 따라가 보려고)',
  `CREATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '만든일시 · 이 행을 언제 만들었는지',
  `UPDATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '고친사람 · 이 행을 마지막으로 누가 고쳤는지',
  `UPDATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '고친일시 · 이 행을 마지막으로 언제 고쳤는지',
  PRIMARY KEY (`SOCIAL_ACCOUNT_ID`),
  UNIQUE KEY `UX_SOCIAL_LINKED` (((case when (`LINK_STATUS` = _utf8mb4'연결중') then `PROVIDER` end)),((case when (`LINK_STATUS` = _utf8mb4'연결중') then `PROVIDER_USER_ID` end))),
  KEY `FKM_SOCIAL_MEMBER` (`MEMBER_ID`),
  CONSTRAINT `FKM_SOCIAL_MEMBER` FOREIGN KEY (`MEMBER_ID`) REFERENCES `MEMBER` (`MEMBER_ID`),
  CONSTRAINT `CK_SOCIAL_APPLE` CHECK (((`PROVIDER` = _utf8mb4'APPLE') or ((`APPLE_PRIVATE_EMAIL_YN` is null) and (`APPLE_FIRST_NAME` is null) and (`APPLE_REFRESH_TOKEN` is null)))),
  CONSTRAINT `CK_SOCIAL_NAVER` CHECK (((`PROVIDER` = _utf8mb4'NAVER') or (`NAVER_AGE_RANGE` is null))),
  CONSTRAINT `CK_SOCIAL_PROVIDER` CHECK ((`PROVIDER` in (_utf8mb4'KAKAO',_utf8mb4'NAVER',_utf8mb4'GOOGLE',_utf8mb4'APPLE'))),
  CONSTRAINT `CK_SOCIAL_STATUS` CHECK ((((`LINK_STATUS` = _utf8mb4'연결중') and (`UNLINKED_AT` is null)) or ((`LINK_STATUS` = _utf8mb4'해제') and (`UNLINKED_AT` is not null)))),
  CONSTRAINT `CK_SOCIAL_YN` CHECK (((ifnull(`SOCIAL_EMAIL_VERIFIED_YN`,_utf8mb4'N') in (_utf8mb4'Y',_utf8mb4'N')) and (ifnull(`APPLE_PRIVATE_EMAIL_YN`,_utf8mb4'N') in (_utf8mb4'Y',_utf8mb4'N'))))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_as_cs COMMENT='소셜계정';

-- 트리거 1개
DELIMITER //
DROP TRIGGER IF EXISTS `TRG_SOCIAL_UNLINK_END`//
CREATE TRIGGER `TRG_SOCIAL_UNLINK_END` BEFORE UPDATE ON `SOCIAL_ACCOUNT` FOR EACH ROW BEGIN
    IF OLD.LINK_STATUS = '해제' AND NOT (NEW.LINK_STATUS <=> OLD.LINK_STATUS) AND IFNULL(@load_mode, 0) = 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = '-20320 TRG_SOCIAL_UNLINK_END 해제한 소셜 연결은 되살리지 않음 (다시 연결하면 새 행)';
    END IF;
END//

DELIMITER ;
SET FOREIGN_KEY_CHECKS = 1;

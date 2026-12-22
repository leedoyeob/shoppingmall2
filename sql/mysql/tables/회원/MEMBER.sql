-- ============================================================================
-- 회원 (MEMBER) · 회원 영역
--   회원 계정 하나 (탈퇴 후 다시 가입하면 새 번호)
-- 가리키는 표 (FK):
--   GRADE_ID → 회원등급(MEMBER_GRADE).GRADE_ID   [FKM_MEMBER_GRADE]
-- 이 표를 가리키는 표:
--   계좌인증요청(ACCOUNT_VERIFICATION).MEMBER_ID → MEMBER_ID   [FKM_AVR_MEMBER]
--   배송주소록(ADDRESS_BOOK).MEMBER_ID → MEMBER_ID   [FKM_ADDR_MEMBER]
--   본인인증이력(AUTH_HISTORY).MEMBER_ID → MEMBER_ID   [FKM_AUTH_MEMBER]
--   장바구니(CART).MEMBER_ID → MEMBER_ID   [FKX_CART_MEMBER]
--   장바구니담기이력(CART_ADD_HISTORY).MEMBER_ID → MEMBER_ID   [FKX_CARTADD_MEMBER]
--   상담(CONSULTATION).MEMBER_ID → MEMBER_ID   [FKM_CONSULT_MEMBER]
--   관심상품(INTEREST).MEMBER_ID → MEMBER_ID   [FKX_INTEREST_MEMBER]
--   로그인이력(LOGIN_HISTORY).MEMBER_ID → MEMBER_ID   [FKM_LOGIN_MEMBER]
--   회원인증계좌(MEMBER_BANK_ACCOUNT).MEMBER_ID → MEMBER_ID   [FKM_MBA_MEMBER]
--   회원보유쿠폰(MEMBER_COUPON).MEMBER_ID → MEMBER_ID   [FKM_MCOUPON_MEMBER]
--   회원이력(MEMBER_HISTORY).MEMBER_ID → MEMBER_ID   [FKM_MHIST_MEMBER]
--   알림발송(NOTIFICATION).MEMBER_ID → MEMBER_ID   [FKX_NOTI_MEMBER]
--   주문(ORDERS).MEMBER_ID → MEMBER_ID   [FKX_ORDERS_MEMBER]
--   적립금내역(POINT_HISTORY).MEMBER_ID → MEMBER_ID   [FKM_POINT_MEMBER]
--   상품후기(REVIEW).MEMBER_ID → MEMBER_ID   [FKX_REVIEW_MEMBER]
--   소셜계정(SOCIAL_ACCOUNT).MEMBER_ID → MEMBER_ID   [FKM_SOCIAL_MEMBER]
--   약관동의이력(TERMS_AGREEMENT).MEMBER_ID → MEMBER_ID   [FKM_TAGREE_MEMBER]
-- 칸 설명은 각 칸 COMMENT (이름 · 왜 있는지), 규칙은 CHECK·UNIQUE·FK와 아래 트리거. 원본: mmd/회원.mmd
-- ============================================================================
SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs;
SET FOREIGN_KEY_CHECKS = 0;
SET SESSION sql_mode = CONCAT(@@SESSION.sql_mode, ',PIPES_AS_CONCAT');

DROP TABLE IF EXISTS `MEMBER`;
CREATE TABLE `MEMBER` (
  `MEMBER_ID` bigint NOT NULL AUTO_INCREMENT COMMENT '회원ID · 회원 계정 하나 (탈퇴 후 다시 가입하면 새 번호)',
  `MEMBER_NAME` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '이름 · 회원 이름',
  `MEMBER_PHONE` varchar(20) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '휴대폰 · 연락처 (다른 회원과 같아도 됨, 회원을 합치지 않음)',
  `MEMBER_EMAIL` varchar(100) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '이메일 · 이메일 (다른 회원과 같아도 됨)',
  `BIRTH_DATE` datetime DEFAULT NULL COMMENT '생년월일 · 생일 쿠폰 같은 혜택을 줄 때만 받음',
  `GENDER` varchar(10) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '성별 · 선택 입력 (상품 추천용)',
  `PHONE_VERIFIED_YN` char(1) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'N' COMMENT '휴대폰인증여부 · 휴대폰 주인인지 확인했는지 (알림·계정 찾기에 써도 되는지)',
  `PHONE_VERIFIED_AT` datetime DEFAULT NULL COMMENT '휴대폰인증일시 · 마지막으로 인증한 때',
  `EMAIL_VERIFIED_YN` char(1) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'N' COMMENT '이메일인증여부 · 이메일 주인인지 확인했는지',
  `EMAIL_VERIFIED_AT` datetime DEFAULT NULL COMMENT '이메일인증일시 · 마지막으로 인증한 때',
  `CI_ENC` varchar(200) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '본인확인값 · 본인인증 회사가 주는 사람 고유값 (암호화)',
  `DI_HASH` varchar(64) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '중복가입확인값 · 같은 사람이 여러 번 가입하는지 확인하는 값 (원문 대신 해시)',
  `GRADE_ID` bigint NOT NULL COMMENT '등급ID · 지금 회원 등급 (할인·적립률이 달라짐)',
  `MEMBER_STATUS` varchar(10) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '회원상태 · 정상·휴면·탈퇴·정지 (로그인·주문 가능 여부를 정함)',
  `JOIN_PATH` varchar(10) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '가입경로 · 직접 가입했는지 카카오·네이버 등으로 가입했는지',
  `JOINED_AT` datetime NOT NULL COMMENT '가입일시 · 가입한 때 (로그인 기록이 없으면 휴면 계산 기준)',
  `LAST_LOGIN_AT` datetime DEFAULT NULL COMMENT '마지막로그인일시 · 마지막으로 로그인에 성공한 때',
  `LOGIN_ID` varchar(50) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '로그인ID · 아이디로 로그인하는 회원의 아이디 (소셜만 쓰면 비어 있음)',
  `PASSWORD_HASH` varchar(100) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '비밀번호해시 · 비밀번호를 되돌릴 수 없게 바꾼 값 (원문은 저장하지 않음)',
  `PASSWORD_CHANGED_AT` datetime DEFAULT NULL COMMENT '비밀번호바꾼일시 · 오래 안 바꿨으면 바꾸라고 안내하려고',
  `LOGIN_FAIL_COUNT` int NOT NULL DEFAULT '0' COMMENT '로그인실패횟수 · 연속으로 틀린 횟수 (일정 횟수 넘으면 잠가서 남이 맞혀 보는 것을 막음)',
  `LOCKED_AT` datetime DEFAULT NULL COMMENT '잠금일시 · 계정을 잠근 때',
  `RESET_TOKEN_HASH` varchar(64) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '비밀번호재설정값 · 비밀번호 찾기 링크의 확인값 (해시로 저장)',
  `RESET_TOKEN_EXPIRES_AT` datetime DEFAULT NULL COMMENT '재설정만료일시 · 비밀번호 찾기 링크를 쓸 수 있는 마지막 때',
  `RESET_TOKEN_USED_AT` datetime DEFAULT NULL COMMENT '재설정사용일시 · 링크를 쓴 때 (한 번만 쓰게)',
  `NICKNAME` varchar(30) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '닉네임 · 후기에 보일 이름',
  `HEIGHT` int DEFAULT NULL COMMENT '키 · 후기 작성 때 자동으로 채우고 사이즈 추천에 씀',
  `WEIGHT` int DEFAULT NULL COMMENT '몸무게 · 사이즈 추천용 (후기에 보일지는 회원이 정함)',
  `SHOE_SIZE` int DEFAULT NULL COMMENT '신발사이즈 · 신발 사이즈 추천용',
  `TOTAL_POINT` bigint NOT NULL DEFAULT '0' COMMENT '적립금잔액 · 지금 쓸 수 있는 적립금 (적립금 기록을 넣으면 DB가 자동으로 맞춤, 화면에서 빨리 보여 주려고)',
  `SUSPEND_START_AT` datetime DEFAULT NULL COMMENT '정지시작일시 · 관리자가 이용을 정지한 때',
  `SUSPEND_END_AT` datetime DEFAULT NULL COMMENT '정지끝일시 · 정지가 풀리는 때 (영구 정지면 비어 있음)',
  `SUSPEND_REASON` varchar(500) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '정지이유 · 왜 정지했는지 (부정 사용 등)',
  `DORMANT_NOTICE_AT` datetime DEFAULT NULL COMMENT '휴면안내일시 · 휴면으로 바뀌기 전에 안내 알림을 보낸 때',
  `DORMANT_AT` datetime DEFAULT NULL COMMENT '휴면일시 · 휴면으로 바뀐 때 (개인정보를 따로 보관하는 기준)',
  `DORMANT_RELEASED_AT` datetime DEFAULT NULL COMMENT '휴면해제일시 · 본인 확인 후 다시 정상으로 돌아온 때',
  `WITHDRAWN_AT` datetime DEFAULT NULL COMMENT '탈퇴일시 · 탈퇴한 때',
  `WITHDRAW_REASON` varchar(200) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '탈퇴이유 · 탈퇴할 때 고른 이유 (서비스 개선용)',
  `WITHDRAW_CI_HASH` varchar(64) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '탈퇴본인확인값 · 탈퇴 후 바로 다시 가입해 혜택을 또 받는 것을 막으려고 남기는 값 (해시)',
  `PRIVACY_PURGE_DATE` datetime DEFAULT NULL COMMENT '개인정보파기예정일 · 보관 기간이 끝나 개인정보를 지울 날',
  `CREATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '만든사람 · 이 행을 누가 만들었는지 (문제가 생기면 따라가 보려고)',
  `CREATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '만든일시 · 이 행을 언제 만들었는지',
  `UPDATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '고친사람 · 이 행을 마지막으로 누가 고쳤는지',
  `UPDATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '고친일시 · 이 행을 마지막으로 언제 고쳤는지',
  PRIMARY KEY (`MEMBER_ID`),
  UNIQUE KEY `UQ_MEMBER_LOGIN` (`LOGIN_ID`),
  UNIQUE KEY `UQ_MEMBER_NICK` (`NICKNAME`),
  KEY `FKM_MEMBER_GRADE` (`GRADE_ID`),
  KEY `IX_MEMBER_DORMANT` (`MEMBER_STATUS`,(ifnull(`LAST_LOGIN_AT`,`JOINED_AT`))),
  CONSTRAINT `FKM_MEMBER_GRADE` FOREIGN KEY (`GRADE_ID`) REFERENCES `MEMBER_GRADE` (`GRADE_ID`),
  CONSTRAINT `CK_MEMBER_DORMANT` CHECK ((((`MEMBER_STATUS` <> _utf8mb4'휴면') or (`DORMANT_AT` is not null)) and ((`DORMANT_RELEASED_AT` is null) or ((`DORMANT_AT` is not null) and (`DORMANT_RELEASED_AT` >= `DORMANT_AT`))))),
  CONSTRAINT `CK_MEMBER_GENDER` CHECK (((`GENDER` is null) or (`GENDER` in (_utf8mb4'남',_utf8mb4'여')))),
  CONSTRAINT `CK_MEMBER_JOIN` CHECK ((`JOIN_PATH` in (_utf8mb4'자체가입',_utf8mb4'카카오',_utf8mb4'네이버',_utf8mb4'구글',_utf8mb4'애플'))),
  CONSTRAINT `CK_MEMBER_LOGIN` CHECK (((`JOIN_PATH` <> _utf8mb4'자체가입') or (`MEMBER_STATUS` = _utf8mb4'탈퇴') or ((`LOGIN_ID` is not null) and (`PASSWORD_HASH` is not null)))),
  CONSTRAINT `CK_MEMBER_NUM` CHECK (((`LOGIN_FAIL_COUNT` >= 0) and (`TOTAL_POINT` >= 0) and ((`HEIGHT` is null) or (`HEIGHT` between 50 and 250)) and ((`WEIGHT` is null) or (`WEIGHT` between 10 and 300)) and ((`SHOE_SIZE` is null) or (`SHOE_SIZE` between 100 and 350)))),
  CONSTRAINT `CK_MEMBER_STATUS` CHECK ((`MEMBER_STATUS` in (_utf8mb4'정상',_utf8mb4'휴면',_utf8mb4'탈퇴',_utf8mb4'정지'))),
  CONSTRAINT `CK_MEMBER_SUSPEND` CHECK ((((`MEMBER_STATUS` <> _utf8mb4'정지') or ((`SUSPEND_START_AT` is not null) and (`SUSPEND_REASON` is not null))) and ((`SUSPEND_END_AT` is null) or (`SUSPEND_END_AT` > `SUSPEND_START_AT`)))),
  CONSTRAINT `CK_MEMBER_VERIFY` CHECK (((`PHONE_VERIFIED_YN` in (_utf8mb4'Y',_utf8mb4'N')) and (`EMAIL_VERIFIED_YN` in (_utf8mb4'Y',_utf8mb4'N')) and ((`PHONE_VERIFIED_YN` = _utf8mb4'N') or (`PHONE_VERIFIED_AT` is not null)) and ((`EMAIL_VERIFIED_YN` = _utf8mb4'N') or (`EMAIL_VERIFIED_AT` is not null)))),
  CONSTRAINT `CK_MEMBER_WITHDRAW` CHECK ((((`MEMBER_STATUS` = _utf8mb4'탈퇴') and (`WITHDRAWN_AT` is not null)) or ((`MEMBER_STATUS` <> _utf8mb4'탈퇴') and (`WITHDRAWN_AT` is null))))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_as_cs COMMENT='회원';

-- 트리거 4개
DELIMITER //
DROP TRIGGER IF EXISTS `TRG_MEMBER_WITHDRAWN_END`//
CREATE TRIGGER `TRG_MEMBER_WITHDRAWN_END` BEFORE UPDATE ON `MEMBER` FOR EACH ROW main: BEGIN
    
    IF (NOT (NEW.MEMBER_STATUS <=> OLD.MEMBER_STATUS)) AND (OLD.MEMBER_STATUS = '탈퇴' AND NEW.MEMBER_STATUS <> '탈퇴') THEN

    IF IFNULL(@load_mode, 0) = 0 THEN
        SET @err_msg = IFNULL(SUBSTRING('-20315 ' || ('TRG_MEMBER_WITHDRAWN_END 탈퇴한 회원은 다른 상태로 되돌리지 않음 (새로 가입)'), 1, 128), '-20315 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;

    END IF;
END//

DROP TRIGGER IF EXISTS `TRG_MEMBER_STATUS_B`//
CREATE TRIGGER `TRG_MEMBER_STATUS_B` BEFORE UPDATE ON `MEMBER` FOR EACH ROW BEGIN
    IF NEW.MEMBER_STATUS = '휴면' AND OLD.MEMBER_STATUS <> '휴면' THEN
        IF OLD.MEMBER_STATUS <> '정상' OR NEW.DORMANT_AT IS NULL
           OR IFNULL(NEW.LAST_LOGIN_AT, NEW.JOINED_AT) > DATE_ADD(NEW.DORMANT_AT, INTERVAL -6 MONTH) THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = '-20303 TRG_MEMBER_STATUS 휴면은 정상 회원이 최종 성공 로그인(없으면 가입일시)에서 6개월 지났을 때만';
        END IF;
    END IF;
END//

DROP TRIGGER IF EXISTS `TRG_MEMBER_POINT_GUARD`//
CREATE TRIGGER `TRG_MEMBER_POINT_GUARD` AFTER UPDATE ON `MEMBER` FOR EACH ROW main: BEGIN
    
    IF (NOT (NEW.TOTAL_POINT <=> OLD.TOTAL_POINT)) AND (NEW.TOTAL_POINT <> OLD.TOTAL_POINT) THEN

    IF (IFNULL(@g_point_sync_on, 0) = 0) AND IFNULL(@load_mode, 0) = 0 THEN
        SET @err_msg = IFNULL(SUBSTRING('-20318 ' || ('TRG_MEMBER_POINT_GUARD 총적립금잔액은 직접 고치지 않음 (적립금내역을 넣으면 DB가 맞춤)'), 1, 128), '-20318 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;

    END IF;
END//

DROP TRIGGER IF EXISTS `TRG_MEMBER_STATUS_A`//
CREATE TRIGGER `TRG_MEMBER_STATUS_A` AFTER UPDATE ON `MEMBER` FOR EACH ROW BEGIN
    DECLARE v_n INT; DECLARE v_admin VARCHAR(50) DEFAULT @admin_id;
    IF NEW.MEMBER_STATUS <> OLD.MEMBER_STATUS THEN
        IF OLD.MEMBER_STATUS = '휴면' AND NEW.MEMBER_STATUS = '정상' THEN
            SELECT COUNT(*) INTO v_n FROM AUTH_HISTORY WHERE MEMBER_ID = NEW.MEMBER_ID AND AUTH_PURPOSE = '휴면해제' AND AUTH_SUCCESS_YN = 'Y' AND AUTH_AT >= NEW.DORMANT_AT;
            IF NEW.DORMANT_RELEASED_AT IS NULL OR v_n = 0 THEN
                SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = '-20304 TRG_MEMBER_STATUS 휴면 해제는 본인확인(휴면해제 본인인증 성공) 뒤 휴면해제일시와 함께';
            END IF;
        END IF;
        -- 2026-12-21: 정지 기간이 끝나 자동 작업(ExpiryJobs)이 푼 경우 이유를 남김
        INSERT INTO MEMBER_HISTORY (MEMBER_HISTORY_ID, MEMBER_ID, HISTORY_TYPE, TARGET_ITEM, BEFORE_VALUE, AFTER_VALUE, ACTOR, ADMIN_ID, REASON, OCCURRED_AT, CREATED_BY)
        VALUES (NEXTVAL('SEQ_MEMBER_HISTORY'), NEW.MEMBER_ID, '상태변경', '회원상태', OLD.MEMBER_STATUS, NEW.MEMBER_STATUS,
                CASE WHEN v_admin IS NOT NULL AND v_admin <> 'SYSTEM' THEN '관리자' ELSE '시스템' END,
                CASE WHEN v_admin IS NOT NULL AND v_admin <> 'SYSTEM' THEN v_admin END,
                CASE WHEN OLD.MEMBER_STATUS = '정지' AND NEW.MEMBER_STATUS = '정상' AND (v_admin IS NULL OR v_admin = 'SYSTEM')
                     THEN CONCAT('정지 기간 끝 (', DATE_FORMAT(OLD.SUSPEND_END_AT, '%Y-%m-%d %H:%i'), ')') END,
                NOW(), IFNULL(v_admin, 'SYSTEM'));
    END IF;
END//

DELIMITER ;
SET FOREIGN_KEY_CHECKS = 1;

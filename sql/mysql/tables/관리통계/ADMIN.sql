-- ============================================================================
-- 관리자 (ADMIN) · 관리통계 영역
--   관리자 로그인 아이디
-- 이 표를 가리키는 표:
--   관리자기록(ADMIN_LOG).ADMIN_ID → ADMIN_ID   [FK_AL_ADMIN]
--   관리자기록(ADMIN_LOG).TARGET_ADMIN_ID → ADMIN_ID   [FK_AL_TARGET]
--   관리자메뉴권한(ADMIN_MENU).ADMIN_ID → ADMIN_ID   [FK_AM_ADMIN]
--   관리자패스키(ADMIN_PASSKEY).ADMIN_ID → ADMIN_ID   [FK_APK_ADMIN]
--   반품검수(CLAIM_INSPECTION).ADMIN_ID → ADMIN_ID   [FK_CINSP_ADMIN]
--   상담(CONSULTATION).ADMIN_ID → ADMIN_ID   [FKX_CONSULT_ADMIN]
--   쿠폰이력(COUPON_HISTORY).ADMIN_ID → ADMIN_ID   [FKX_CHIST_ADMIN]
--   배송문제(DELIVERY_PROBLEM).ADMIN_ID → ADMIN_ID   [FK_DP_ADMIN]
--   발송(DISPATCH).ADMIN_ID → ADMIN_ID   [FK_DSP_ADMIN]
--   회원보유쿠폰(MEMBER_COUPON).ISSUED_ADMIN_ID → ADMIN_ID   [FKX_MCOUPON_ADMIN]
--   회원이력(MEMBER_HISTORY).ADMIN_ID → ADMIN_ID   [FKX_MHIST_ADMIN]
--   비판매재고(NONSALE_STOCK).ADMIN_ID → ADMIN_ID   [FKX_NS_ADMIN]
--   비판매재고이력(NONSALE_STOCK_HISTORY).ADMIN_ID → ADMIN_ID   [FKX_NSH_ADMIN]
--   알림발송(NOTIFICATION).ADMIN_ID → ADMIN_ID   [FKX_NOTI_ADMIN]
--   알림발송(NOTIFICATION).RECEIVER_ADMIN_ID → ADMIN_ID   [FKX_NOTI_RADMIN]
--   주문이력(ORDER_HISTORY).ADMIN_ID → ADMIN_ID   [FK_OHIST_ADMIN]
--   기타비용(OTHER_COST).ADMIN_ID → ADMIN_ID   [FK_COST_ADMIN]
--   기타비용(OTHER_COST).CANCEL_ADMIN_ID → ADMIN_ID   [FK_COST_CANCEL_ADMIN]
--   기타비용이력(OTHER_COST_HISTORY).CHANGE_ADMIN_ID → ADMIN_ID   [FK_COSTH_ADMIN]
--   결제취소(PAYMENT_CANCEL).REFUND_APPROVED_BY → ADMIN_ID   [FK_PC_APPROVER_ADMIN]
--   결제상세(PAYMENT_DETAIL).DEPOSIT_CONFIRMED_BY → ADMIN_ID   [FK_PD_CONFIRMED_ADMIN]
--   상품이력(PRODUCT_HISTORY).ADMIN_ID → ADMIN_ID   [FKX_PHIST_ADMIN]
--   상품후기(REVIEW).REPLY_ADMIN_ID → ADMIN_ID   [FKX_REVIEW_ADMIN]
--   배송이력(SHIPMENT_HISTORY).ADMIN_ID → ADMIN_ID   [FK_SH_ADMIN]
--   배송추가금(SHIPPING_SURCHARGE).ADMIN_ID → ADMIN_ID   [FK_SSC_ADMIN]
--   재고실사(STOCKTAKE).ADMIN_ID → ADMIN_ID   [FKX_STAKE_ADMIN]
--   재고실사상세(STOCKTAKE_LINE).ADMIN_ID → ADMIN_ID   [FKX_SLINE_ADMIN]
--   입고(STOCK_RECEIPT).ADMIN_ID → ADMIN_ID   [FKX_RECEIPT_ADMIN]
-- 칸 설명은 각 칸 COMMENT (이름 · 왜 있는지), 규칙은 CHECK·UNIQUE·FK와 아래 트리거. 원본: mmd/관리통계.mmd
-- ============================================================================
SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs;
SET FOREIGN_KEY_CHECKS = 0;
SET SESSION sql_mode = CONCAT(@@SESSION.sql_mode, ',PIPES_AS_CONCAT');

DROP TABLE IF EXISTS `ADMIN`;
CREATE TABLE `ADMIN` (
  `ADMIN_ID` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '관리자ID · 관리자 로그인 아이디',
  `ACCOUNT_TYPE` varchar(10) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT '사람' COMMENT '계정종류 · 사람 계정인지, 자동 처리를 기록하기 위한 시스템 계정인지',
  `PASSWORD_HASH` varchar(200) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '비밀번호해시 · 비밀번호를 되돌릴 수 없게 바꾼 값 (시스템 계정은 로그인하지 않아 비어 있음)',
  `ADMIN_NAME` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '이름 · 관리자 이름',
  `ADMIN_PHONE` varchar(20) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '휴대폰 · 급할 때 연락할 번호',
  `PASSWORD_TEMP_YN` char(1) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'N' COMMENT '임시비밀번호여부 · 다른 관리자가 만들어 준 비밀번호인지 (Y면 다음 로그인 때 본인이 바꿔야 들어감)',
  `OTP_SECRET_ENC` varchar(200) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '인증앱키암호문 · 인증 앱에 넣은 비밀 키 (서버가 같은 6자리를 계산하려고)',
  `OTP_ENABLED_AT` datetime DEFAULT NULL COMMENT '인증앱등록일시 · 인증 앱 등록을 끝낸 때 (등록 중에 확인 번호까지 맞혀야 채움)',
  `OTP_LAST_STEP` bigint DEFAULT NULL COMMENT '인증앱마지막사용구간 · 마지막으로 맞힌 6자리의 30초 구간 번호 (같은 번호를 두 번 쓰지 못하게, 엿본 번호로 다시 들어오는 것을 막음)',
  `RECOVERY_CODE_HASH` varchar(64) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '복구코드해시 · 복구 코드를 되돌릴 수 없게 바꾼 값 (SHA-256, 코드는 만들 때 본인에게 한 번만 보여 줌)',
  `RECOVERY_CODE_AT` datetime DEFAULT NULL COMMENT '복구코드만든일시 · 복구 코드를 만든 때 (오래됐으면 새로 만들라고 안내하려고)',
  `ADMIN_STATUS` varchar(10) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT '재직' COMMENT '상태 · 재직·휴직·잠금·퇴사 (퇴사하면 권한을 자동으로 거둠)',
  `LOGIN_FAIL_COUNT` int NOT NULL COMMENT '로그인실패횟수 · 연속으로 틀린 횟수 (5번이면 잠가서 남이 맞혀 보는 것을 막음)',
  `LAST_LOGIN_AT` datetime DEFAULT NULL COMMENT '마지막로그인일시 · 90일 넘게 안 쓴 계정을 정리하려고',
  `RETIRED_AT` datetime DEFAULT NULL COMMENT '퇴사일시 · 퇴사한 때',
  `CREATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '만든사람 · 이 행을 누가 만들었는지 (문제가 생기면 따라가 보려고)',
  `CREATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '만든일시 · 이 행을 언제 만들었는지',
  `UPDATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '고친사람 · 이 행을 마지막으로 누가 고쳤는지',
  `UPDATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '고친일시 · 이 행을 마지막으로 언제 고쳤는지',
  PRIMARY KEY (`ADMIN_ID`),
  CONSTRAINT `CK_ADM_FAIL` CHECK ((`LOGIN_FAIL_COUNT` >= 0)),
  CONSTRAINT `CK_ADM_OTP` CHECK ((((`OTP_ENABLED_AT` is null) or (`OTP_SECRET_ENC` is not null)) and ((`ACCOUNT_TYPE` = _utf8mb4'사람') or ((`OTP_SECRET_ENC` is null) and (`OTP_ENABLED_AT` is null) and (`OTP_LAST_STEP` is null))))),
  CONSTRAINT `CK_ADM_PASSWORD` CHECK ((((`ACCOUNT_TYPE` = _utf8mb4'시스템') and (`PASSWORD_HASH` is null)) or ((`ACCOUNT_TYPE` <> _utf8mb4'시스템') and (`PASSWORD_HASH` is not null)))),
  CONSTRAINT `CK_ADM_PHONE` CHECK (((`ADMIN_PHONE` is null) or regexp_like(`ADMIN_PHONE`,_utf8mb4'^[0-9-]+$'))),
  CONSTRAINT `CK_ADM_RECOVERY` CHECK ((((`RECOVERY_CODE_HASH` is null) = (`RECOVERY_CODE_AT` is null)) and ((`RECOVERY_CODE_HASH` is null) or (`ACCOUNT_TYPE` = _utf8mb4'사람')))),
  CONSTRAINT `CK_ADM_RETIRED` CHECK ((((`ADMIN_STATUS` = _utf8mb4'퇴사') and (`RETIRED_AT` is not null)) or ((`ADMIN_STATUS` <> _utf8mb4'퇴사') and (`RETIRED_AT` is null)))),
  CONSTRAINT `CK_ADM_STATUS` CHECK ((`ADMIN_STATUS` in (_utf8mb4'재직',_utf8mb4'휴직',_utf8mb4'잠금',_utf8mb4'퇴사'))),
  CONSTRAINT `CK_ADM_SYSTEM` CHECK (((`ACCOUNT_TYPE` = _utf8mb4'사람') or (`ADMIN_STATUS` = _utf8mb4'재직'))),
  CONSTRAINT `CK_ADM_TEMP_PW` CHECK ((`PASSWORD_TEMP_YN` in (_utf8mb4'Y',_utf8mb4'N'))),
  CONSTRAINT `CK_ADM_TYPE` CHECK ((`ACCOUNT_TYPE` in (_utf8mb4'사람',_utf8mb4'시스템')))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_as_cs COMMENT='관리자';

-- 트리거 6개
DELIMITER //
DROP TRIGGER IF EXISTS `TRG_ADM_ROW_I`//
CREATE TRIGGER `TRG_ADM_ROW_I` BEFORE INSERT ON `ADMIN` FOR EACH ROW main: BEGIN
    
    
    IF 0 THEN
        SET @err_msg = IFNULL(SUBSTRING('-20206 ' || ('TRG_ADM_ROW 삭제 금지: 기록이 가리키므로 관리자는 지우지 않음 (퇴사로)'), 1, 128), '-20206 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    IF 0 AND NEW.ADMIN_STATUS <> NULL THEN
        IF @admin_id IS NULL THEN
            SET @err_msg = IFNULL(SUBSTRING('-20202 ' || ('TRG_ADM_ROW 누가 했는지 모름: @admin_id 지정 없이 상태 변경'), 1, 128), '-20202 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
        IF NEW.ADMIN_STATUS = '퇴사' THEN SET NEW.RETIRED_AT = IFNULL(NEW.RETIRED_AT, NOW()); END IF;
    END IF;

END//

DROP TRIGGER IF EXISTS `TRG_ADM_LOG_I`//
CREATE TRIGGER `TRG_ADM_LOG_I` AFTER INSERT ON `ADMIN` FOR EACH ROW main: BEGIN
    
    
    IF 1 AND @admin_id IS NOT NULL THEN
        CALL PR_ADMIN_LOG('계정생성', NULL, NEW.ADMIN_ID, NULL, NEW.ADMIN_STATUS);
    ELSEIF 0 AND NEW.ADMIN_STATUS <> NULL THEN
        CALL PR_ADMIN_LOG('상태변경', NULL, NEW.ADMIN_ID, NULL, NEW.ADMIN_STATUS);
    END IF;

END//

DROP TRIGGER IF EXISTS `TRG_ADM_ROW_U`//
CREATE TRIGGER `TRG_ADM_ROW_U` BEFORE UPDATE ON `ADMIN` FOR EACH ROW main: BEGIN
    
    
    IF 0 THEN
        SET @err_msg = IFNULL(SUBSTRING('-20206 ' || ('TRG_ADM_ROW 삭제 금지: 기록이 가리키므로 관리자는 지우지 않음 (퇴사로)'), 1, 128), '-20206 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    IF 1 AND NEW.ADMIN_STATUS <> OLD.ADMIN_STATUS THEN
        IF @admin_id IS NULL THEN
            SET @err_msg = IFNULL(SUBSTRING('-20202 ' || ('TRG_ADM_ROW 누가 했는지 모름: @admin_id 지정 없이 상태 변경'), 1, 128), '-20202 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
        IF NEW.ADMIN_STATUS = '퇴사' THEN SET NEW.RETIRED_AT = IFNULL(NEW.RETIRED_AT, NOW()); END IF;
    END IF;

END//

DROP TRIGGER IF EXISTS `TRG_ADM_LOG_U`//
CREATE TRIGGER `TRG_ADM_LOG_U` AFTER UPDATE ON `ADMIN` FOR EACH ROW main: BEGIN
    
    IF (NOT (NEW.ADMIN_STATUS <=> OLD.ADMIN_STATUS)) THEN

    IF 0 AND @admin_id IS NOT NULL THEN
        CALL PR_ADMIN_LOG('계정생성', NULL, NEW.ADMIN_ID, NULL, NEW.ADMIN_STATUS);
    ELSEIF 1 AND NEW.ADMIN_STATUS <> OLD.ADMIN_STATUS THEN
        CALL PR_ADMIN_LOG('상태변경', NULL, NEW.ADMIN_ID, OLD.ADMIN_STATUS, NEW.ADMIN_STATUS);
    END IF;

    END IF;
END//

DROP TRIGGER IF EXISTS `TRG_ADM_RETIRE`//
CREATE TRIGGER `TRG_ADM_RETIRE` AFTER UPDATE ON `ADMIN` FOR EACH ROW main: BEGIN
    
    IF (NOT (NEW.ADMIN_STATUS <=> OLD.ADMIN_STATUS)) THEN

    DELETE FROM ADMIN_MENU WHERE ADMIN_ID IN (SELECT ADMIN_ID FROM ADMIN WHERE ADMIN_STATUS = '퇴사');

    END IF;
END//

DROP TRIGGER IF EXISTS `TRG_ADM_ROW_D`//
CREATE TRIGGER `TRG_ADM_ROW_D` BEFORE DELETE ON `ADMIN` FOR EACH ROW main: BEGIN
    
    
    IF 1 THEN
        SET @err_msg = IFNULL(SUBSTRING('-20206 ' || ('TRG_ADM_ROW 삭제 금지: 기록이 가리키므로 관리자는 지우지 않음 (퇴사로)'), 1, 128), '-20206 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    IF 0 AND NULL <> OLD.ADMIN_STATUS THEN
        IF @admin_id IS NULL THEN
            SET @err_msg = IFNULL(SUBSTRING('-20202 ' || ('TRG_ADM_ROW 누가 했는지 모름: @admin_id 지정 없이 상태 변경'), 1, 128), '-20202 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
        IF NULL = '퇴사' THEN DO 0; END IF;
    END IF;

END//

DELIMITER ;
SET FOREIGN_KEY_CHECKS = 1;

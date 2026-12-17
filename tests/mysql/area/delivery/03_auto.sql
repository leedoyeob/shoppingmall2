-- MySQL 원본 (직접 고치는 파일). 트리거·프로시저는 PIPES_AS_CONCAT 모드로 만듦 (|| = 문자열 잇기)
SET SESSION sql_mode = CONCAT(@@SESSION.sql_mode, ',PIPES_AS_CONCAT');
DELIMITER //

-- ── 관리자 규칙
DROP TRIGGER IF EXISTS TRG_AL_GUARD_U//
CREATE TRIGGER TRG_AL_GUARD_U BEFORE UPDATE ON ADMIN_LOG
FOR EACH ROW
main: BEGIN
    
    
    SET @err_msg = IFNULL(SUBSTRING('-20201 ' || ('TRG_AL_GUARD 기록 수정 금지: 관리자기록은 고치거나 지우지 않음'), 1, 128), '-20201 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;

END//

-- ── 관리자 규칙
DROP TRIGGER IF EXISTS TRG_AL_GUARD_D//
CREATE TRIGGER TRG_AL_GUARD_D BEFORE DELETE ON ADMIN_LOG
FOR EACH ROW
main: BEGIN
    
    
    SET @err_msg = IFNULL(SUBSTRING('-20201 ' || ('TRG_AL_GUARD 기록 수정 금지: 관리자기록은 고치거나 지우지 않음'), 1, 128), '-20201 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;

END//

-- ── 관리자 규칙
DROP PROCEDURE IF EXISTS PR_ADMIN_LOG//
CREATE PROCEDURE PR_ADMIN_LOG(IN p_type VARCHAR(4000), IN p_menu VARCHAR(4000), IN p_target VARCHAR(4000), IN p_old VARCHAR(4000), IN p_new VARCHAR(4000))
main: BEGIN
    
    
    INSERT INTO ADMIN_LOG (ADMIN_LOG_ID, ADMIN_ID, LOG_TYPE, MENU, TARGET_ADMIN_ID, OLD_VALUE, NEW_VALUE, ACCESS_IP, OCCURRED_AT, CREATED_BY)
    VALUES (NEXTVAL('SEQ_ADMIN_LOG'), @admin_id, p_type, p_menu, p_target, p_old, p_new, IFNULL(@access_ip, '-'), NOW(), @admin_id);

END//

-- ── 관리자 규칙
DROP TRIGGER IF EXISTS TRG_AM_ACTOR_I//
CREATE TRIGGER TRG_AM_ACTOR_I BEFORE INSERT ON ADMIN_MENU
FOR EACH ROW
main: BEGIN
    DECLARE v_actor VARCHAR(50) DEFAULT @admin_id;
    DECLARE v_cnt DECIMAL(20,4);
    
    IF v_actor IS NULL THEN
        SET @err_msg = IFNULL(SUBSTRING('-20202 ' || ('TRG_AM_ACTOR 누가 했는지 모름: @admin_id 지정 없이 권한 변경'), 1, 128), '-20202 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    SELECT COUNT(*) INTO v_cnt FROM ADMIN A
     WHERE A.ADMIN_ID = v_actor AND A.ADMIN_STATUS = '재직'
       AND (A.ACCOUNT_TYPE = '시스템' OR EXISTS (SELECT 1 FROM ADMIN_MENU M WHERE M.ADMIN_ID = A.ADMIN_ID AND M.MENU = '관리자' AND M.ACCESS_LEVEL = '처리'));
    IF v_cnt = 0 THEN
        SET @err_msg = IFNULL(SUBSTRING('-20204 ' || ('TRG_AM_ACTOR 권한 관리 권한 없음: 관리자 메뉴 처리 권한이 있는 재직자(또는 시스템)만'), 1, 128), '-20204 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;

END//

-- ── 관리자 규칙
DROP TRIGGER IF EXISTS TRG_AM_ACTOR_U//
CREATE TRIGGER TRG_AM_ACTOR_U BEFORE UPDATE ON ADMIN_MENU
FOR EACH ROW
main: BEGIN
    DECLARE v_actor VARCHAR(50) DEFAULT @admin_id;
    DECLARE v_cnt DECIMAL(20,4);
    
    IF v_actor IS NULL THEN
        SET @err_msg = IFNULL(SUBSTRING('-20202 ' || ('TRG_AM_ACTOR 누가 했는지 모름: @admin_id 지정 없이 권한 변경'), 1, 128), '-20202 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    SELECT COUNT(*) INTO v_cnt FROM ADMIN A
     WHERE A.ADMIN_ID = v_actor AND A.ADMIN_STATUS = '재직'
       AND (A.ACCOUNT_TYPE = '시스템' OR EXISTS (SELECT 1 FROM ADMIN_MENU M WHERE M.ADMIN_ID = A.ADMIN_ID AND M.MENU = '관리자' AND M.ACCESS_LEVEL = '처리'));
    IF v_cnt = 0 THEN
        SET @err_msg = IFNULL(SUBSTRING('-20204 ' || ('TRG_AM_ACTOR 권한 관리 권한 없음: 관리자 메뉴 처리 권한이 있는 재직자(또는 시스템)만'), 1, 128), '-20204 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;

END//

-- ── 관리자 규칙
DROP TRIGGER IF EXISTS TRG_AM_ACTOR_D//
CREATE TRIGGER TRG_AM_ACTOR_D BEFORE DELETE ON ADMIN_MENU
FOR EACH ROW
main: BEGIN
    DECLARE v_actor VARCHAR(50) DEFAULT @admin_id;
    DECLARE v_cnt DECIMAL(20,4);
    
    IF v_actor IS NULL THEN
        SET @err_msg = IFNULL(SUBSTRING('-20202 ' || ('TRG_AM_ACTOR 누가 했는지 모름: @admin_id 지정 없이 권한 변경'), 1, 128), '-20202 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    SELECT COUNT(*) INTO v_cnt FROM ADMIN A
     WHERE A.ADMIN_ID = v_actor AND A.ADMIN_STATUS = '재직'
       AND (A.ACCOUNT_TYPE = '시스템' OR EXISTS (SELECT 1 FROM ADMIN_MENU M WHERE M.ADMIN_ID = A.ADMIN_ID AND M.MENU = '관리자' AND M.ACCESS_LEVEL = '처리'));
    IF v_cnt = 0 THEN
        SET @err_msg = IFNULL(SUBSTRING('-20204 ' || ('TRG_AM_ACTOR 권한 관리 권한 없음: 관리자 메뉴 처리 권한이 있는 재직자(또는 시스템)만'), 1, 128), '-20204 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;

END//

-- ── 관리자 규칙
DROP TRIGGER IF EXISTS TRG_AM_ROW_I//
CREATE TRIGGER TRG_AM_ROW_I BEFORE INSERT ON ADMIN_MENU
FOR EACH ROW
main: BEGIN
    DECLARE v_cnt DECIMAL(20,4);
    
    IF 1 OR 0 THEN
        SELECT COUNT(*) INTO v_cnt FROM ADMIN WHERE ADMIN_ID = NEW.ADMIN_ID AND ACCOUNT_TYPE = '사람' AND ADMIN_STATUS = '재직';
        IF v_cnt = 0 THEN
            SET @err_msg = IFNULL(SUBSTRING('-20203 ' || ('TRG_AM_ROW 받을 수 없는 계정: 재직 중인 사람 계정만 권한을 받음'), 1, 128), '-20203 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
        IF 1 THEN SET NEW.CREATED_BY = @admin_id; END IF;
        SET NEW.UPDATED_BY = @admin_id; SET NEW.UPDATED_AT = NOW();
    END IF;

END//

-- ── 관리자 규칙
DROP TRIGGER IF EXISTS TRG_AM_ROW_U//
CREATE TRIGGER TRG_AM_ROW_U BEFORE UPDATE ON ADMIN_MENU
FOR EACH ROW
main: BEGIN
    DECLARE v_cnt DECIMAL(20,4);
    
    IF 0 OR 1 THEN
        SELECT COUNT(*) INTO v_cnt FROM ADMIN WHERE ADMIN_ID = NEW.ADMIN_ID AND ACCOUNT_TYPE = '사람' AND ADMIN_STATUS = '재직';
        IF v_cnt = 0 THEN
            SET @err_msg = IFNULL(SUBSTRING('-20203 ' || ('TRG_AM_ROW 받을 수 없는 계정: 재직 중인 사람 계정만 권한을 받음'), 1, 128), '-20203 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
        IF 0 THEN SET NEW.CREATED_BY = @admin_id; END IF;
        SET NEW.UPDATED_BY = @admin_id; SET NEW.UPDATED_AT = NOW();
    END IF;

END//

-- ── 관리자 규칙
DROP TRIGGER IF EXISTS TRG_AM_ROW_D//
CREATE TRIGGER TRG_AM_ROW_D BEFORE DELETE ON ADMIN_MENU
FOR EACH ROW
main: BEGIN
    DECLARE v_cnt DECIMAL(20,4);
    
    IF 0 OR 0 THEN
        SELECT COUNT(*) INTO v_cnt FROM ADMIN WHERE ADMIN_ID = NULL AND ACCOUNT_TYPE = '사람' AND ADMIN_STATUS = '재직';
        IF v_cnt = 0 THEN
            SET @err_msg = IFNULL(SUBSTRING('-20203 ' || ('TRG_AM_ROW 받을 수 없는 계정: 재직 중인 사람 계정만 권한을 받음'), 1, 128), '-20203 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
        IF 0 THEN DO 0; END IF;
        DO 0; DO 0;
    END IF;

END//

-- ── 관리자 규칙
DROP TRIGGER IF EXISTS TRG_AM_LOG_I//
CREATE TRIGGER TRG_AM_LOG_I AFTER INSERT ON ADMIN_MENU
FOR EACH ROW
main: BEGIN
    
    
    IF 1 THEN CALL PR_ADMIN_LOG('권한부여', NEW.MENU, NEW.ADMIN_ID, NULL, NEW.ACCESS_LEVEL);
    ELSEIF 0 THEN CALL PR_ADMIN_LOG('권한변경', NEW.MENU, NEW.ADMIN_ID, NULL, NEW.ACCESS_LEVEL);
    ELSE CALL PR_ADMIN_LOG('권한회수', NULL, NULL, NULL, NULL);
    END IF;

END//

-- ── 관리자 규칙
DROP TRIGGER IF EXISTS TRG_AM_LOG_U//
CREATE TRIGGER TRG_AM_LOG_U AFTER UPDATE ON ADMIN_MENU
FOR EACH ROW
main: BEGIN
    
    
    IF 0 THEN CALL PR_ADMIN_LOG('권한부여', NEW.MENU, NEW.ADMIN_ID, NULL, NEW.ACCESS_LEVEL);
    ELSEIF 1 THEN CALL PR_ADMIN_LOG('권한변경', NEW.MENU, NEW.ADMIN_ID, OLD.ACCESS_LEVEL, NEW.ACCESS_LEVEL);
    ELSE CALL PR_ADMIN_LOG('권한회수', OLD.MENU, OLD.ADMIN_ID, OLD.ACCESS_LEVEL, NULL);
    END IF;

END//

-- ── 관리자 규칙
DROP TRIGGER IF EXISTS TRG_AM_LOG_D//
CREATE TRIGGER TRG_AM_LOG_D AFTER DELETE ON ADMIN_MENU
FOR EACH ROW
main: BEGIN
    
    
    IF 0 THEN CALL PR_ADMIN_LOG('권한부여', NULL, NULL, NULL, NULL);
    ELSEIF 0 THEN CALL PR_ADMIN_LOG('권한변경', NULL, NULL, OLD.ACCESS_LEVEL, NULL);
    ELSE CALL PR_ADMIN_LOG('권한회수', OLD.MENU, OLD.ADMIN_ID, OLD.ACCESS_LEVEL, NULL);
    END IF;

END//

-- ── 관리자 규칙
DROP TRIGGER IF EXISTS TRG_ADM_ROW_I//
CREATE TRIGGER TRG_ADM_ROW_I BEFORE INSERT ON ADMIN
FOR EACH ROW
main: BEGIN
    
    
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

-- ── 관리자 규칙
DROP TRIGGER IF EXISTS TRG_ADM_ROW_U//
CREATE TRIGGER TRG_ADM_ROW_U BEFORE UPDATE ON ADMIN
FOR EACH ROW
main: BEGIN
    
    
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

-- ── 관리자 규칙
DROP TRIGGER IF EXISTS TRG_ADM_ROW_D//
CREATE TRIGGER TRG_ADM_ROW_D BEFORE DELETE ON ADMIN
FOR EACH ROW
main: BEGIN
    
    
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

-- ── 관리자 규칙
DROP TRIGGER IF EXISTS TRG_ADM_LOG_I//
CREATE TRIGGER TRG_ADM_LOG_I AFTER INSERT ON ADMIN
FOR EACH ROW
main: BEGIN
    
    
    IF 1 AND @admin_id IS NOT NULL THEN
        CALL PR_ADMIN_LOG('계정생성', NULL, NEW.ADMIN_ID, NULL, NEW.ADMIN_STATUS);
    ELSEIF 0 AND NEW.ADMIN_STATUS <> NULL THEN
        CALL PR_ADMIN_LOG('상태변경', NULL, NEW.ADMIN_ID, NULL, NEW.ADMIN_STATUS);
    END IF;

END//

-- ── 관리자 규칙
DROP TRIGGER IF EXISTS TRG_ADM_LOG_U//
CREATE TRIGGER TRG_ADM_LOG_U AFTER UPDATE ON ADMIN
FOR EACH ROW
main: BEGIN
    
    IF (NOT (NEW.ADMIN_STATUS <=> OLD.ADMIN_STATUS)) THEN

    IF 0 AND @admin_id IS NOT NULL THEN
        CALL PR_ADMIN_LOG('계정생성', NULL, NEW.ADMIN_ID, NULL, NEW.ADMIN_STATUS);
    ELSEIF 1 AND NEW.ADMIN_STATUS <> OLD.ADMIN_STATUS THEN
        CALL PR_ADMIN_LOG('상태변경', NULL, NEW.ADMIN_ID, OLD.ADMIN_STATUS, NEW.ADMIN_STATUS);
    END IF;

    END IF;
END//

-- ── 관리자 규칙
DROP TRIGGER IF EXISTS TRG_ADM_RETIRE//
CREATE TRIGGER TRG_ADM_RETIRE AFTER UPDATE ON ADMIN
FOR EACH ROW
main: BEGIN
    
    IF (NOT (NEW.ADMIN_STATUS <=> OLD.ADMIN_STATUS)) THEN

    DELETE FROM ADMIN_MENU WHERE ADMIN_ID IN (SELECT ADMIN_ID FROM ADMIN WHERE ADMIN_STATUS = '퇴사');

    END IF;
END//

-- ── 배송 규칙
DROP FUNCTION IF EXISTS FN_ADMIN_ACTIVE//
CREATE FUNCTION FN_ADMIN_ACTIVE(p_admin VARCHAR(4000)) RETURNS TINYINT READS SQL DATA
main: BEGIN
    DECLARE v DECIMAL(20,4);
    
    SELECT COUNT(*) INTO v FROM ADMIN WHERE ADMIN_ID = p_admin AND ADMIN_STATUS = '재직';
    RETURN v > 0;

END//

-- ── 배송 규칙
DROP PROCEDURE IF EXISTS PR_SH_LOG//
CREATE PROCEDURE PR_SH_LOG(IN p_ship DECIMAL(20,4), IN p_dispatch DECIMAL(20,4), IN p_problem DECIMAL(20,4), IN p_action VARCHAR(4000), IN p_old VARCHAR(4000), IN p_new VARCHAR(4000), IN p_content VARCHAR(4000))
main: BEGIN
    DECLARE v_admin VARCHAR(50) DEFAULT @admin_id;
    DECLARE v_person DECIMAL(20,4) DEFAULT 0;
    
    IF v_admin IS NOT NULL THEN SELECT COUNT(*) INTO v_person FROM ADMIN WHERE ADMIN_ID = v_admin AND ACCOUNT_TYPE = '사람'; END IF;
    INSERT INTO SHIPMENT_HISTORY (SHIPMENT_HISTORY_ID, SHIPMENT_ID, DISPATCH_ID, DELIVERY_PROBLEM_ID, SOURCE, ACTION_TYPE, OLD_STATUS, NEW_STATUS, CONTENT, ADMIN_ID, OCCURRED_AT, CREATED_BY)
    VALUES (NEXTVAL('SEQ_SHIPMENT_HISTORY'), p_ship, p_dispatch, p_problem, CASE WHEN v_person > 0 THEN '관리자' ELSE '시스템' END, p_action, p_old, p_new, p_content,
            CASE WHEN v_person > 0 THEN v_admin END, NOW(), IFNULL(v_admin, 'SYSTEM'));

END//

-- ── 배송 규칙
DROP TRIGGER IF EXISTS TRG_CONTRACT_ROW_I//
CREATE TRIGGER TRG_CONTRACT_ROW_I BEFORE INSERT ON CARRIER_CONTRACT
FOR EACH ROW
main: BEGIN
    DECLARE v_type VARCHAR(10);
    DECLARE EXIT HANDLER FOR NOT FOUND BEGIN  END;
    
    SELECT CARRIER_TYPE INTO v_type FROM CARRIER WHERE CARRIER_CODE = NEW.CARRIER_CODE FOR UPDATE;
    IF v_type <> '택배' THEN
        SET @err_msg = IFNULL(SUBSTRING('-20143 ' || ('TRG_CONTRACT_ROW 택배계약: 퀵업체는 계약을 넣지 않음 (택배 구분 택배사만)'), 1, 128), '-20143 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
END//

-- ── 배송 규칙
DROP TRIGGER IF EXISTS TRG_CONTRACT_ROW_U//
CREATE TRIGGER TRG_CONTRACT_ROW_U BEFORE UPDATE ON CARRIER_CONTRACT
FOR EACH ROW
main: BEGIN
    DECLARE v_type VARCHAR(10);
    DECLARE EXIT HANDLER FOR NOT FOUND BEGIN  END;
    IF (NOT (NEW.CARRIER_CODE <=> OLD.CARRIER_CODE) OR NOT (NEW.START_DATE <=> OLD.START_DATE) OR NOT (NEW.END_DATE <=> OLD.END_DATE)) THEN

    SELECT CARRIER_TYPE INTO v_type FROM CARRIER WHERE CARRIER_CODE = NEW.CARRIER_CODE FOR UPDATE;
    IF v_type <> '택배' THEN
        SET @err_msg = IFNULL(SUBSTRING('-20143 ' || ('TRG_CONTRACT_ROW 택배계약: 퀵업체는 계약을 넣지 않음 (택배 구분 택배사만)'), 1, 128), '-20143 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    END IF;
END//

-- ── 배송 규칙
DROP TRIGGER IF EXISTS TRG_CONTRACT_OVERLAP_I//
CREATE TRIGGER TRG_CONTRACT_OVERLAP_I AFTER INSERT ON CARRIER_CONTRACT
FOR EACH ROW
main: BEGIN
    DECLARE v_cnt DECIMAL(20,4);
    
    SELECT COUNT(*) INTO v_cnt FROM CARRIER_CONTRACT A JOIN CARRIER_CONTRACT B
        ON A.CARRIER_CODE = B.CARRIER_CODE AND A.CONTRACT_ID < B.CONTRACT_ID
       AND A.START_DATE <= IFNULL(B.END_DATE, DATE '9999-12-31') AND B.START_DATE <= IFNULL(A.END_DATE, DATE '9999-12-31');
    IF v_cnt > 0 THEN
        SET @err_msg = IFNULL(SUBSTRING('-20144 ' || ('TRG_CONTRACT_OVERLAP 택배계약: 같은 택배사의 계약 기간이 겹침 (예전 계약의 계약끝일을 먼저 정해야 함)'), 1, 128), '-20144 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;

END//

-- ── 배송 규칙
DROP TRIGGER IF EXISTS TRG_CONTRACT_OVERLAP_U//
CREATE TRIGGER TRG_CONTRACT_OVERLAP_U AFTER UPDATE ON CARRIER_CONTRACT
FOR EACH ROW
main: BEGIN
    DECLARE v_cnt DECIMAL(20,4);
    IF (NOT (NEW.CARRIER_CODE <=> OLD.CARRIER_CODE) OR NOT (NEW.START_DATE <=> OLD.START_DATE) OR NOT (NEW.END_DATE <=> OLD.END_DATE)) THEN

    SELECT COUNT(*) INTO v_cnt FROM CARRIER_CONTRACT A JOIN CARRIER_CONTRACT B
        ON A.CARRIER_CODE = B.CARRIER_CODE AND A.CONTRACT_ID < B.CONTRACT_ID
       AND A.START_DATE <= IFNULL(B.END_DATE, DATE '9999-12-31') AND B.START_DATE <= IFNULL(A.END_DATE, DATE '9999-12-31');
    IF v_cnt > 0 THEN
        SET @err_msg = IFNULL(SUBSTRING('-20144 ' || ('TRG_CONTRACT_OVERLAP 택배계약: 같은 택배사의 계약 기간이 겹침 (예전 계약의 계약끝일을 먼저 정해야 함)'), 1, 128), '-20144 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;

    END IF;
END//

-- ── 배송 규칙
DROP TRIGGER IF EXISTS TRG_DSP_ROW_I//
CREATE TRIGGER TRG_DSP_ROW_I BEFORE INSERT ON DISPATCH
FOR EACH ROW
main: BEGIN
    DECLARE v_cnt DECIMAL(20,4);
    DECLARE v_ok TINYINT;
    DECLARE o VARCHAR(20);
    DECLARE n VARCHAR(20);
    DECLARE v_ctype VARCHAR(10);
    DECLARE v_cuse CHAR(1);
    
    
    IF NEW.TRACKING_NO IS NULL THEN
        SET NEW.TRACKING_REGISTERED_AT = NULL;
    ELSEIF NEW.TRACKING_REGISTERED_AT IS NULL OR (0 AND IFNULL(NULL, '-') <> NEW.TRACKING_NO AND NEW.TRACKING_REGISTERED_AT = NULL) THEN
        SET NEW.TRACKING_REGISTERED_AT = NOW();
    END IF;
    
    IF 0 AND NULL IS NOT NULL AND IFNULL(NEW.TRACKING_NO, '-') <> NULL THEN
        SET NEW.LABEL_PRINTED_AT = NULL; SET NEW.LABEL_PRINT_COUNT = 0;
    ELSEIF (IFNULL(@delivery_load, 0) = 0) AND NEW.LABEL_PRINTED_AT IS NOT NULL
          AND (1 OR NULL IS NULL OR NEW.LABEL_PRINTED_AT <> NULL) THEN
        SET NEW.LABEL_PRINT_COUNT = CASE WHEN 1 THEN 0 ELSE IFNULL(NULL, 0) END + 1;
    END IF;
    IF NEW.DELIVERY_METHOD = '방문수령' THEN
        IF NEW.CARRIER_CODE IS NOT NULL OR NEW.TRACKING_NO IS NOT NULL THEN
            SET @err_msg = IFNULL(SUBSTRING('-20102 ' || ('TRG_DSP_ROW 방문수령 택배정보: 방문수령은 택배사·운송장이 없어요'), 1, 128), '-20102 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
        IF NEW.SHIPMENT_STATUS NOT IN ('배송준비중', '배송보류', '배송완료', '배송취소') THEN
            SET @err_msg = IFNULL(SUBSTRING('-20104 ' || ('TRG_DSP_ROW 방문수령 상태: 배송준비중 / 배송보류 / 배송완료 / 배송취소만'), 1, 128), '-20104 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
        IF NEW.SHIPMENT_STATUS = '배송완료' AND NEW.ADMIN_ID IS NULL THEN
            SET @err_msg = IFNULL(SUBSTRING('-20103 ' || ('TRG_DSP_ROW 방문수령 관리자: 건넨 관리자 필수'), 1, 128), '-20103 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
    END IF;
    IF (IFNULL(@delivery_load, 0) = 0) AND (NEW.SHIPPED_AT > NOW() + INTERVAL 10 MINUTE OR NEW.DELIVERED_AT > NOW() + INTERVAL 10 MINUTE OR NEW.TRACKING_REGISTERED_AT > NOW() + INTERVAL 10 MINUTE OR NEW.LABEL_PRINTED_AT > NOW() + INTERVAL 10 MINUTE) THEN
        SET @err_msg = IFNULL(SUBSTRING('-20130 ' || ('TRG_DSP_ROW 미래 시각: 발송일시·배송완료일시·운송장넣은일시·송장출력일시는 지금 이후일 수 없음'), 1, 128), '-20130 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    
    IF NEW.CARRIER_CODE IS NOT NULL THEN
        BEGIN  DECLARE EXIT HANDLER FOR NOT FOUND BEGIN SET v_ctype = NULL; END;
    
            SELECT CARRIER_TYPE, USE_YN INTO v_ctype, v_cuse FROM CARRIER WHERE CARRIER_CODE = NEW.CARRIER_CODE;
         END;
        IF v_ctype IS NOT NULL THEN
            IF (NEW.DELIVERY_METHOD = '퀵' AND v_ctype <> '퀵') OR (NEW.DELIVERY_METHOD IN ('계약택배', '개인택배') AND v_ctype <> '택배') THEN
                SET @err_msg = IFNULL(SUBSTRING('-20135 ' || ('TRG_DSP_ROW 택배사 구분: 퀵은 퀵업체, 계약택배·개인택배는 택배사만'), 1, 128), '-20135 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
            END IF;
            IF v_cuse = 'N' AND (1 OR IFNULL(NULL, '-') <> NEW.CARRIER_CODE) AND (IFNULL(@delivery_load, 0) = 0) THEN
                SET @err_msg = IFNULL(SUBSTRING('-20136 ' || ('TRG_DSP_ROW 안 쓰는 택배사: 사용여부 N인 택배사로 새로 보낼 수 없음'), 1, 128), '-20136 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
            END IF;
            
            IF NEW.DELIVERY_METHOD = '계약택배' AND (1 OR IFNULL(NULL, '-') <> NEW.CARRIER_CODE) AND (IFNULL(@delivery_load, 0) = 0) THEN
                SELECT COUNT(*) INTO v_cnt FROM CARRIER_CONTRACT
                 WHERE CARRIER_CODE = NEW.CARRIER_CODE AND START_DATE <= CURDATE() AND (END_DATE IS NULL OR END_DATE >= CURDATE());
                IF v_cnt = 0 THEN
                    SET @err_msg = IFNULL(SUBSTRING('-20145 ' || ('TRG_DSP_ROW 계약 없음: 계약택배는 오늘 유효한 택배계약이 있는 택배사로만 보냄'), 1, 128), '-20145 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
                END IF;
            END IF;
        END IF;
    END IF;
    
    IF NEW.SHIPMENT_TYPE = '출고' AND NEW.DELIVERY_METHOD <> '방문수령' AND NEW.SHIPMENT_STATUS <> '배송취소' THEN
        SELECT COUNT(*) INTO v_cnt FROM SHIPMENT WHERE SHIPMENT_ID = NEW.SHIPMENT_ID AND RECEIPT_METHOD = '방문수령';
        IF v_cnt > 0 THEN
            SET @err_msg = IFNULL(SUBSTRING('-20138 ' || ('TRG_DSP_ROW 방문수령 배송: 고객이 방문수령을 골랐으니 출고 상자는 방문수령만'), 1, 128), '-20138 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
    END IF;
    
    IF (IFNULL(@delivery_load, 0) = 0) AND NEW.SHIPMENT_STATUS IN ('배송중', '배송완료') AND (1 OR NULL NOT IN ('배송중', '배송완료')) THEN
        SELECT COUNT(*) INTO v_cnt FROM SHIPPING_SURCHARGE WHERE SHIPMENT_ID = NEW.SHIPMENT_ID AND SURCHARGE_STATUS = '청구';
        IF v_cnt > 0 THEN
            SET @err_msg = IFNULL(SUBSTRING('-20137 ' || ('TRG_DSP_ROW 추가금 미처리: 청구 중인 배송추가금을 결제하거나 면제해야 보냄'), 1, 128), '-20137 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
    END IF;
    IF NEW.ADMIN_ID IS NOT NULL AND (1 OR IFNULL(NULL, '-') <> NEW.ADMIN_ID) AND NOT FN_ADMIN_ACTIVE(NEW.ADMIN_ID) THEN
        SET @err_msg = IFNULL(SUBSTRING('-20120 ' || ('TRG_DSP_ROW 재직 관리자 아님: 퇴사·휴직·잠금 관리자는 처리할 수 없음'), 1, 128), '-20120 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    IF NOT 0 OR (IFNULL(@delivery_load, 0) = 1) THEN LEAVE main; END IF;

    SET o = NULL; SET n = NEW.SHIPMENT_STATUS;
    
    IF o <> n AND n IN ('배송준비중', '배송보류', '배송대기', '배송중', '배송완료', '배송실패', '배송취소') THEN  
        SET v_ok = (o = '배송준비중' AND n IN ('배송보류', '배송대기', '배송중', '배송취소'))
             OR (o = '배송준비중' AND n = '배송완료' AND NEW.DELIVERY_METHOD = '방문수령')
             OR (o = '배송보류' AND n IN ('배송준비중', '배송취소'))
             OR (o = '배송대기' AND n IN ('배송준비중', '배송보류', '배송중', '배송취소'))
             OR (o = '배송중' AND n IN ('배송완료', '배송실패', '배송대기', '배송준비중'));
        IF NOT v_ok THEN
            SET @err_msg = IFNULL(SUBSTRING('-20110 ' || ('TRG_DSP_ROW 상태 변경 불가: ' || IFNULL(o, '') || ' → ' || IFNULL(n, '') || ' (배송완료·배송실패·배송취소는 끝, 배송취소는 배송중 전만)'), 1, 128), '-20110 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
        IF o = '배송중' AND n IN ('배송대기', '배송준비중') THEN
            SELECT COUNT(*) INTO v_cnt FROM SHIPMENT_HISTORY WHERE DISPATCH_ID = NEW.DISPATCH_ID AND SOURCE = '택배사조회';
            IF v_cnt > 0 THEN
                SET @err_msg = IFNULL(SUBSTRING('-20122 ' || ('TRG_DSP_ROW 되돌리기 불가: 택배사가 이미 집화한 상자'), 1, 128), '-20122 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
            END IF;
        END IF;
    END IF;
    
    IF o IN ('배송중', '배송완료', '배송실패') THEN
        IF NEW.SHIPMENT_ID <> NULL OR NEW.SHIPMENT_TYPE <> NULL OR NEW.DELIVERY_METHOD <> NULL
           OR (NEW.TRACKING_NO IS NOT NULL AND (IFNULL(NULL, '-') <> NEW.TRACKING_NO OR IFNULL(NULL, '-') <> IFNULL(NEW.CARRIER_CODE, '-')))
           OR (o = '배송완료' AND NEW.DELIVERED_AT <> NULL)
           OR (n = o AND IFNULL(NEW.SHIPPED_AT, NOW()) <> IFNULL(NULL, NOW())) THEN
            SET @err_msg = IFNULL(SUBSTRING('-20121 ' || ('TRG_DSP_ROW 상자 잠금: 보낸 상자의 운송장·택배사·방법·종류·받는 곳·발송일시는 못 바꿈'), 1, 128), '-20121 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
    END IF;

END//

-- ── 배송 규칙
DROP TRIGGER IF EXISTS TRG_DSP_ROW_U//
CREATE TRIGGER TRG_DSP_ROW_U BEFORE UPDATE ON DISPATCH
FOR EACH ROW
main: BEGIN
    DECLARE v_cnt DECIMAL(20,4);
    DECLARE v_ok TINYINT;
    DECLARE o VARCHAR(20);
    DECLARE n VARCHAR(20);
    DECLARE v_ctype VARCHAR(10);
    DECLARE v_cuse CHAR(1);
    
    
    IF NEW.TRACKING_NO IS NULL THEN
        SET NEW.TRACKING_REGISTERED_AT = NULL;
    ELSEIF NEW.TRACKING_REGISTERED_AT IS NULL OR (1 AND IFNULL(OLD.TRACKING_NO, '-') <> NEW.TRACKING_NO AND NEW.TRACKING_REGISTERED_AT = OLD.TRACKING_REGISTERED_AT) THEN
        SET NEW.TRACKING_REGISTERED_AT = NOW();
    END IF;
    
    IF 1 AND OLD.TRACKING_NO IS NOT NULL AND IFNULL(NEW.TRACKING_NO, '-') <> OLD.TRACKING_NO THEN
        SET NEW.LABEL_PRINTED_AT = NULL; SET NEW.LABEL_PRINT_COUNT = 0;
    ELSEIF (IFNULL(@delivery_load, 0) = 0) AND NEW.LABEL_PRINTED_AT IS NOT NULL
          AND (0 OR OLD.LABEL_PRINTED_AT IS NULL OR NEW.LABEL_PRINTED_AT <> OLD.LABEL_PRINTED_AT) THEN
        SET NEW.LABEL_PRINT_COUNT = CASE WHEN 0 THEN 0 ELSE IFNULL(OLD.LABEL_PRINT_COUNT, 0) END + 1;
    END IF;
    IF NEW.DELIVERY_METHOD = '방문수령' THEN
        IF NEW.CARRIER_CODE IS NOT NULL OR NEW.TRACKING_NO IS NOT NULL THEN
            SET @err_msg = IFNULL(SUBSTRING('-20102 ' || ('TRG_DSP_ROW 방문수령 택배정보: 방문수령은 택배사·운송장이 없어요'), 1, 128), '-20102 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
        IF NEW.SHIPMENT_STATUS NOT IN ('배송준비중', '배송보류', '배송완료', '배송취소') THEN
            SET @err_msg = IFNULL(SUBSTRING('-20104 ' || ('TRG_DSP_ROW 방문수령 상태: 배송준비중 / 배송보류 / 배송완료 / 배송취소만'), 1, 128), '-20104 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
        IF NEW.SHIPMENT_STATUS = '배송완료' AND NEW.ADMIN_ID IS NULL THEN
            SET @err_msg = IFNULL(SUBSTRING('-20103 ' || ('TRG_DSP_ROW 방문수령 관리자: 건넨 관리자 필수'), 1, 128), '-20103 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
    END IF;
    IF (IFNULL(@delivery_load, 0) = 0) AND (NEW.SHIPPED_AT > NOW() + INTERVAL 10 MINUTE OR NEW.DELIVERED_AT > NOW() + INTERVAL 10 MINUTE OR NEW.TRACKING_REGISTERED_AT > NOW() + INTERVAL 10 MINUTE OR NEW.LABEL_PRINTED_AT > NOW() + INTERVAL 10 MINUTE) THEN
        SET @err_msg = IFNULL(SUBSTRING('-20130 ' || ('TRG_DSP_ROW 미래 시각: 발송일시·배송완료일시·운송장넣은일시·송장출력일시는 지금 이후일 수 없음'), 1, 128), '-20130 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    
    IF NEW.CARRIER_CODE IS NOT NULL THEN
        BEGIN  DECLARE EXIT HANDLER FOR NOT FOUND BEGIN SET v_ctype = NULL; END;
    
            SELECT CARRIER_TYPE, USE_YN INTO v_ctype, v_cuse FROM CARRIER WHERE CARRIER_CODE = NEW.CARRIER_CODE;
         END;
        IF v_ctype IS NOT NULL THEN
            IF (NEW.DELIVERY_METHOD = '퀵' AND v_ctype <> '퀵') OR (NEW.DELIVERY_METHOD IN ('계약택배', '개인택배') AND v_ctype <> '택배') THEN
                SET @err_msg = IFNULL(SUBSTRING('-20135 ' || ('TRG_DSP_ROW 택배사 구분: 퀵은 퀵업체, 계약택배·개인택배는 택배사만'), 1, 128), '-20135 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
            END IF;
            IF v_cuse = 'N' AND (0 OR IFNULL(OLD.CARRIER_CODE, '-') <> NEW.CARRIER_CODE) AND (IFNULL(@delivery_load, 0) = 0) THEN
                SET @err_msg = IFNULL(SUBSTRING('-20136 ' || ('TRG_DSP_ROW 안 쓰는 택배사: 사용여부 N인 택배사로 새로 보낼 수 없음'), 1, 128), '-20136 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
            END IF;
            
            IF NEW.DELIVERY_METHOD = '계약택배' AND (0 OR IFNULL(OLD.CARRIER_CODE, '-') <> NEW.CARRIER_CODE) AND (IFNULL(@delivery_load, 0) = 0) THEN
                SELECT COUNT(*) INTO v_cnt FROM CARRIER_CONTRACT
                 WHERE CARRIER_CODE = NEW.CARRIER_CODE AND START_DATE <= CURDATE() AND (END_DATE IS NULL OR END_DATE >= CURDATE());
                IF v_cnt = 0 THEN
                    SET @err_msg = IFNULL(SUBSTRING('-20145 ' || ('TRG_DSP_ROW 계약 없음: 계약택배는 오늘 유효한 택배계약이 있는 택배사로만 보냄'), 1, 128), '-20145 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
                END IF;
            END IF;
        END IF;
    END IF;
    
    IF NEW.SHIPMENT_TYPE = '출고' AND NEW.DELIVERY_METHOD <> '방문수령' AND NEW.SHIPMENT_STATUS <> '배송취소' THEN
        SELECT COUNT(*) INTO v_cnt FROM SHIPMENT WHERE SHIPMENT_ID = NEW.SHIPMENT_ID AND RECEIPT_METHOD = '방문수령';
        IF v_cnt > 0 THEN
            SET @err_msg = IFNULL(SUBSTRING('-20138 ' || ('TRG_DSP_ROW 방문수령 배송: 고객이 방문수령을 골랐으니 출고 상자는 방문수령만'), 1, 128), '-20138 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
    END IF;
    
    IF (IFNULL(@delivery_load, 0) = 0) AND NEW.SHIPMENT_STATUS IN ('배송중', '배송완료') AND (0 OR OLD.SHIPMENT_STATUS NOT IN ('배송중', '배송완료')) THEN
        SELECT COUNT(*) INTO v_cnt FROM SHIPPING_SURCHARGE WHERE SHIPMENT_ID = NEW.SHIPMENT_ID AND SURCHARGE_STATUS = '청구';
        IF v_cnt > 0 THEN
            SET @err_msg = IFNULL(SUBSTRING('-20137 ' || ('TRG_DSP_ROW 추가금 미처리: 청구 중인 배송추가금을 결제하거나 면제해야 보냄'), 1, 128), '-20137 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
    END IF;
    IF NEW.ADMIN_ID IS NOT NULL AND (0 OR IFNULL(OLD.ADMIN_ID, '-') <> NEW.ADMIN_ID) AND NOT FN_ADMIN_ACTIVE(NEW.ADMIN_ID) THEN
        SET @err_msg = IFNULL(SUBSTRING('-20120 ' || ('TRG_DSP_ROW 재직 관리자 아님: 퇴사·휴직·잠금 관리자는 처리할 수 없음'), 1, 128), '-20120 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    IF NOT 1 OR (IFNULL(@delivery_load, 0) = 1) THEN LEAVE main; END IF;

    SET o = OLD.SHIPMENT_STATUS; SET n = NEW.SHIPMENT_STATUS;
    
    IF o <> n AND n IN ('배송준비중', '배송보류', '배송대기', '배송중', '배송완료', '배송실패', '배송취소') THEN  
        SET v_ok = (o = '배송준비중' AND n IN ('배송보류', '배송대기', '배송중', '배송취소'))
             OR (o = '배송준비중' AND n = '배송완료' AND NEW.DELIVERY_METHOD = '방문수령')
             OR (o = '배송보류' AND n IN ('배송준비중', '배송취소'))
             OR (o = '배송대기' AND n IN ('배송준비중', '배송보류', '배송중', '배송취소'))
             OR (o = '배송중' AND n IN ('배송완료', '배송실패', '배송대기', '배송준비중'));
        IF NOT v_ok THEN
            SET @err_msg = IFNULL(SUBSTRING('-20110 ' || ('TRG_DSP_ROW 상태 변경 불가: ' || IFNULL(o, '') || ' → ' || IFNULL(n, '') || ' (배송완료·배송실패·배송취소는 끝, 배송취소는 배송중 전만)'), 1, 128), '-20110 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
        IF o = '배송중' AND n IN ('배송대기', '배송준비중') THEN
            SELECT COUNT(*) INTO v_cnt FROM SHIPMENT_HISTORY WHERE DISPATCH_ID = NEW.DISPATCH_ID AND SOURCE = '택배사조회';
            IF v_cnt > 0 THEN
                SET @err_msg = IFNULL(SUBSTRING('-20122 ' || ('TRG_DSP_ROW 되돌리기 불가: 택배사가 이미 집화한 상자'), 1, 128), '-20122 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
            END IF;
        END IF;
    END IF;
    
    IF o IN ('배송중', '배송완료', '배송실패') THEN
        IF NEW.SHIPMENT_ID <> OLD.SHIPMENT_ID OR NEW.SHIPMENT_TYPE <> OLD.SHIPMENT_TYPE OR NEW.DELIVERY_METHOD <> OLD.DELIVERY_METHOD
           OR (NEW.TRACKING_NO IS NOT NULL AND (IFNULL(OLD.TRACKING_NO, '-') <> NEW.TRACKING_NO OR IFNULL(OLD.CARRIER_CODE, '-') <> IFNULL(NEW.CARRIER_CODE, '-')))
           OR (o = '배송완료' AND NEW.DELIVERED_AT <> OLD.DELIVERED_AT)
           OR (n = o AND IFNULL(NEW.SHIPPED_AT, NOW()) <> IFNULL(OLD.SHIPPED_AT, NOW())) THEN
            SET @err_msg = IFNULL(SUBSTRING('-20121 ' || ('TRG_DSP_ROW 상자 잠금: 보낸 상자의 운송장·택배사·방법·종류·받는 곳·발송일시는 못 바꿈'), 1, 128), '-20121 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
    END IF;

END//

-- ── 배송 규칙
DROP TRIGGER IF EXISTS TRG_DPI_ROW_I//
CREATE TRIGGER TRG_DPI_ROW_I BEFORE INSERT ON DISPATCH_ITEM
FOR EACH ROW
main: BEGIN
    DECLARE v_cnt DECIMAL(20,4);
    DECLARE v_st VARCHAR(20);
    DECLARE v_lock DECIMAL(20,4);
    
    IF (IFNULL(@delivery_load, 0) = 0) THEN
        
        IF 0 OR 0 THEN
            SELECT SHIPMENT_STATUS INTO v_st FROM DISPATCH WHERE DISPATCH_ID = NULL;
            IF v_st NOT IN ('배송준비중', '배송보류', '배송대기') THEN
                SET @err_msg = IFNULL(SUBSTRING('-20123 ' || ('TRG_DPI_ROW 상자 잠금: 보낸 상자(' || IFNULL(v_st, '') || ')의 상품 줄은 못 바꿈'), 1, 128), '-20123 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
            END IF;
        END IF;
        IF 1 OR 0 THEN
            SELECT SHIPMENT_STATUS INTO v_st FROM DISPATCH WHERE DISPATCH_ID = NEW.DISPATCH_ID;
            IF v_st NOT IN ('배송준비중', '배송보류', '배송대기') THEN
                SET @err_msg = IFNULL(SUBSTRING('-20123 ' || ('TRG_DPI_ROW 상자 잠금: 보낸 상자(' || IFNULL(v_st, '') || ')에는 상품 줄을 못 넣음'), 1, 128), '-20123 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
            END IF;
        END IF;
    END IF;
    IF 1 OR 0 THEN
        
        BEGIN  DECLARE EXIT HANDLER FOR NOT FOUND BEGIN  END;
    
            SELECT 1 INTO v_lock FROM ORDER_DETAIL WHERE ORDER_NO = NEW.ORDER_NO AND ORDER_CODE = NEW.ORDER_CODE FOR UPDATE;
         END;
        IF NEW.CLAIM_ID IS NOT NULL THEN
            SELECT COUNT(*) INTO v_cnt FROM CLAIM WHERE CLAIM_ID = NEW.CLAIM_ID AND ORDER_NO = NEW.ORDER_NO AND ORDER_CODE = NEW.ORDER_CODE;
            IF v_cnt = 0 THEN
                SET @err_msg = IFNULL(SUBSTRING('-20109 ' || ('TRG_DPI_ROW 신청 상품줄 불일치: 취소교환반품 신청과 다른 상품 줄'), 1, 128), '-20109 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
            END IF;
        END IF;
    END IF;

END//

-- ── 배송 규칙
DROP TRIGGER IF EXISTS TRG_DPI_ROW_U//
CREATE TRIGGER TRG_DPI_ROW_U BEFORE UPDATE ON DISPATCH_ITEM
FOR EACH ROW
main: BEGIN
    DECLARE v_cnt DECIMAL(20,4);
    DECLARE v_st VARCHAR(20);
    DECLARE v_lock DECIMAL(20,4);
    
    IF (IFNULL(@delivery_load, 0) = 0) THEN
        
        IF 1 OR 0 THEN
            SELECT SHIPMENT_STATUS INTO v_st FROM DISPATCH WHERE DISPATCH_ID = OLD.DISPATCH_ID;
            IF v_st NOT IN ('배송준비중', '배송보류', '배송대기') THEN
                SET @err_msg = IFNULL(SUBSTRING('-20123 ' || ('TRG_DPI_ROW 상자 잠금: 보낸 상자(' || IFNULL(v_st, '') || ')의 상품 줄은 못 바꿈'), 1, 128), '-20123 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
            END IF;
        END IF;
        IF 0 OR 1 THEN
            SELECT SHIPMENT_STATUS INTO v_st FROM DISPATCH WHERE DISPATCH_ID = NEW.DISPATCH_ID;
            IF v_st NOT IN ('배송준비중', '배송보류', '배송대기') THEN
                SET @err_msg = IFNULL(SUBSTRING('-20123 ' || ('TRG_DPI_ROW 상자 잠금: 보낸 상자(' || IFNULL(v_st, '') || ')에는 상품 줄을 못 넣음'), 1, 128), '-20123 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
            END IF;
        END IF;
    END IF;
    IF 0 OR 1 THEN
        
        BEGIN  DECLARE EXIT HANDLER FOR NOT FOUND BEGIN  END;
    
            SELECT 1 INTO v_lock FROM ORDER_DETAIL WHERE ORDER_NO = NEW.ORDER_NO AND ORDER_CODE = NEW.ORDER_CODE FOR UPDATE;
         END;
        IF NEW.CLAIM_ID IS NOT NULL THEN
            SELECT COUNT(*) INTO v_cnt FROM CLAIM WHERE CLAIM_ID = NEW.CLAIM_ID AND ORDER_NO = NEW.ORDER_NO AND ORDER_CODE = NEW.ORDER_CODE;
            IF v_cnt = 0 THEN
                SET @err_msg = IFNULL(SUBSTRING('-20109 ' || ('TRG_DPI_ROW 신청 상품줄 불일치: 취소교환반품 신청과 다른 상품 줄'), 1, 128), '-20109 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
            END IF;
        END IF;
    END IF;

END//

-- ── 배송 규칙
DROP TRIGGER IF EXISTS TRG_DPI_ROW_D//
CREATE TRIGGER TRG_DPI_ROW_D BEFORE DELETE ON DISPATCH_ITEM
FOR EACH ROW
main: BEGIN
    DECLARE v_cnt DECIMAL(20,4);
    DECLARE v_st VARCHAR(20);
    DECLARE v_lock DECIMAL(20,4);
    
    IF (IFNULL(@delivery_load, 0) = 0) THEN
        
        IF 0 OR 1 THEN
            SELECT SHIPMENT_STATUS INTO v_st FROM DISPATCH WHERE DISPATCH_ID = OLD.DISPATCH_ID;
            IF v_st NOT IN ('배송준비중', '배송보류', '배송대기') THEN
                SET @err_msg = IFNULL(SUBSTRING('-20123 ' || ('TRG_DPI_ROW 상자 잠금: 보낸 상자(' || IFNULL(v_st, '') || ')의 상품 줄은 못 바꿈'), 1, 128), '-20123 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
            END IF;
        END IF;
        IF 0 OR 0 THEN
            SELECT SHIPMENT_STATUS INTO v_st FROM DISPATCH WHERE DISPATCH_ID = NULL;
            IF v_st NOT IN ('배송준비중', '배송보류', '배송대기') THEN
                SET @err_msg = IFNULL(SUBSTRING('-20123 ' || ('TRG_DPI_ROW 상자 잠금: 보낸 상자(' || IFNULL(v_st, '') || ')에는 상품 줄을 못 넣음'), 1, 128), '-20123 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
            END IF;
        END IF;
    END IF;
    IF 0 OR 0 THEN
        
        BEGIN  DECLARE EXIT HANDLER FOR NOT FOUND BEGIN  END;
    
            SELECT 1 INTO v_lock FROM ORDER_DETAIL WHERE ORDER_NO = NULL AND ORDER_CODE = NULL FOR UPDATE;
         END;
        IF NULL IS NOT NULL THEN
            SELECT COUNT(*) INTO v_cnt FROM CLAIM WHERE CLAIM_ID = NULL AND ORDER_NO = NULL AND ORDER_CODE = NULL;
            IF v_cnt = 0 THEN
                SET @err_msg = IFNULL(SUBSTRING('-20109 ' || ('TRG_DPI_ROW 신청 상품줄 불일치: 취소교환반품 신청과 다른 상품 줄'), 1, 128), '-20109 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
            END IF;
        END IF;
    END IF;

END//

-- ── 배송 규칙
DROP PROCEDURE IF EXISTS CHK_DISPATCH_SET//
CREATE PROCEDURE CHK_DISPATCH_SET()
main: BEGIN
    DECLARE v_cnt DECIMAL(20,4);
    
    SELECT COUNT(*) INTO v_cnt FROM DISPATCH_ITEM I JOIN DISPATCH D ON D.DISPATCH_ID = I.DISPATCH_ID
     WHERE (D.SHIPMENT_TYPE = '출고' AND I.ORIGINAL_DISPATCH_ITEM_ID IS NOT NULL) OR (D.SHIPMENT_TYPE <> '출고' AND I.ORIGINAL_DISPATCH_ITEM_ID IS NULL);
    IF v_cnt > 0 THEN
        SET @err_msg = IFNULL(SUBSTRING('-20113 ' || ('CHK_DISPATCH_SET 배송종류와 원래 상품: 출고면 원래보낸상품ID 없음, 재발송·회수면 필수'), 1, 128), '-20113 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    
    SELECT COUNT(*) INTO v_cnt FROM DISPATCH_ITEM I JOIN DISPATCH D ON D.DISPATCH_ID = I.DISPATCH_ID JOIN SHIPMENT S ON S.SHIPMENT_ID = D.SHIPMENT_ID
     WHERE S.ORDER_NO <> I.ORDER_NO;
    IF v_cnt > 0 THEN
        SET @err_msg = IFNULL(SUBSTRING('-20101 ' || ('CHK_DISPATCH_SET 다른 주문의 상품 줄: 상자에는 그 배송 주문의 상품 줄만 (교차주문 합포장 금지)'), 1, 128), '-20101 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    
    SELECT COUNT(*) INTO v_cnt FROM DISPATCH_ITEM C JOIN DISPATCH_ITEM O ON O.DISPATCH_ITEM_ID = C.ORIGINAL_DISPATCH_ITEM_ID WHERE C.QUANTITY > O.QUANTITY;
    IF v_cnt > 0 THEN
        SET @err_msg = IFNULL(SUBSTRING('-20107 ' || ('CHK_DISPATCH_SET 원래 수량 초과: 재발송·회수 수량 ≤ 원래 발송상품 수량'), 1, 128), '-20107 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    
    SELECT COUNT(*) INTO v_cnt FROM DISPATCH_ITEM C JOIN DISPATCH CD ON CD.DISPATCH_ID = C.DISPATCH_ID
      JOIN DISPATCH_ITEM O ON O.DISPATCH_ITEM_ID = C.ORIGINAL_DISPATCH_ITEM_ID JOIN DISPATCH OD ON OD.DISPATCH_ID = O.DISPATCH_ID
     WHERE CD.SHIPMENT_STATUS <> '배송취소' AND OD.SHIPMENT_STATUS NOT IN ('배송완료', '배송실패');
    IF v_cnt > 0 THEN
        SET @err_msg = IFNULL(SUBSTRING('-20124 ' || ('CHK_DISPATCH_SET 원래 상자 상태: 회수·재발송은 원래 상자가 배송완료·배송실패일 때만 (아직 안 보냈거나 취소된 상자는 안 됨)'), 1, 128), '-20124 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    
    SELECT COUNT(*) INTO v_cnt FROM (
        SELECT O.DISPATCH_ITEM_ID, O.QUANTITY, SUM(C.QUANTITY) Q FROM DISPATCH_ITEM C JOIN DISPATCH CD ON CD.DISPATCH_ID = C.DISPATCH_ID
          JOIN DISPATCH_ITEM O ON O.DISPATCH_ITEM_ID = C.ORIGINAL_DISPATCH_ITEM_ID
         WHERE CD.SHIPMENT_TYPE = '회수' AND CD.SHIPMENT_STATUS NOT IN ('배송취소', '배송실패')
         GROUP BY O.DISPATCH_ITEM_ID, O.QUANTITY) AS dt1 WHERE Q > QUANTITY;
    IF v_cnt > 0 THEN
        SET @err_msg = IFNULL(SUBSTRING('-20107 ' || ('CHK_DISPATCH_SET 회수 수량 초과: 회수 합계 ≤ 원래 발송상품 수량'), 1, 128), '-20107 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    
    SELECT COUNT(*) INTO v_cnt FROM (
        SELECT O.DISPATCH_ITEM_ID, O.QUANTITY, SUM(C.QUANTITY) Q FROM DISPATCH_ITEM C JOIN DISPATCH CD ON CD.DISPATCH_ID = C.DISPATCH_ID
          JOIN DISPATCH_ITEM O ON O.DISPATCH_ITEM_ID = C.ORIGINAL_DISPATCH_ITEM_ID
         WHERE CD.SHIPMENT_TYPE = '재발송' AND CD.SHIPMENT_STATUS NOT IN ('배송취소', '배송실패')
           AND NOT EXISTS (SELECT 1 FROM DELIVERY_PROBLEM P JOIN DELIVERY_PROBLEM_TYPE T ON T.PROBLEM_TYPE_CODE = P.PROBLEM_TYPE_CODE
                            WHERE T.NEEDS_RESEND_YN = 'Y' AND P.DISPATCH_ID = C.DISPATCH_ID AND IFNULL(P.DISPATCH_ITEM_ID, C.DISPATCH_ITEM_ID) = C.DISPATCH_ITEM_ID)
         GROUP BY O.DISPATCH_ITEM_ID, O.QUANTITY) AS dt2 WHERE Q > QUANTITY;
    IF v_cnt > 0 THEN
        SET @err_msg = IFNULL(SUBSTRING('-20131 ' || ('CHK_DISPATCH_SET 이중 재발송: 아직 살아 있는 재발송이 있음 (그 재발송이 다시 분실·파손이면 배송문제를 먼저 등록)'), 1, 128), '-20131 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    
    SELECT COUNT(*) INTO v_cnt FROM DISPATCH_ITEM I JOIN DISPATCH D ON D.DISPATCH_ID = I.DISPATCH_ID JOIN CLAIM C ON C.CLAIM_ID = I.CLAIM_ID
     WHERE D.SHIPMENT_STATUS <> '배송취소'
       AND (   (D.SHIPMENT_TYPE = '출고')
            OR (D.SHIPMENT_TYPE = '회수' AND C.CLAIM_TYPE NOT IN ('반품', '교환'))
            OR (D.SHIPMENT_TYPE = '재발송' AND C.CLAIM_TYPE <> '교환')
            OR IFNULL(C.CLAIM_STATUS, '접수') NOT IN ('승인', '회수중', '완료'));
    IF v_cnt > 0 THEN
        SET @err_msg = IFNULL(SUBSTRING('-20133 ' || ('CHK_DISPATCH_SET 신청과 발송 불일치: 회수는 반품·교환, 재발송은 교환 신청만, 출고는 신청 없이, 신청이 승인된 뒤에만'), 1, 128), '-20133 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    
    SELECT COUNT(*) INTO v_cnt FROM (
        SELECT I.CLAIM_ID, D.SHIPMENT_TYPE, SUM(I.QUANTITY) Q FROM DISPATCH_ITEM I JOIN DISPATCH D ON D.DISPATCH_ID = I.DISPATCH_ID
         WHERE I.CLAIM_ID IS NOT NULL AND D.SHIPMENT_STATUS NOT IN ('배송취소', '배송실패') GROUP BY I.CLAIM_ID, D.SHIPMENT_TYPE) X
      JOIN CLAIM C ON C.CLAIM_ID = X.CLAIM_ID
     WHERE X.Q > IFNULL(C.CLAIM_QTY, 0);
    IF v_cnt > 0 THEN
        SET @err_msg = IFNULL(SUBSTRING('-20134 ' || ('CHK_DISPATCH_SET 신청수량 초과: 한 신청으로 회수·재발송하는 수량 ≤ 신청수량'), 1, 128), '-20134 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    SELECT COUNT(*) INTO v_cnt FROM (
        SELECT I.ORDER_NO, I.ORDER_CODE, SUM(I.QUANTITY) Q FROM DISPATCH_ITEM I JOIN DISPATCH D ON D.DISPATCH_ID = I.DISPATCH_ID
         WHERE D.SHIPMENT_TYPE = '출고' AND D.SHIPMENT_STATUS <> '배송취소' GROUP BY I.ORDER_NO, I.ORDER_CODE) X
      JOIN ORDER_DETAIL OD ON OD.ORDER_NO = X.ORDER_NO AND OD.ORDER_CODE = X.ORDER_CODE
     WHERE X.Q > OD.QUANTITY - OD.CANCELED_QTY;
    IF v_cnt > 0 THEN
        SET @err_msg = IFNULL(SUBSTRING('-20108 ' || ('CHK_DISPATCH_SET 출고 수량 초과: 출고 합계 ≤ 주문수량 − 취소수량'), 1, 128), '-20108 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;

END//

-- ── 배송 규칙
DROP TRIGGER IF EXISTS TRG_DSP_SET_I//
CREATE TRIGGER TRG_DSP_SET_I AFTER INSERT ON DISPATCH
FOR EACH ROW
main: BEGIN
    
     CALL CHK_DISPATCH_SET; 
END//

-- ── 배송 규칙
DROP TRIGGER IF EXISTS TRG_DSP_SET_U//
CREATE TRIGGER TRG_DSP_SET_U AFTER UPDATE ON DISPATCH
FOR EACH ROW
main: BEGIN
    
     CALL CHK_DISPATCH_SET; 
END//

-- ── 배송 규칙
DROP TRIGGER IF EXISTS TRG_DPI_SET_I//
CREATE TRIGGER TRG_DPI_SET_I AFTER INSERT ON DISPATCH_ITEM
FOR EACH ROW
main: BEGIN
    
     CALL CHK_DISPATCH_SET; 
END//

-- ── 배송 규칙
DROP TRIGGER IF EXISTS TRG_DPI_SET_U//
CREATE TRIGGER TRG_DPI_SET_U AFTER UPDATE ON DISPATCH_ITEM
FOR EACH ROW
main: BEGIN
    
     CALL CHK_DISPATCH_SET; 
END//

-- ── 배송 규칙
DROP TRIGGER IF EXISTS TRG_DPI_SET_D//
CREATE TRIGGER TRG_DPI_SET_D AFTER DELETE ON DISPATCH_ITEM
FOR EACH ROW
main: BEGIN
    
     CALL CHK_DISPATCH_SET; 
END//

-- ── 배송 규칙
DROP TRIGGER IF EXISTS TRG_OD_SHIPPED//
CREATE TRIGGER TRG_OD_SHIPPED AFTER UPDATE ON ORDER_DETAIL
FOR EACH ROW
main: BEGIN
    DECLARE v_cnt DECIMAL(20,4);
    IF (NOT (NEW.QUANTITY <=> OLD.QUANTITY) OR NOT (NEW.CANCELED_QTY <=> OLD.CANCELED_QTY)) THEN

    SELECT COUNT(*) INTO v_cnt FROM (
        SELECT I.ORDER_NO, I.ORDER_CODE, SUM(I.QUANTITY) Q FROM DISPATCH_ITEM I JOIN DISPATCH D ON D.DISPATCH_ID = I.DISPATCH_ID
         WHERE D.SHIPMENT_TYPE = '출고' AND D.SHIPMENT_STATUS <> '배송취소' GROUP BY I.ORDER_NO, I.ORDER_CODE) X
      JOIN ORDER_DETAIL OD ON OD.ORDER_NO = X.ORDER_NO AND OD.ORDER_CODE = X.ORDER_CODE
     WHERE X.Q > OD.QUANTITY - OD.CANCELED_QTY;
    IF v_cnt > 0 THEN
        SET @err_msg = IFNULL(SUBSTRING('-20132 ' || ('TRG_OD_SHIPPED 출고된 수량 취소: 이미 상자에 넣은(보낸) 수량은 취소가 아니라 반품·발송 취소로'), 1, 128), '-20132 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;

    END IF;
END//

-- ── 배송 규칙
DROP TRIGGER IF EXISTS TRG_SHIP_ADDR//
CREATE TRIGGER TRG_SHIP_ADDR BEFORE UPDATE ON SHIPMENT
FOR EACH ROW
main: BEGIN
    DECLARE v_sent DECIMAL(20,4);
    DECLARE v_prob DECIMAL(20,4);
    IF (NOT (NEW.RECEIVER_NAME <=> OLD.RECEIVER_NAME) OR NOT (NEW.RECEIVER_PHONE <=> OLD.RECEIVER_PHONE) OR NOT (NEW.ZIPCODE <=> OLD.ZIPCODE) OR NOT (NEW.ROAD_ADDRESS <=> OLD.ROAD_ADDRESS) OR NOT (NEW.ADDRESS_DETAIL <=> OLD.ADDRESS_DETAIL)) THEN

    IF (IFNULL(@delivery_load, 0) = 1) THEN LEAVE main; END IF;
    SELECT COUNT(*) INTO v_sent FROM DISPATCH WHERE SHIPMENT_ID = NEW.SHIPMENT_ID AND SHIPMENT_STATUS IN ('배송중', '배송완료', '배송실패');
    SELECT COUNT(*) INTO v_prob FROM DELIVERY_PROBLEM P JOIN DISPATCH D ON D.DISPATCH_ID = P.DISPATCH_ID 
     WHERE D.SHIPMENT_ID = NEW.SHIPMENT_ID AND P.PROBLEM_STATUS NOT IN ('해결', '취소')
       AND EXISTS (SELECT 1 FROM DELIVERY_PROBLEM_STEP S WHERE S.PROBLEM_TYPE_CODE = P.PROBLEM_TYPE_CODE AND S.ACTION_TYPE IN ('주소변경', '수령장소변경'));
    IF v_sent > 0 AND v_prob = 0 THEN
        SET @err_msg = IFNULL(SUBSTRING('-20129 ' || ('TRG_SHIP_ADDR 보낸 뒤 주소 변경: 보낸 상자가 있으면 처리단계에 주소변경·수령장소변경이 있는 배송문제(미해결)가 있을 때만 고침'), 1, 128), '-20129 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;

    END IF;
END//

-- ── 배송 규칙
DROP TRIGGER IF EXISTS TRG_SHIP_ADDR_LOG//
CREATE TRIGGER TRG_SHIP_ADDR_LOG AFTER UPDATE ON SHIPMENT
FOR EACH ROW
main: BEGIN
    
    IF (NOT (NEW.RECEIVER_NAME <=> OLD.RECEIVER_NAME) OR NOT (NEW.RECEIVER_PHONE <=> OLD.RECEIVER_PHONE) OR NOT (NEW.ZIPCODE <=> OLD.ZIPCODE) OR NOT (NEW.ROAD_ADDRESS <=> OLD.ROAD_ADDRESS) OR NOT (NEW.ADDRESS_DETAIL <=> OLD.ADDRESS_DETAIL)) THEN

    CALL PR_SH_LOG(NEW.SHIPMENT_ID, NULL, NULL, NULL, NULL, NULL,
        SUBSTR('받는 곳 변경 전: ' || IFNULL(OLD.RECEIVER_NAME, '') || ' / ' || IFNULL(OLD.RECEIVER_PHONE, '') || ' / ' || IFNULL(OLD.ZIPCODE, '') || ' ' || IFNULL(OLD.ROAD_ADDRESS, '') || ' ' || IFNULL(OLD.ADDRESS_DETAIL, ''), 1, 500));

    END IF;
END//

-- TRG_DP_ROW: 손으로 옮김 (03b_manual.sql)

-- ── 배송 규칙
DROP TRIGGER IF EXISTS TRG_SH_GUARD_I//
CREATE TRIGGER TRG_SH_GUARD_I BEFORE INSERT ON SHIPMENT_HISTORY
FOR EACH ROW
main: BEGIN
    DECLARE v_ship DECIMAL(20,4);
    DECLARE v_trk VARCHAR(30);
    
    
    IF 0 AND (IFNULL(@g_courier_purge_on, 0) = 1) THEN
        IF IFNULL(NEW.CONTENT, '-') <> IFNULL(NULL, '-') OR NEW.OCCURRED_AT <> NULL OR NEW.SOURCE <> NULL OR IFNULL(NEW.DISPATCH_ID, -1) <> IFNULL(NULL, -1)
           OR IFNULL(NEW.CARRIER_STEP, '-') <> IFNULL(NULL, '-') OR IFNULL(NEW.CARRIER_LOCATION, '-') <> IFNULL(NULL, '-') OR IFNULL(NEW.VEHICLE_NO, '-') <> IFNULL(NULL, '-') THEN
            SET @err_msg = IFNULL(SUBSTRING('-20111 ' || ('TRG_SH_GUARD 기록 수정 금지: 파기 절차는 기사 이름·연락처만 덮음'), 1, 128), '-20111 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
        LEAVE main;
    END IF;
    IF 0 OR 0 THEN
        SET @err_msg = IFNULL(SUBSTRING('-20111 ' || ('TRG_SH_GUARD 기록 수정 금지: 배송이력은 고치거나 지우지 않음'), 1, 128), '-20111 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    IF NEW.DISPATCH_ID IS NOT NULL THEN
        SELECT SHIPMENT_ID, TRACKING_NO INTO v_ship, v_trk FROM DISPATCH WHERE DISPATCH_ID = NEW.DISPATCH_ID;
        IF v_ship <> NEW.SHIPMENT_ID THEN
            SET @err_msg = IFNULL(SUBSTRING('-20112 ' || ('TRG_SH_GUARD 배송 불일치: 발송과 배송ID가 다름'), 1, 128), '-20112 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
        IF NEW.SOURCE = '택배사조회' AND v_trk IS NULL THEN
            SET @err_msg = IFNULL(SUBSTRING('-20125 ' || ('TRG_SH_GUARD 운송장 없는 추적: 운송장이 없는 상자(방문수령·발송 전)에는 택배사 추적 기록이 없음'), 1, 128), '-20125 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
    ELSEIF NEW.SOURCE = '택배사조회' THEN
        SET @err_msg = IFNULL(SUBSTRING('-20125 ' || ('TRG_SH_GUARD 운송장 없는 추적: 택배사 추적은 상자(발송ID)가 있어야 함'), 1, 128), '-20125 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    IF NEW.DELIVERY_PROBLEM_ID IS NOT NULL THEN
        SELECT D.SHIPMENT_ID INTO v_ship FROM DELIVERY_PROBLEM P JOIN DISPATCH D ON D.DISPATCH_ID = P.DISPATCH_ID WHERE P.DELIVERY_PROBLEM_ID = NEW.DELIVERY_PROBLEM_ID;
        IF v_ship <> NEW.SHIPMENT_ID THEN
            SET @err_msg = IFNULL(SUBSTRING('-20115 ' || ('TRG_SH_GUARD 문제 배송 불일치: 다른 주문 배송의 배송문제'), 1, 128), '-20115 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
    END IF;
    IF (IFNULL(@delivery_load, 0) = 0) AND NEW.OCCURRED_AT > NOW() + INTERVAL 10 MINUTE THEN
        SET @err_msg = IFNULL(SUBSTRING('-20130 ' || ('TRG_SH_GUARD 미래 시각: 발생일시는 지금 이후일 수 없음'), 1, 128), '-20130 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    IF NEW.ADMIN_ID IS NOT NULL AND (IFNULL(@delivery_load, 0) = 0) AND NOT FN_ADMIN_ACTIVE(NEW.ADMIN_ID) THEN
        SET @err_msg = IFNULL(SUBSTRING('-20120 ' || ('TRG_SH_GUARD 재직 관리자 아님: 퇴사·휴직·잠금 관리자 이름으로 기록할 수 없음'), 1, 128), '-20120 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;

END//

-- ── 배송 규칙
DROP TRIGGER IF EXISTS TRG_SH_GUARD_U//
CREATE TRIGGER TRG_SH_GUARD_U BEFORE UPDATE ON SHIPMENT_HISTORY
FOR EACH ROW
main: BEGIN
    DECLARE v_ship DECIMAL(20,4);
    DECLARE v_trk VARCHAR(30);
    
    
    IF 1 AND (IFNULL(@g_courier_purge_on, 0) = 1) THEN
        IF IFNULL(NEW.CONTENT, '-') <> IFNULL(OLD.CONTENT, '-') OR NEW.OCCURRED_AT <> OLD.OCCURRED_AT OR NEW.SOURCE <> OLD.SOURCE OR IFNULL(NEW.DISPATCH_ID, -1) <> IFNULL(OLD.DISPATCH_ID, -1)
           OR IFNULL(NEW.CARRIER_STEP, '-') <> IFNULL(OLD.CARRIER_STEP, '-') OR IFNULL(NEW.CARRIER_LOCATION, '-') <> IFNULL(OLD.CARRIER_LOCATION, '-') OR IFNULL(NEW.VEHICLE_NO, '-') <> IFNULL(OLD.VEHICLE_NO, '-') THEN
            SET @err_msg = IFNULL(SUBSTRING('-20111 ' || ('TRG_SH_GUARD 기록 수정 금지: 파기 절차는 기사 이름·연락처만 덮음'), 1, 128), '-20111 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
        LEAVE main;
    END IF;
    IF 1 OR 0 THEN
        SET @err_msg = IFNULL(SUBSTRING('-20111 ' || ('TRG_SH_GUARD 기록 수정 금지: 배송이력은 고치거나 지우지 않음'), 1, 128), '-20111 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    IF NEW.DISPATCH_ID IS NOT NULL THEN
        SELECT SHIPMENT_ID, TRACKING_NO INTO v_ship, v_trk FROM DISPATCH WHERE DISPATCH_ID = NEW.DISPATCH_ID;
        IF v_ship <> NEW.SHIPMENT_ID THEN
            SET @err_msg = IFNULL(SUBSTRING('-20112 ' || ('TRG_SH_GUARD 배송 불일치: 발송과 배송ID가 다름'), 1, 128), '-20112 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
        IF NEW.SOURCE = '택배사조회' AND v_trk IS NULL THEN
            SET @err_msg = IFNULL(SUBSTRING('-20125 ' || ('TRG_SH_GUARD 운송장 없는 추적: 운송장이 없는 상자(방문수령·발송 전)에는 택배사 추적 기록이 없음'), 1, 128), '-20125 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
    ELSEIF NEW.SOURCE = '택배사조회' THEN
        SET @err_msg = IFNULL(SUBSTRING('-20125 ' || ('TRG_SH_GUARD 운송장 없는 추적: 택배사 추적은 상자(발송ID)가 있어야 함'), 1, 128), '-20125 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    IF NEW.DELIVERY_PROBLEM_ID IS NOT NULL THEN
        SELECT D.SHIPMENT_ID INTO v_ship FROM DELIVERY_PROBLEM P JOIN DISPATCH D ON D.DISPATCH_ID = P.DISPATCH_ID WHERE P.DELIVERY_PROBLEM_ID = NEW.DELIVERY_PROBLEM_ID;
        IF v_ship <> NEW.SHIPMENT_ID THEN
            SET @err_msg = IFNULL(SUBSTRING('-20115 ' || ('TRG_SH_GUARD 문제 배송 불일치: 다른 주문 배송의 배송문제'), 1, 128), '-20115 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
    END IF;
    IF (IFNULL(@delivery_load, 0) = 0) AND NEW.OCCURRED_AT > NOW() + INTERVAL 10 MINUTE THEN
        SET @err_msg = IFNULL(SUBSTRING('-20130 ' || ('TRG_SH_GUARD 미래 시각: 발생일시는 지금 이후일 수 없음'), 1, 128), '-20130 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    IF NEW.ADMIN_ID IS NOT NULL AND (IFNULL(@delivery_load, 0) = 0) AND NOT FN_ADMIN_ACTIVE(NEW.ADMIN_ID) THEN
        SET @err_msg = IFNULL(SUBSTRING('-20120 ' || ('TRG_SH_GUARD 재직 관리자 아님: 퇴사·휴직·잠금 관리자 이름으로 기록할 수 없음'), 1, 128), '-20120 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;

END//

-- ── 배송 규칙
DROP TRIGGER IF EXISTS TRG_SH_GUARD_D//
CREATE TRIGGER TRG_SH_GUARD_D BEFORE DELETE ON SHIPMENT_HISTORY
FOR EACH ROW
main: BEGIN
    DECLARE v_ship DECIMAL(20,4);
    DECLARE v_trk VARCHAR(30);
    
    
    IF 0 AND (IFNULL(@g_courier_purge_on, 0) = 1) THEN
        IF IFNULL(NULL, '-') <> IFNULL(OLD.CONTENT, '-') OR NULL <> OLD.OCCURRED_AT OR NULL <> OLD.SOURCE OR IFNULL(NULL, -1) <> IFNULL(OLD.DISPATCH_ID, -1)
           OR IFNULL(NULL, '-') <> IFNULL(OLD.CARRIER_STEP, '-') OR IFNULL(NULL, '-') <> IFNULL(OLD.CARRIER_LOCATION, '-') OR IFNULL(NULL, '-') <> IFNULL(OLD.VEHICLE_NO, '-') THEN
            SET @err_msg = IFNULL(SUBSTRING('-20111 ' || ('TRG_SH_GUARD 기록 수정 금지: 파기 절차는 기사 이름·연락처만 덮음'), 1, 128), '-20111 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
        LEAVE main;
    END IF;
    IF 0 OR 1 THEN
        SET @err_msg = IFNULL(SUBSTRING('-20111 ' || ('TRG_SH_GUARD 기록 수정 금지: 배송이력은 고치거나 지우지 않음'), 1, 128), '-20111 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    IF NULL IS NOT NULL THEN
        SELECT SHIPMENT_ID, TRACKING_NO INTO v_ship, v_trk FROM DISPATCH WHERE DISPATCH_ID = NULL;
        IF v_ship <> NULL THEN
            SET @err_msg = IFNULL(SUBSTRING('-20112 ' || ('TRG_SH_GUARD 배송 불일치: 발송과 배송ID가 다름'), 1, 128), '-20112 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
        IF NULL = '택배사조회' AND v_trk IS NULL THEN
            SET @err_msg = IFNULL(SUBSTRING('-20125 ' || ('TRG_SH_GUARD 운송장 없는 추적: 운송장이 없는 상자(방문수령·발송 전)에는 택배사 추적 기록이 없음'), 1, 128), '-20125 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
    ELSEIF NULL = '택배사조회' THEN
        SET @err_msg = IFNULL(SUBSTRING('-20125 ' || ('TRG_SH_GUARD 운송장 없는 추적: 택배사 추적은 상자(발송ID)가 있어야 함'), 1, 128), '-20125 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    IF NULL IS NOT NULL THEN
        SELECT D.SHIPMENT_ID INTO v_ship FROM DELIVERY_PROBLEM P JOIN DISPATCH D ON D.DISPATCH_ID = P.DISPATCH_ID WHERE P.DELIVERY_PROBLEM_ID = NULL;
        IF v_ship <> NULL THEN
            SET @err_msg = IFNULL(SUBSTRING('-20115 ' || ('TRG_SH_GUARD 문제 배송 불일치: 다른 주문 배송의 배송문제'), 1, 128), '-20115 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
    END IF;
    IF (IFNULL(@delivery_load, 0) = 0) AND NULL > NOW() + INTERVAL 10 MINUTE THEN
        SET @err_msg = IFNULL(SUBSTRING('-20130 ' || ('TRG_SH_GUARD 미래 시각: 발생일시는 지금 이후일 수 없음'), 1, 128), '-20130 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    IF NULL IS NOT NULL AND (IFNULL(@delivery_load, 0) = 0) AND NOT FN_ADMIN_ACTIVE(NULL) THEN
        SET @err_msg = IFNULL(SUBSTRING('-20120 ' || ('TRG_SH_GUARD 재직 관리자 아님: 퇴사·휴직·잠금 관리자 이름으로 기록할 수 없음'), 1, 128), '-20120 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;

END//

-- ── 배송 규칙
DROP FUNCTION IF EXISTS FN_REMOTE_FEE//
CREATE FUNCTION FN_REMOTE_FEE(p_zip VARCHAR(4000)) RETURNS DECIMAL(20,4) READS SQL DATA
main: BEGIN
    DECLARE v DECIMAL(20,4);
    
    IF p_zip IS NULL THEN RETURN 0; END IF;
    SELECT IFNULL(MAX(EXTRA_FEE), 0) INTO v FROM SHIPPING_POLICY P
     WHERE P.POLICY_TYPE IN ('제주', '도서산간') AND p_zip BETWEEN P.ZIPCODE_FROM AND P.ZIPCODE_TO AND P.APPLIED_AT <= NOW()
       AND P.APPLIED_AT = (SELECT MAX(Q.APPLIED_AT) FROM SHIPPING_POLICY Q WHERE Q.POLICY_TYPE = P.POLICY_TYPE AND Q.ZIPCODE_FROM = P.ZIPCODE_FROM AND Q.APPLIED_AT <= NOW());
    RETURN v;

END//

-- FN_BASE_FEE: 손으로 옮김 (03b_manual.sql)

-- ── 배송 규칙
DROP TRIGGER IF EXISTS TRG_SSC_ROW_I//
CREATE TRIGGER TRG_SSC_ROW_I BEFORE INSERT ON SHIPPING_SURCHARGE
FOR EACH ROW
main: BEGIN
    DECLARE v_cnt DECIMAL(20,4);
    
    IF 0 AND NULL NOT IN ('청구', '환불예정') AND (IFNULL(@delivery_load, 0) = 0) THEN
        SET @err_msg = IFNULL(SUBSTRING('-20140 ' || ('TRG_SSC_ROW 끝난 추가금: 결제완료·면제·취소·환불완료된 행은 못 바꿈'), 1, 128), '-20140 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    IF NEW.ADMIN_ID IS NOT NULL AND (1 OR IFNULL(NULL, '-') <> NEW.ADMIN_ID) AND NOT FN_ADMIN_ACTIVE(NEW.ADMIN_ID) THEN
        SET @err_msg = IFNULL(SUBSTRING('-20120 ' || ('TRG_SSC_ROW 재직 관리자 아님: 퇴사·휴직·잠금 관리자는 처리할 수 없음'), 1, 128), '-20120 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    IF NEW.PAYMENT_DETAIL_ID IS NOT NULL THEN
        SELECT COUNT(*) INTO v_cnt FROM PAYMENT_DETAIL D JOIN PAYMENT P ON P.PAYMENT_ID = D.PAYMENT_ID JOIN ORDERS O ON O.ORDER_NO = P.ORDER_NO
         WHERE D.PAYMENT_DETAIL_ID = NEW.PAYMENT_DETAIL_ID AND D.PAY_PURPOSE = '추가배송비' AND D.APPROVAL_STATUS = '승인'
           AND D.PAY_AMOUNT = NEW.AMOUNT AND O.ORDER_NO = (SELECT ORDER_NO FROM SHIPMENT WHERE SHIPMENT_ID = NEW.SHIPMENT_ID);
        IF v_cnt = 0 THEN
            SET @err_msg = IFNULL(SUBSTRING('-20139 ' || ('TRG_SSC_ROW 결제 불일치: 같은 주문의 추가배송비 결제(승인, 금액 = 청구금액)여야 함'), 1, 128), '-20139 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
    END IF;
    
    IF NEW.PAYMENT_CANCEL_ID IS NOT NULL THEN
        SELECT COUNT(*) INTO v_cnt FROM PAYMENT_CANCEL C JOIN PAYMENT_DETAIL D ON D.PAYMENT_DETAIL_ID = C.PAYMENT_DETAIL_ID JOIN PAYMENT P ON P.PAYMENT_ID = D.PAYMENT_ID JOIN ORDERS O ON O.ORDER_NO = P.ORDER_NO
         WHERE C.PAYMENT_CANCEL_ID = NEW.PAYMENT_CANCEL_ID AND C.CANCEL_STATUS = '완료' AND C.CANCEL_AMOUNT = NEW.AMOUNT AND O.ORDER_NO = (SELECT ORDER_NO FROM SHIPMENT WHERE SHIPMENT_ID = NEW.SHIPMENT_ID);
        IF v_cnt = 0 THEN
            SET @err_msg = IFNULL(SUBSTRING('-20141 ' || ('TRG_SSC_ROW 환불 불일치: 같은 주문의 완료된 결제취소(금액 = 돌려줄 금액)여야 함'), 1, 128), '-20141 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
    END IF;

END//

-- ── 배송 규칙
DROP TRIGGER IF EXISTS TRG_SSC_ROW_U//
CREATE TRIGGER TRG_SSC_ROW_U BEFORE UPDATE ON SHIPPING_SURCHARGE
FOR EACH ROW
main: BEGIN
    DECLARE v_cnt DECIMAL(20,4);
    
    IF 1 AND OLD.SURCHARGE_STATUS NOT IN ('청구', '환불예정') AND (IFNULL(@delivery_load, 0) = 0) THEN
        SET @err_msg = IFNULL(SUBSTRING('-20140 ' || ('TRG_SSC_ROW 끝난 추가금: 결제완료·면제·취소·환불완료된 행은 못 바꿈'), 1, 128), '-20140 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    IF NEW.ADMIN_ID IS NOT NULL AND (0 OR IFNULL(OLD.ADMIN_ID, '-') <> NEW.ADMIN_ID) AND NOT FN_ADMIN_ACTIVE(NEW.ADMIN_ID) THEN
        SET @err_msg = IFNULL(SUBSTRING('-20120 ' || ('TRG_SSC_ROW 재직 관리자 아님: 퇴사·휴직·잠금 관리자는 처리할 수 없음'), 1, 128), '-20120 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    IF NEW.PAYMENT_DETAIL_ID IS NOT NULL THEN
        SELECT COUNT(*) INTO v_cnt FROM PAYMENT_DETAIL D JOIN PAYMENT P ON P.PAYMENT_ID = D.PAYMENT_ID JOIN ORDERS O ON O.ORDER_NO = P.ORDER_NO
         WHERE D.PAYMENT_DETAIL_ID = NEW.PAYMENT_DETAIL_ID AND D.PAY_PURPOSE = '추가배송비' AND D.APPROVAL_STATUS = '승인'
           AND D.PAY_AMOUNT = NEW.AMOUNT AND O.ORDER_NO = (SELECT ORDER_NO FROM SHIPMENT WHERE SHIPMENT_ID = NEW.SHIPMENT_ID);
        IF v_cnt = 0 THEN
            SET @err_msg = IFNULL(SUBSTRING('-20139 ' || ('TRG_SSC_ROW 결제 불일치: 같은 주문의 추가배송비 결제(승인, 금액 = 청구금액)여야 함'), 1, 128), '-20139 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
    END IF;
    
    IF NEW.PAYMENT_CANCEL_ID IS NOT NULL THEN
        SELECT COUNT(*) INTO v_cnt FROM PAYMENT_CANCEL C JOIN PAYMENT_DETAIL D ON D.PAYMENT_DETAIL_ID = C.PAYMENT_DETAIL_ID JOIN PAYMENT P ON P.PAYMENT_ID = D.PAYMENT_ID JOIN ORDERS O ON O.ORDER_NO = P.ORDER_NO
         WHERE C.PAYMENT_CANCEL_ID = NEW.PAYMENT_CANCEL_ID AND C.CANCEL_STATUS = '완료' AND C.CANCEL_AMOUNT = NEW.AMOUNT AND O.ORDER_NO = (SELECT ORDER_NO FROM SHIPMENT WHERE SHIPMENT_ID = NEW.SHIPMENT_ID);
        IF v_cnt = 0 THEN
            SET @err_msg = IFNULL(SUBSTRING('-20141 ' || ('TRG_SSC_ROW 환불 불일치: 같은 주문의 완료된 결제취소(금액 = 돌려줄 금액)여야 함'), 1, 128), '-20141 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
    END IF;

END//

-- TRG_SHIP_SURCHARGE: 손으로 옮김 (03b_manual.sql)

-- FN_PURGE_COURIER: 손으로 옮김 (03b_manual.sql)

-- ── 배송 규칙
DROP PROCEDURE IF EXISTS PR_PURGE_COURIER//
CREATE PROCEDURE PR_PURGE_COURIER(IN p_days DECIMAL(20,4))
main: BEGIN
    DECLARE v DECIMAL(20,4);
    
    SET v = FN_PURGE_COURIER(p_days);

END//

-- ── 배송 규칙
DROP TRIGGER IF EXISTS TRG_SHIPMENT_ORDER_FIX//
CREATE TRIGGER TRG_SHIPMENT_ORDER_FIX BEFORE UPDATE ON SHIPMENT
FOR EACH ROW
main: BEGIN
    
    IF (NOT (NEW.ORDER_NO <=> OLD.ORDER_NO)) THEN

    IF NEW.ORDER_NO <> OLD.ORDER_NO THEN
        SET @err_msg = IFNULL(SUBSTRING('-20142 ' || ('TRG_SHIPMENT_ORDER_FIX 배송의 주문 변경 금지: 배송 1행은 처음 만든 주문에만 속함'), 1, 128), '-20142 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;

    END IF;
END//

-- ── 배송 규칙
DROP TRIGGER IF EXISTS TRG_DPT_LOCK//
CREATE TRIGGER TRG_DPT_LOCK BEFORE UPDATE ON DELIVERY_PROBLEM_TYPE
FOR EACH ROW
main: BEGIN
    DECLARE v_n DECIMAL(20,4);
    IF (NOT (NEW.PROBLEM_TYPE_NAME <=> OLD.PROBLEM_TYPE_NAME) OR NOT (NEW.CATEGORY <=> OLD.CATEGORY) OR NOT (NEW.SCOPE <=> OLD.SCOPE)) THEN

    IF (IFNULL(@delivery_load, 0) = 1) THEN LEAVE main; END IF;
    IF NEW.PROBLEM_TYPE_NAME = OLD.PROBLEM_TYPE_NAME AND NEW.CATEGORY = OLD.CATEGORY AND NEW.SCOPE = OLD.SCOPE THEN LEAVE main; END IF;
    SELECT COUNT(*) INTO v_n FROM DELIVERY_PROBLEM WHERE PROBLEM_TYPE_CODE = OLD.PROBLEM_TYPE_CODE;
    IF v_n > 0 THEN
        SET @err_msg = IFNULL(SUBSTRING('-20146 ' || ('TRG_DPT_LOCK 이미 쓴 문제 유형은 이름·큰분류·범위를 못 바꿈 (예전 문제의 뜻이 바뀜, 새 코드를 만들고 이 코드는 사용여부 N)'), 1, 128), '-20146 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;

    END IF;
END//

-- ── 배송 규칙
DROP TRIGGER IF EXISTS TRG_DP_END//
CREATE TRIGGER TRG_DP_END BEFORE UPDATE ON DELIVERY_PROBLEM
FOR EACH ROW
main: BEGIN
    
    IF (NOT (NEW.PROBLEM_STATUS <=> OLD.PROBLEM_STATUS)) AND (NEW.PROBLEM_STATUS <> OLD.PROBLEM_STATUS) THEN

    IF (IFNULL(@delivery_load, 0) = 1) THEN LEAVE main; END IF;
    IF OLD.PROBLEM_STATUS IN ('해결', '취소') THEN
        SET @err_msg = IFNULL(SUBSTRING('-20147 ' || ('TRG_DP_END ' || IFNULL(OLD.PROBLEM_STATUS, '') || '된 문제는 다른 상태로 바꾸지 않음 (다시 생기면 새 문제로 접수)'), 1, 128), '-20147 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;

    END IF;
END//

DELIMITER ;

SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs;
-- 손으로 쓴 트리거·프로시저 (여러 행을 함께 보는 규칙은 행 단위 트리거에서 같은 표를 다시 읽어 검사, 상태는 세션 변수로)
--   sql/mysql/03_auto.sql 다음에 실행되어 같은 이름이 있으면 이 파일 것이 남음
SET SESSION sql_mode = CONCAT(@@SESSION.sql_mode, ',PIPES_AS_CONCAT');
DELIMITER //

-- ── 통계 원본: 기타비용은 이 프로시저로만 넣고·고치고·취소. 누가 했는지·권한·이력·관리자기록을 한 번에
--   @admin_id (누가) 가 있어야 하고 비용관리 처리 권한 필요 (-20602, -20603). @g_cost_in_call = 1 인 동안만 표를 바꿀 수 있음 (TRG_COST_GUARD -20609)
DROP FUNCTION IF EXISTS PR_COST_WHO//
CREATE FUNCTION PR_COST_WHO() RETURNS VARCHAR(50) READS SQL DATA
BEGIN
    DECLARE v_admin VARCHAR(50) DEFAULT @admin_id;
    IF v_admin IS NULL THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = '-20602 PR_COST 누가 했는지 모름: @admin_id 없이 비용 변경'; END IF;
    IF FN_ADMIN_HAS_MENU(v_admin, '비용관리', '처리') = 'N' THEN
        SET @err_msg = SUBSTRING('-20603 PR_COST 권한 없음: 재직 중이고 비용관리 처리 권한이 있는 관리자만 (' || IFNULL(v_admin, '') || ')', 1, 128);
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    RETURN v_admin;
END//
DROP PROCEDURE IF EXISTS PR_COST_LOG//
CREATE PROCEDURE PR_COST_LOG(p_admin VARCHAR(50), p_type VARCHAR(20), p_cost_id BIGINT, p_old VARCHAR(200), p_new VARCHAR(200), p_reason VARCHAR(500))
BEGIN
    INSERT INTO ADMIN_LOG (ADMIN_LOG_ID, ADMIN_ID, LOG_TYPE, MENU, TARGET_TYPE, TARGET_KEY, ROW_COUNT, OLD_VALUE, NEW_VALUE, REASON, ACCESS_IP, OCCURRED_AT, CREATED_BY)
    VALUES (NEXTVAL('SEQ_ADMIN_LOG'), p_admin, p_type, '비용관리', '기타비용ID', CAST(p_cost_id AS CHAR), 1, SUBSTRING(p_old, 1, 100), SUBSTRING(p_new, 1, 100), p_reason,
            IFNULL(@access_ip, '-'), NOW(), p_admin);
END//
DROP PROCEDURE IF EXISTS PR_COST_ADD//
CREATE PROCEDURE PR_COST_ADD(p_date DATETIME, p_type VARCHAR(30), p_amount BIGINT, p_memo VARCHAR(500), OUT p_id BIGINT)
BEGIN
    DECLARE v_admin VARCHAR(50) DEFAULT PR_COST_WHO();
    DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN GET DIAGNOSTICS CONDITION 1 @err_text = MESSAGE_TEXT; SET @g_cost_in_call = 0; SET @err_text = SUBSTRING(@err_text, 1, 128); RESIGNAL SET MESSAGE_TEXT = @err_text; END;
    SET p_id = NEXTVAL('SEQ_OTHER_COST'); SET @g_cost_in_call = 1;
    INSERT INTO OTHER_COST (COST_ID, COST_DATE, COST_TYPE, AMOUNT, MEMO, ADMIN_ID, COST_STATUS, CREATED_BY, UPDATED_BY)
    VALUES (p_id, DATE(p_date), p_type, p_amount, p_memo, v_admin, '정상', v_admin, v_admin);
    INSERT INTO OTHER_COST_HISTORY (COST_HISTORY_ID, COST_ID, CHANGE_TYPE, AFTER_COST_DATE, AFTER_COST_TYPE, AFTER_AMOUNT, AFTER_MEMO, CHANGE_ADMIN_ID, CHANGED_AT, CREATED_BY)
    VALUES (NEXTVAL('SEQ_OTHER_COST_HISTORY'), p_id, '등록', DATE(p_date), p_type, p_amount, p_memo, v_admin, NOW(), v_admin);
    CALL PR_COST_LOG(v_admin, '등록', p_id, NULL, DATE_FORMAT(p_date, '%Y-%m-%d') || ' ' || IFNULL(p_type, '') || ' ' || IFNULL(p_amount, ''), NULL);
    SET @g_cost_in_call = 0;
END//
DROP PROCEDURE IF EXISTS PR_COST_UPDATE//
CREATE PROCEDURE PR_COST_UPDATE(p_cost_id BIGINT, p_date DATETIME, p_type VARCHAR(30), p_amount BIGINT, p_memo VARCHAR(500), p_reason VARCHAR(500))
BEGIN
    DECLARE v_admin VARCHAR(50) DEFAULT PR_COST_WHO(); DECLARE o_date DATETIME; DECLARE o_type, o_status VARCHAR(30); DECLARE o_amount BIGINT; DECLARE o_memo VARCHAR(500);
    DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN GET DIAGNOSTICS CONDITION 1 @err_text = MESSAGE_TEXT; SET @g_cost_in_call = 0; SET @err_text = SUBSTRING(@err_text, 1, 128); RESIGNAL SET MESSAGE_TEXT = @err_text; END;
    SELECT COST_DATE, COST_TYPE, AMOUNT, MEMO, COST_STATUS INTO o_date, o_type, o_amount, o_memo, o_status FROM OTHER_COST WHERE COST_ID = p_cost_id FOR UPDATE;
    IF o_status IS NULL THEN SET @err_msg = '-20606 PR_COST 없는 비용: ' || IFNULL(p_cost_id, ''); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg; END IF;
    IF o_status = '취소' THEN SET @err_msg = '-20604 PR_COST 취소된 비용은 고치지 않음 (새로 등록): ' || IFNULL(p_cost_id, ''); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg; END IF;
    IF p_reason IS NULL THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = '-20605 PR_COST 수정 사유 필수'; END IF;
    SET @g_cost_in_call = 1;
    UPDATE OTHER_COST SET COST_DATE = DATE(p_date), COST_TYPE = p_type, AMOUNT = p_amount, MEMO = p_memo, UPDATED_BY = v_admin, UPDATED_AT = NOW() WHERE COST_ID = p_cost_id;
    INSERT INTO OTHER_COST_HISTORY (COST_HISTORY_ID, COST_ID, CHANGE_TYPE, BEFORE_COST_DATE, BEFORE_COST_TYPE, BEFORE_AMOUNT, BEFORE_MEMO,
                                    AFTER_COST_DATE, AFTER_COST_TYPE, AFTER_AMOUNT, AFTER_MEMO, CHANGE_ADMIN_ID, CHANGE_REASON, CHANGED_AT, CREATED_BY)
    VALUES (NEXTVAL('SEQ_OTHER_COST_HISTORY'), p_cost_id, '수정', o_date, o_type, o_amount, o_memo, DATE(p_date), p_type, p_amount, p_memo, v_admin, p_reason, NOW(), v_admin);
    CALL PR_COST_LOG(v_admin, '수정', p_cost_id, DATE_FORMAT(o_date, '%Y-%m-%d') || ' ' || IFNULL(o_type, '') || ' ' || IFNULL(o_amount, ''),
                      DATE_FORMAT(p_date, '%Y-%m-%d') || ' ' || IFNULL(p_type, '') || ' ' || IFNULL(p_amount, ''), p_reason);
    SET @g_cost_in_call = 0;
END//
DROP PROCEDURE IF EXISTS PR_COST_CANCEL//
CREATE PROCEDURE PR_COST_CANCEL(p_cost_id BIGINT, p_reason VARCHAR(500))
BEGIN
    DECLARE v_admin VARCHAR(50) DEFAULT PR_COST_WHO(); DECLARE o_date DATETIME; DECLARE o_type, o_status VARCHAR(30); DECLARE o_amount BIGINT; DECLARE o_memo VARCHAR(500);
    DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN GET DIAGNOSTICS CONDITION 1 @err_text = MESSAGE_TEXT; SET @g_cost_in_call = 0; SET @err_text = SUBSTRING(@err_text, 1, 128); RESIGNAL SET MESSAGE_TEXT = @err_text; END;
    SELECT COST_DATE, COST_TYPE, AMOUNT, MEMO, COST_STATUS INTO o_date, o_type, o_amount, o_memo, o_status FROM OTHER_COST WHERE COST_ID = p_cost_id FOR UPDATE;
    IF o_status IS NULL THEN SET @err_msg = '-20606 PR_COST 없는 비용: ' || IFNULL(p_cost_id, ''); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg; END IF;
    IF o_status = '취소' THEN SET @err_msg = '-20607 PR_COST 이미 취소된 비용: ' || IFNULL(p_cost_id, ''); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg; END IF;
    IF p_reason IS NULL THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = '-20605 PR_COST 취소 사유 필수'; END IF;
    SET @g_cost_in_call = 1;
    UPDATE OTHER_COST SET COST_STATUS = '취소', CANCELED_AT = NOW(), CANCEL_ADMIN_ID = v_admin, CANCEL_REASON = p_reason, UPDATED_BY = v_admin, UPDATED_AT = NOW() WHERE COST_ID = p_cost_id;
    INSERT INTO OTHER_COST_HISTORY (COST_HISTORY_ID, COST_ID, CHANGE_TYPE, BEFORE_COST_DATE, BEFORE_COST_TYPE, BEFORE_AMOUNT, BEFORE_MEMO, CHANGE_ADMIN_ID, CHANGE_REASON, CHANGED_AT, CREATED_BY)
    VALUES (NEXTVAL('SEQ_OTHER_COST_HISTORY'), p_cost_id, '취소', o_date, o_type, o_amount, o_memo, v_admin, p_reason, NOW(), v_admin);
    CALL PR_COST_LOG(v_admin, '취소', p_cost_id, DATE_FORMAT(o_date, '%Y-%m-%d') || ' ' || IFNULL(o_type, '') || ' ' || IFNULL(o_amount, ''), '취소', p_reason);
    SET @g_cost_in_call = 0;
END//

DELIMITER ;


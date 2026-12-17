-- 잘못된 입력 시험 (MySQL, 2026-12-04 고정): 시험마다 트랜잭션 → 문장 차례로 → 첫 오류를 기대와 대조 → ROLLBACK
SET SESSION sql_mode = CONCAT(@@SESSION.sql_mode, ',PIPES_AS_CONCAT');
DROP TABLE IF EXISTS NEG_CASE;
CREATE TABLE NEG_CASE (CASE_NO INT, CASE_ID VARCHAR(20), DESCR VARCHAR(300), EXPECT VARCHAR(100), SEQ INT, STMT MEDIUMTEXT, PRIMARY KEY (CASE_NO, SEQ));
INSERT INTO NEG_CASE VALUES (1, 'N1', '계정구분에 없는 값 (외주)', 'CK_ADM_TYPE', 1, 'INSERT INTO ADMIN (ADMIN_ID, ACCOUNT_TYPE, PASSWORD_HASH, ADMIN_NAME, ADMIN_PHONE, ADMIN_STATUS, LOGIN_FAIL_COUNT, RETIRED_AT) VALUES (''x'', ''외주'', ''h'', ''x'', NULL, ''재직'', 0, NULL)');
INSERT INTO NEG_CASE VALUES (2, 'N2', '사람 계정인데 비밀번호 없음', 'CK_ADM_PASSWORD', 1, 'INSERT INTO ADMIN (ADMIN_ID, ACCOUNT_TYPE, PASSWORD_HASH, ADMIN_NAME, ADMIN_PHONE, ADMIN_STATUS, LOGIN_FAIL_COUNT, RETIRED_AT) VALUES (''x'', ''사람'', NULL, ''x'', NULL, ''재직'', 0, NULL)');
INSERT INTO NEG_CASE VALUES (3, 'N3', '시스템 계정에 비밀번호', 'CK_ADM_PASSWORD', 1, 'INSERT INTO ADMIN (ADMIN_ID, ACCOUNT_TYPE, PASSWORD_HASH, ADMIN_NAME, ADMIN_PHONE, ADMIN_STATUS, LOGIN_FAIL_COUNT, RETIRED_AT) VALUES (''x'', ''시스템'', ''h'', ''x'', NULL, ''재직'', 0, NULL)');
INSERT INTO NEG_CASE VALUES (4, 'N4', '시스템 계정이 휴직', 'CK_ADM_SYSTEM', 1, 'INSERT INTO ADMIN (ADMIN_ID, ACCOUNT_TYPE, PASSWORD_HASH, ADMIN_NAME, ADMIN_PHONE, ADMIN_STATUS, LOGIN_FAIL_COUNT, RETIRED_AT) VALUES (''x'', ''시스템'', NULL, ''x'', NULL, ''휴직'', 0, NULL)');
INSERT INTO NEG_CASE VALUES (5, 'N5', '퇴사로 만들면서 퇴사일시 없음 (새 계정)', 'CK_ADM_RETIRED', 1, 'INSERT INTO ADMIN (ADMIN_ID, ACCOUNT_TYPE, PASSWORD_HASH, ADMIN_NAME, ADMIN_PHONE, ADMIN_STATUS, LOGIN_FAIL_COUNT, RETIRED_AT) VALUES (''x'', ''사람'', ''h'', ''x'', NULL, ''퇴사'', 0, NULL)');
INSERT INTO NEG_CASE VALUES (6, 'N6', '재직인데 퇴사일시 있음', 'CK_ADM_RETIRED', 1, 'INSERT INTO ADMIN (ADMIN_ID, ACCOUNT_TYPE, PASSWORD_HASH, ADMIN_NAME, ADMIN_PHONE, ADMIN_STATUS, LOGIN_FAIL_COUNT, RETIRED_AT) VALUES (''x'', ''사람'', ''h'', ''x'', NULL, ''재직'', 0, NOW())');
INSERT INTO NEG_CASE VALUES (7, 'N7', '휴대폰번호에 글자', 'CK_ADM_PHONE', 1, 'INSERT INTO ADMIN (ADMIN_ID, ACCOUNT_TYPE, PASSWORD_HASH, ADMIN_NAME, ADMIN_PHONE, ADMIN_STATUS, LOGIN_FAIL_COUNT, RETIRED_AT) VALUES (''x'', ''사람'', ''h'', ''x'', ''010-abcd'', ''재직'', 0, NULL)');
INSERT INTO NEG_CASE VALUES (8, 'N8', '관리자상태에 없는 값 (대기)', 'CK_ADM_STATUS', 1, 'UPDATE ADMIN SET ADMIN_STATUS = ''대기'' WHERE ADMIN_ID = ''admin03''');
INSERT INTO NEG_CASE VALUES (9, 'N9', '관리자 삭제 (기록이 가리킴)', '-20206', 1, 'DELETE FROM ADMIN WHERE ADMIN_ID = ''admin03''');
INSERT INTO NEG_CASE VALUES (10, 'N10', '누가 했는지 모르는 상태 변경', '-20202', 1, 'SET @admin_id = NULL, @access_ip = ''10.0.0.9''');
INSERT INTO NEG_CASE VALUES (10, 'N10', '누가 했는지 모르는 상태 변경', '-20202', 2, 'UPDATE ADMIN SET ADMIN_STATUS = ''잠금'' WHERE ADMIN_ID = ''admin03''');
INSERT INTO NEG_CASE VALUES (11, 'N11', '메뉴에 없는 값 (재고)', 'CK_AM_MENU', 1, 'INSERT INTO ADMIN_MENU (ADMIN_ID, MENU, ACCESS_LEVEL) VALUES (''admin03'', ''재고'', ''조회'')');
INSERT INTO NEG_CASE VALUES (12, 'N12', '권한수준에 없는 값 (삭제)', 'CK_AM_LEVEL', 1, 'INSERT INTO ADMIN_MENU (ADMIN_ID, MENU, ACCESS_LEVEL) VALUES (''admin03'', ''배송'', ''삭제'')');
INSERT INTO NEG_CASE VALUES (13, 'N13', '누가 했는지 모르는 권한 부여', '-20202', 1, 'SET @admin_id = NULL, @access_ip = ''10.0.0.9''');
INSERT INTO NEG_CASE VALUES (13, 'N13', '누가 했는지 모르는 권한 부여', '-20202', 2, 'INSERT INTO ADMIN_MENU (ADMIN_ID, MENU, ACCESS_LEVEL) VALUES (''admin03'', ''배송'', ''조회'')');
INSERT INTO NEG_CASE VALUES (14, 'N14', '관리자 메뉴 권한 없는 사람(김배송)이 권한 부여', '-20204', 1, 'SET @admin_id = ''admin01'', @access_ip = ''10.0.0.9''');
INSERT INTO NEG_CASE VALUES (14, 'N14', '관리자 메뉴 권한 없는 사람(김배송)이 권한 부여', '-20204', 2, 'INSERT INTO ADMIN_MENU (ADMIN_ID, MENU, ACCESS_LEVEL) VALUES (''admin03'', ''배송'', ''조회'')');
INSERT INTO NEG_CASE VALUES (15, 'N15', '자기 권한을 스스로 올림 (김배송 주문 조회 → 처리)', '-20204', 1, 'SET @admin_id = ''admin01'', @access_ip = ''10.0.0.9''');
INSERT INTO NEG_CASE VALUES (15, 'N15', '자기 권한을 스스로 올림 (김배송 주문 조회 → 처리)', '-20204', 2, 'UPDATE ADMIN_MENU SET ACCESS_LEVEL = ''처리'' WHERE ADMIN_ID = ''admin01'' AND MENU = ''주문''');
INSERT INTO NEG_CASE VALUES (16, 'N16', '퇴사자에게 권한 부여', '-20203', 1, 'INSERT INTO ADMIN_MENU (ADMIN_ID, MENU, ACCESS_LEVEL) VALUES (''admin99'', ''배송'', ''조회'')');
INSERT INTO NEG_CASE VALUES (17, 'N17', '시스템 계정에 권한 부여', '-20203', 1, 'INSERT INTO ADMIN_MENU (ADMIN_ID, MENU, ACCESS_LEVEL) VALUES (''SYSTEM'', ''배송'', ''조회'')');
INSERT INTO NEG_CASE VALUES (18, 'N18', '같은 메뉴 권한 두 번', 'PK_ADMIN_MENU', 1, 'INSERT INTO ADMIN_MENU (ADMIN_ID, MENU, ACCESS_LEVEL) VALUES (''admin01'', ''배송'', ''조회'')');
INSERT INTO NEG_CASE VALUES (19, 'N19', '퇴사한 사람이 권한 부여 (예전 관리자 계정 도용)', '-20204', 1, 'SET @admin_id = ''admin99'', @access_ip = ''10.0.0.9''');
INSERT INTO NEG_CASE VALUES (19, 'N19', '퇴사한 사람이 권한 부여 (예전 관리자 계정 도용)', '-20204', 2, 'INSERT INTO ADMIN_MENU (ADMIN_ID, MENU, ACCESS_LEVEL) VALUES (''admin03'', ''배송'', ''조회'')');
INSERT INTO NEG_CASE VALUES (20, 'N20', '기록 수정', '-20201', 1, 'UPDATE ADMIN_LOG SET REASON = ''x'' WHERE ADMIN_LOG_ID = 3');
INSERT INTO NEG_CASE VALUES (21, 'N21', '기록 삭제', '-20201', 1, 'DELETE FROM ADMIN_LOG WHERE ADMIN_LOG_ID = 1');
INSERT INTO NEG_CASE VALUES (22, 'N22', '다운로드인데 사유 없음', 'CK_AL_DOWNLOAD', 1, 'INSERT INTO ADMIN_LOG (ADMIN_LOG_ID, ADMIN_ID, LOG_TYPE, MENU, TARGET_ADMIN_ID, ROW_COUNT, REASON, ACCESS_IP, OCCURRED_AT) VALUES (90, ''admin01'', ''다운로드'', ''주문'', NULL, 30, NULL, ''10.0.0.1'', NOW())');
INSERT INTO NEG_CASE VALUES (23, 'N23', '다운로드인데 건수 없음', 'CK_AL_DOWNLOAD', 1, 'INSERT INTO ADMIN_LOG (ADMIN_LOG_ID, ADMIN_ID, LOG_TYPE, MENU, TARGET_ADMIN_ID, ROW_COUNT, REASON, ACCESS_IP, OCCURRED_AT) VALUES (90, ''admin01'', ''다운로드'', ''주문'', NULL, NULL, ''송장'', ''10.0.0.1'', NOW())');
INSERT INTO NEG_CASE VALUES (24, 'N24', '조회인데 메뉴 없음', 'CK_AL_MENU', 1, 'INSERT INTO ADMIN_LOG (ADMIN_LOG_ID, ADMIN_ID, LOG_TYPE, MENU, TARGET_ADMIN_ID, ROW_COUNT, REASON, ACCESS_IP, OCCURRED_AT) VALUES (90, ''admin01'', ''조회'', NULL, NULL, 1, NULL, ''10.0.0.1'', NOW())');
INSERT INTO NEG_CASE VALUES (25, 'N25', '권한변경 기록인데 대상 관리자 없음', 'CK_AL_TARGET', 1, 'INSERT INTO ADMIN_LOG (ADMIN_LOG_ID, ADMIN_ID, LOG_TYPE, MENU, TARGET_ADMIN_ID, ROW_COUNT, REASON, ACCESS_IP, OCCURRED_AT) VALUES (90, ''admin02'', ''권한변경'', ''배송'', NULL, NULL, NULL, ''10.0.0.2'', NOW())');
INSERT INTO NEG_CASE VALUES (26, 'N26', '기록구분에 없는 값 (삭제)', 'CK_AL_TYPE', 1, 'INSERT INTO ADMIN_LOG (ADMIN_LOG_ID, ADMIN_ID, LOG_TYPE, MENU, TARGET_ADMIN_ID, ROW_COUNT, REASON, ACCESS_IP, OCCURRED_AT) VALUES (90, ''admin01'', ''삭제'', ''주문'', NULL, NULL, NULL, ''10.0.0.1'', NOW())');
INSERT INTO NEG_CASE VALUES (27, 'N27', '접속IP 없음', 'ACCESS_IP', 1, 'INSERT INTO ADMIN_LOG (ADMIN_LOG_ID, ADMIN_ID, LOG_TYPE, MENU, TARGET_ADMIN_ID, ROW_COUNT, REASON, ACCESS_IP, OCCURRED_AT) VALUES (90, ''admin01'', ''로그인'', NULL, NULL, NULL, NULL, NULL, NOW())');
INSERT INTO NEG_CASE VALUES (28, 'A1', '권한 부여 → 권한부여 기록 1건 자동', 'OK', 1, 'INSERT INTO ADMIN_MENU (ADMIN_ID, MENU, ACCESS_LEVEL) VALUES (''admin03'', ''통계'', ''조회'')');
INSERT INTO NEG_CASE VALUES (28, 'A1', '권한 부여 → 권한부여 기록 1건 자동', 'OK', 2, 'SELECT COUNT(*) INTO @pv_n FROM ADMIN_LOG WHERE LOG_TYPE = ''권한부여'' AND TARGET_ADMIN_ID = ''admin03'' AND MENU = ''통계'' AND ADMIN_ID = ''admin02''');
INSERT INTO NEG_CASE VALUES (28, 'A1', '권한 부여 → 권한부여 기록 1건 자동', 'OK', 3, 'CALL NEG_ASSERT(NOT IFNULL(@pv_n <> 1, FALSE), ''기록 '' || @pv_n)');
INSERT INTO NEG_CASE VALUES (29, 'A2', '권한 변경 (조회 → 처리) → 이전값·새값 기록', 'OK', 1, 'UPDATE ADMIN_MENU SET ACCESS_LEVEL = ''처리'' WHERE ADMIN_ID = ''admin01'' AND MENU = ''주문''');
INSERT INTO NEG_CASE VALUES (29, 'A2', '권한 변경 (조회 → 처리) → 이전값·새값 기록', 'OK', 2, 'SELECT COUNT(*) INTO @pv_n FROM ADMIN_LOG WHERE LOG_TYPE = ''권한변경'' AND TARGET_ADMIN_ID = ''admin01'' AND OLD_VALUE = ''조회'' AND NEW_VALUE = ''처리''');
INSERT INTO NEG_CASE VALUES (29, 'A2', '권한 변경 (조회 → 처리) → 이전값·새값 기록', 'OK', 3, 'CALL NEG_ASSERT(NOT IFNULL(@pv_n <> 1, FALSE), ''기록 '' || @pv_n)');
INSERT INTO NEG_CASE VALUES (30, 'A3', '퇴사 처리 → 권한 3개 자동 회수 + 퇴사일시 자동 + 상태변경 기록', 'OK', 1, 'UPDATE ADMIN SET ADMIN_STATUS = ''퇴사'' WHERE ADMIN_ID = ''admin01''');
INSERT INTO NEG_CASE VALUES (30, 'A3', '퇴사 처리 → 권한 3개 자동 회수 + 퇴사일시 자동 + 상태변경 기록', 'OK', 2, 'SELECT COUNT(*) INTO @pv_n FROM ADMIN_MENU WHERE ADMIN_ID = ''admin01''');
INSERT INTO NEG_CASE VALUES (30, 'A3', '퇴사 처리 → 권한 3개 자동 회수 + 퇴사일시 자동 + 상태변경 기록', 'OK', 3, 'CALL NEG_ASSERT(NOT IFNULL(@pv_n <> 0, FALSE), ''권한 남음 '' || @pv_n)');
INSERT INTO NEG_CASE VALUES (30, 'A3', '퇴사 처리 → 권한 3개 자동 회수 + 퇴사일시 자동 + 상태변경 기록', 'OK', 4, 'SELECT COUNT(*) INTO @pv_n FROM ADMIN_LOG WHERE LOG_TYPE = ''권한회수'' AND TARGET_ADMIN_ID = ''admin01''');
INSERT INTO NEG_CASE VALUES (30, 'A3', '퇴사 처리 → 권한 3개 자동 회수 + 퇴사일시 자동 + 상태변경 기록', 'OK', 5, 'CALL NEG_ASSERT(NOT IFNULL(@pv_n <> 3, FALSE), ''회수 기록 '' || @pv_n)');
INSERT INTO NEG_CASE VALUES (30, 'A3', '퇴사 처리 → 권한 3개 자동 회수 + 퇴사일시 자동 + 상태변경 기록', 'OK', 6, 'SELECT COUNT(*) INTO @pv_n FROM ADMIN_LOG WHERE LOG_TYPE = ''상태변경'' AND TARGET_ADMIN_ID = ''admin01'' AND NEW_VALUE = ''퇴사''');
INSERT INTO NEG_CASE VALUES (30, 'A3', '퇴사 처리 → 권한 3개 자동 회수 + 퇴사일시 자동 + 상태변경 기록', 'OK', 7, 'CALL NEG_ASSERT(NOT IFNULL(@pv_n <> 1, FALSE), ''상태 기록 '' || @pv_n)');
INSERT INTO NEG_CASE VALUES (30, 'A3', '퇴사 처리 → 권한 3개 자동 회수 + 퇴사일시 자동 + 상태변경 기록', 'OK', 8, 'SELECT RETIRED_AT INTO @pv_r FROM ADMIN WHERE ADMIN_ID = ''admin01''');
INSERT INTO NEG_CASE VALUES (30, 'A3', '퇴사 처리 → 권한 3개 자동 회수 + 퇴사일시 자동 + 상태변경 기록', 'OK', 9, 'CALL NEG_ASSERT(NOT IFNULL(@pv_r IS NULL, FALSE), ''퇴사일시 없음'')');
INSERT INTO NEG_CASE VALUES (31, 'A4', '잠금 (권한은 남지만 다른 영역 처리는 막힘)', 'OK', 1, 'UPDATE ADMIN SET ADMIN_STATUS = ''잠금'', LOGIN_FAIL_COUNT = 5 WHERE ADMIN_ID = ''admin03''');
INSERT INTO NEG_CASE VALUES (32, 'A5', '권한 회수 → 권한회수 기록', 'OK', 1, 'DELETE FROM ADMIN_MENU WHERE ADMIN_ID = ''admin03'' AND MENU = ''주문''');
INSERT INTO NEG_CASE VALUES (32, 'A5', '권한 회수 → 권한회수 기록', 'OK', 2, 'SELECT COUNT(*) INTO @pv_n FROM ADMIN_LOG WHERE LOG_TYPE = ''권한회수'' AND TARGET_ADMIN_ID = ''admin03'' AND OLD_VALUE = ''조회''');
INSERT INTO NEG_CASE VALUES (32, 'A5', '권한 회수 → 권한회수 기록', 'OK', 3, 'CALL NEG_ASSERT(NOT IFNULL(@pv_n <> 1, FALSE), ''기록 '' || @pv_n)');
INSERT INTO NEG_CASE VALUES (33, 'A6', '새 관리자 계정 → 계정생성 기록', 'OK', 1, 'INSERT INTO ADMIN (ADMIN_ID, ACCOUNT_TYPE, PASSWORD_HASH, ADMIN_NAME, ADMIN_PHONE, ADMIN_STATUS, LOGIN_FAIL_COUNT, RETIRED_AT) VALUES (''admin04'', ''사람'', ''h'', ''정신입'', NULL, ''재직'', 0, NULL)');
INSERT INTO NEG_CASE VALUES (33, 'A6', '새 관리자 계정 → 계정생성 기록', 'OK', 2, 'SELECT COUNT(*) INTO @pv_n FROM ADMIN_LOG WHERE LOG_TYPE = ''계정생성'' AND TARGET_ADMIN_ID = ''admin04''');
INSERT INTO NEG_CASE VALUES (33, 'A6', '새 관리자 계정 → 계정생성 기록', 'OK', 3, 'CALL NEG_ASSERT(NOT IFNULL(@pv_n <> 1, FALSE), ''기록 '' || @pv_n)');
INSERT INTO NEG_CASE VALUES (34, 'A7', '개인정보 다운로드 (사유·건수 있음)', 'OK', 1, 'INSERT INTO ADMIN_LOG (ADMIN_LOG_ID, ADMIN_ID, LOG_TYPE, MENU, TARGET_ADMIN_ID, ROW_COUNT, REASON, ACCESS_IP, OCCURRED_AT) VALUES (90, ''admin01'', ''다운로드'', ''주문'', NULL, 30, ''반품 회수 목록'', ''10.0.0.1'', NOW())');
DELIMITER //
-- 확인용 PL/SQL의 RAISE_APPLICATION_ERROR 대신 (flatten): 조건이 거짓이면 오류
DROP PROCEDURE IF EXISTS NEG_ASSERT//
CREATE PROCEDURE NEG_ASSERT(p_ok INT, p_msg VARCHAR(500))
BEGIN
    IF NOT IFNULL(p_ok, 0) THEN SET @neg_msg = CONCAT('-20999 확인 실패: ', IFNULL(p_msg, '(null)')); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @neg_msg; END IF;
END//
DROP PROCEDURE IF EXISTS RUN_NEG//
CREATE PROCEDURE RUN_NEG()
BEGIN
    DECLARE v_case INT DEFAULT 0; DECLARE v_max INT; DECLARE v_id VARCHAR(20); DECLARE v_desc VARCHAR(300); DECLARE v_exp VARCHAR(100);
    DECLARE v_seq INT; DECLARE v_cnt INT; DECLARE v_res VARCHAR(1000); DECLARE v_no INT; DECLARE v_ok CHAR(1);
    SELECT MAX(CASE_NO) INTO v_max FROM NEG_CASE;
    WHILE v_case < v_max DO
        SET v_case = v_case + 1; SET v_res = 'OK'; SET v_no = 0;
        SELECT MAX(CASE_ID), MAX(DESCR), MAX(EXPECT), COUNT(STMT) INTO v_id, v_desc, v_exp, v_cnt FROM NEG_CASE WHERE CASE_NO = v_case;
        SET @load_mode = 0, @delivery_load = 0, @admin_id = 'admin02', @access_ip = '10.0.0.2', @stats_now = NULL;
        IF v_cnt = 0 THEN
            SET v_res = 'SKIP (절차 코드, 손으로 옮길 것)';
        ELSE
            START TRANSACTION;
            SET v_seq = 0;
            stmts: WHILE v_seq < v_cnt DO
                SET v_seq = v_seq + 1;
                SELECT STMT INTO @neg_stmt FROM NEG_CASE WHERE CASE_NO = v_case AND SEQ = v_seq;
                BEGIN
                    DECLARE EXIT HANDLER FOR SQLEXCEPTION
                    BEGIN GET DIAGNOSTICS CONDITION 1 v_no = MYSQL_ERRNO, v_res = MESSAGE_TEXT; END;
                    PREPARE neg_s FROM @neg_stmt; EXECUTE neg_s; DEALLOCATE PREPARE neg_s;
                END;
                IF v_no <> 0 THEN LEAVE stmts; END IF;
            END WHILE;
            ROLLBACK;
        END IF;
        -- 기대: OK면 오류 없어야 / ERR-번호면 그 MySQL 오류 번호 / 나머지는 메시지에 그 글자(제약 이름·-20xxx·칸 이름)
        SET v_ok = CASE WHEN v_cnt = 0 THEN '-'
            WHEN v_exp = 'OK' THEN IF(v_no = 0, 'Y', 'N')
            WHEN v_no = 0 THEN 'N'
            WHEN v_exp = 'ERR-1451' THEN IF(v_no = 1451, 'Y', 'N') WHEN v_exp = 'ERR-1452' THEN IF(v_no = 1452, 'Y', 'N')
            WHEN INSTR(v_exp, '|') > 0 THEN IF(REGEXP_LIKE(v_res, v_exp), 'Y', 'N')   -- 이름 여럿 중 하나 (tools/prompt_cases.pl)
            WHEN v_exp LIKE 'PK\_%' THEN IF(v_no = 1062 AND INSTR(v_res, '.PRIMARY') > 0, 'Y', 'N')
            WHEN v_exp = 'ERR-1062' THEN IF(v_no = 1062, 'Y', 'N') WHEN v_exp = 'ERR-1048' THEN IF(v_no IN (1048, 1364), 'Y', 'N')
            WHEN v_exp = 'ERR-3819' THEN IF(v_no = 3819, 'Y', 'N') WHEN v_exp = 'ERR-1406' THEN IF(v_no = 1406, 'Y', 'N')
            WHEN v_exp = 'ERR-1054' THEN IF(v_no = 1054, 'Y', 'N')
            WHEN v_exp = 'ERR-1048' THEN IF(v_no = 1048, 'Y', 'N')
            WHEN v_exp LIKE 'ORA-%' THEN 'N'
            WHEN INSTR(v_res, v_exp) > 0 THEN 'Y' ELSE 'N' END;
        SELECT CONCAT('RES|', v_id, '|', v_desc, '|', v_exp, '|', IFNULL(REPLACE(v_res, '\n', ' '), '?'), '|', v_ok);
    END WHILE;
    SET @load_mode = 0, @delivery_load = 0;
END//
DELIMITER ;
CALL RUN_NEG();

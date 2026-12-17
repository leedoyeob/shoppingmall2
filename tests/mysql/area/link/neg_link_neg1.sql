-- 잘못된 입력 시험 (MySQL, 2026-12-04 고정): 시험마다 트랜잭션 → 문장 차례로 → 첫 오류를 기대와 대조 → ROLLBACK
SET SESSION sql_mode = CONCAT(@@SESSION.sql_mode, ',PIPES_AS_CONCAT');
DROP TABLE IF EXISTS NEG_CASE;
CREATE TABLE NEG_CASE (CASE_NO INT, CASE_ID VARCHAR(20), DESCR VARCHAR(300), EXPECT VARCHAR(100), SEQ INT, STMT MEDIUMTEXT, PRIMARY KEY (CASE_NO, SEQ));
INSERT INTO NEG_CASE VALUES (1, 'T1', '주문 4 결제에 주문 1의 클레임으로 배송비 결제 → -20005', '-20005', 1, 'INSERT INTO PAYMENT_DETAIL (PAYMENT_DETAIL_ID, IDEMPOTENCY_KEY, PAYMENT_ID, PAY_PURPOSE, CLAIM_ID, PAY_METHOD, PG_PROVIDER, PAY_AMOUNT) VALUES (91, ''T-91'', 4, ''반품배송비'', 1, ''카드'', ''토스페이먼츠'', 3000)');
INSERT INTO NEG_CASE VALUES (2, 'T2', '다 낸 주문 4(42,000)에 주문결제 1,000 더 → 과결제 -20001 (실제 ORDERS.FINAL_AMOUNT 기준)', '-20001', 1, 'SET @load_mode = 1');
INSERT INTO NEG_CASE VALUES (2, 'T2', '다 낸 주문 4(42,000)에 주문결제 1,000 더 → 과결제 -20001 (실제 ORDERS.FINAL_AMOUNT 기준)', '-20001', 2, 'INSERT INTO PAYMENT_DETAIL (PAYMENT_DETAIL_ID, IDEMPOTENCY_KEY, PAYMENT_ID, PAY_METHOD, PG_PROVIDER, PAY_AMOUNT, CREATED_AT) VALUES (92, ''T-92'', 4, ''카드'', ''토스페이먼츠'', 1000, ''2026-11-27 12:00'')');
INSERT INTO NEG_CASE VALUES (2, 'T2', '다 낸 주문 4(42,000)에 주문결제 1,000 더 → 과결제 -20001 (실제 ORDERS.FINAL_AMOUNT 기준)', '-20001', 3, 'SET @load_mode = 0');
INSERT INTO NEG_CASE VALUES (3, 'T3', '주문 1 계좌이체(20,000 중 14,000 환불됨)에 6,001 더 환불 → 과취소 -20002', '-20002', 1, 'INSERT INTO PAYMENT_CANCEL (PAYMENT_CANCEL_ID, CANCEL_REQUEST_KEY, CLAIM_ID, PAYMENT_DETAIL_ID, CANCEL_METHOD, CANCEL_AMOUNT) VALUES (91, ''T-CK91'', 1, 2, ''PG취소'', 6001)');
INSERT INTO NEG_CASE VALUES (4, 'T4', '없는 주문번호로 결제 → FK_PAYMENT_ORDER', 'FK_PAYMENT_ORDER', 1, 'INSERT INTO PAYMENT (PAYMENT_ID, ORDER_NO) VALUES (91, ''20991231-999999'')');
INSERT INTO NEG_CASE VALUES (5, 'T5', '결제가 있는 주문 삭제 → FK로 막힘', '', 1, 'DELETE FROM ORDERS WHERE ORDER_NO = ''20261127-000004''');
INSERT INTO NEG_CASE VALUES (6, 'T6', '결제취소가 걸린 클레임 삭제 → FK로 막힘', '', 1, 'DELETE FROM CLAIM WHERE CLAIM_ID = 1');
INSERT INTO NEG_CASE VALUES (7, 'T7', '(허용) 주문 5 남은 가상계좌 20,000 입금 → 승인, 결제완료 + 주문 상품준비중 (같은 트랜잭션)', 'OK', 1, 'UPDATE PAYMENT_DETAIL SET APPROVAL_STATUS = ''승인'', APPROVED_AT = ''2026-11-29 12:00'', DEPOSITED_AMOUNT = 20000 WHERE PAYMENT_DETAIL_ID = 7');
INSERT INTO NEG_CASE VALUES (7, 'T7', '(허용) 주문 5 남은 가상계좌 20,000 입금 → 승인, 결제완료 + 주문 상품준비중 (같은 트랜잭션)', 'OK', 2, 'UPDATE PAYMENT SET PAY_STATUS = ''결제완료'', PAID_AT = ''2026-11-29 12:00'' WHERE PAYMENT_ID = 5');
INSERT INTO NEG_CASE VALUES (7, 'T7', '(허용) 주문 5 남은 가상계좌 20,000 입금 → 승인, 결제완료 + 주문 상품준비중 (같은 트랜잭션)', 'OK', 3, 'UPDATE ORDERS SET ORDER_STATUS = ''상품준비중'' WHERE ORDER_NO = ''20261127-000005''');
INSERT INTO NEG_CASE VALUES (7, 'T7', '(허용) 주문 5 남은 가상계좌 20,000 입금 → 승인, 결제완료 + 주문 상품준비중 (같은 트랜잭션)', 'OK', 4, 'SELECT O.ORDER_STATUS, P.PAY_STATUS FROM ORDERS O JOIN PAYMENT P ON P.ORDER_NO = O.ORDER_NO WHERE O.ORDER_NO = ''20261127-000005''');
INSERT INTO NEG_CASE VALUES (8, 'T8', '주문상태에 예전 값 ''결제완료'' → CK_ORDERS_STATUS', 'CK_ORDERS_STATUS', 1, 'UPDATE PAYMENT_DETAIL SET APPROVAL_STATUS = ''승인'', APPROVED_AT = ''2026-11-29 12:00'', DEPOSITED_AMOUNT = 20000 WHERE PAYMENT_DETAIL_ID = 7');
INSERT INTO NEG_CASE VALUES (8, 'T8', '주문상태에 예전 값 ''결제완료'' → CK_ORDERS_STATUS', 'CK_ORDERS_STATUS', 2, 'UPDATE PAYMENT SET PAY_STATUS = ''결제완료'', PAID_AT = ''2026-11-29 12:00'' WHERE PAYMENT_ID = 5');
INSERT INTO NEG_CASE VALUES (8, 'T8', '주문상태에 예전 값 ''결제완료'' → CK_ORDERS_STATUS', 'CK_ORDERS_STATUS', 3, 'UPDATE ORDERS SET ORDER_STATUS = ''상품준비중'' WHERE ORDER_NO = ''20261127-000005''');
INSERT INTO NEG_CASE VALUES (8, 'T8', '주문상태에 예전 값 ''결제완료'' → CK_ORDERS_STATUS', 'CK_ORDERS_STATUS', 4, 'SELECT O.ORDER_STATUS, P.PAY_STATUS FROM ORDERS O JOIN PAYMENT P ON P.ORDER_NO = O.ORDER_NO WHERE O.ORDER_NO = ''20261127-000005''');
INSERT INTO NEG_CASE VALUES (8, 'T8', '주문상태에 예전 값 ''결제완료'' → CK_ORDERS_STATUS', 'CK_ORDERS_STATUS', 5, 'UPDATE ORDERS SET ORDER_STATUS = ''결제완료'' WHERE ORDER_NO = ''20261127-000005''');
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
        SET @load_mode = 0, @delivery_load = 0, @admin_id = '', @access_ip = '', @stats_now = NULL;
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

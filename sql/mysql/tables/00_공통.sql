-- 공통 (여러 표가 함께 쓰는 것): 시퀀스 표·NEXTVAL, 프로시저·함수, 통계 요약 표·뷰·새로 고침 EVENT
-- 표 파일을 모두 실행한 뒤 실행. 내용은 sql/mysql/00_base·03_auto·03b_manual·04_stats_*·06_ref_data에서 트리거를 뺀 부분

-- ── sql/mysql/00_base.sql
SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs;
-- MySQL 공통 바탕: 번호 발급(시퀀스 표·NEXTVAL)·공통 함수
--   시퀀스 → SEQUENCES 표 + NEXTVAL('이름') 함수 (LAST_INSERT_ID 방식이라 동시에 불러도 번호가 겹치지 않음)
--   상태는 세션 변수: @load_mode(이관 모드), @admin_id·@access_ip(지금 관리자), @g_*(트리거끼리 주고받는 표시)
CREATE TABLE IF NOT EXISTS SEQUENCES (
    SEQ_NAME  VARCHAR(50) NOT NULL COMMENT '시퀀스 이름 (SEQ_…)',
    LAST_NO   BIGINT      NOT NULL COMMENT '마지막으로 준 번호',
    PRIMARY KEY (SEQ_NAME)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_as_cs COMMENT='번호 발급 (시퀀스)';
INSERT IGNORE INTO SEQUENCES VALUES ('SEQ_ADMIN_LOG', 999), ('SEQ_SHIPMENT_HISTORY', 999), ('SEQ_SHIPPING_SURCHARGE', 999), ('SEQ_MEMBER_HISTORY', 99999),
    ('SEQ_COUPON_HISTORY', 99999), ('SEQ_OTHER_COST', 0), ('SEQ_OTHER_COST_HISTORY', 0), ('SEQ_STATS_REFRESH_LOG', 0), ('SEQ_ORDER_HISTORY', 999),
    ('SEQ_ORDER_NO', 0);   -- 주문번호 YYYYMMDD-NNNNNN 의 뒷자리 (앱 OrderMapper.nextOrderNo, 2026-12-03)
DELIMITER //
DROP FUNCTION IF EXISTS NEXTVAL//
CREATE FUNCTION NEXTVAL(p_name VARCHAR(50)) RETURNS BIGINT MODIFIES SQL DATA
BEGIN
    UPDATE SEQUENCES SET LAST_NO = LAST_INSERT_ID(LAST_NO + 1) WHERE SEQ_NAME = p_name;
    IF ROW_COUNT() = 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'NEXTVAL 없는 시퀀스';
    END IF;
    RETURN LAST_INSERT_ID();
END//
DELIMITER ;

-- FN_NVL2(x, a, b): x가 NULL이 아니면 a, NULL이면 b
DELIMITER //
DROP FUNCTION IF EXISTS FN_NVL2//
CREATE FUNCTION FN_NVL2(x VARCHAR(4000), a VARCHAR(4000), b VARCHAR(4000)) RETURNS VARCHAR(4000) DETERMINISTIC NO SQL
BEGIN RETURN IF(x IS NOT NULL, a, b); END//
DELIMITER ;

-- ── sql/mysql/03_auto.sql
-- MySQL 원본 (직접 고치는 파일). 트리거·프로시저는 PIPES_AS_CONCAT 모드로 만듦 (|| = 문자열 잇기)
SET SESSION sql_mode = CONCAT(@@SESSION.sql_mode, ',PIPES_AS_CONCAT');
DELIMITER //



-- ── 관리자 규칙
DROP PROCEDURE IF EXISTS PR_ADMIN_LOG//
CREATE PROCEDURE PR_ADMIN_LOG(IN p_type VARCHAR(4000), IN p_menu VARCHAR(4000), IN p_target VARCHAR(4000), IN p_old VARCHAR(4000), IN p_new VARCHAR(4000))
main: BEGIN
    
    
    -- 이유: 프로그램이 같은 연결에 @admin_reason을 두면 같이 남김 (2026-12-17 관리자 계정 화면: 퇴사·휴직 이유)
    INSERT INTO ADMIN_LOG (ADMIN_LOG_ID, ADMIN_ID, LOG_TYPE, MENU, TARGET_ADMIN_ID, OLD_VALUE, NEW_VALUE, REASON, ACCESS_IP, OCCURRED_AT, CREATED_BY)
    VALUES (NEXTVAL('SEQ_ADMIN_LOG'), @admin_id, p_type, p_menu, p_target, p_old, p_new, @admin_reason, IFNULL(@access_ip, '-'), NOW(), @admin_id);

END//

















-- ── 회원 규칙
DROP FUNCTION IF EXISTS FN_MEMBER_DORMANT//
CREATE FUNCTION FN_MEMBER_DORMANT(p_now DATETIME) RETURNS DECIMAL(20,4) READS SQL DATA
main: BEGIN
    DECLARE n DECIMAL(20,4);
    
    UPDATE MEMBER SET MEMBER_STATUS = '휴면', DORMANT_AT = p_now, UPDATED_BY = 'SYSTEM', UPDATED_AT = p_now
     WHERE MEMBER_STATUS = '정상' AND IFNULL(LAST_LOGIN_AT, JOINED_AT) <= DATE_ADD(p_now, INTERVAL (-6) MONTH);
    SET n = ROW_COUNT();
    RETURN n;

END//

-- ── 회원 규칙
DROP PROCEDURE IF EXISTS PR_MEMBER_DORMANT//
CREATE PROCEDURE PR_MEMBER_DORMANT(IN p_now DATETIME)
main: BEGIN
    DECLARE n DECIMAL(20,4);
     SET n = FN_MEMBER_DORMANT(p_now); 
END//






















































































-- ── 주문·결제 규칙
DROP FUNCTION IF EXISTS FN_CHANGED//
CREATE FUNCTION FN_CHANGED(P_A VARCHAR(4000), P_B VARCHAR(4000)) RETURNS DECIMAL(20,4) READS SQL DATA
main: BEGIN
    
    
    IF (P_A IS NULL AND P_B IS NULL) OR P_A = P_B THEN RETURN 0; END IF;
    RETURN 1;

END//

-- ── 주문·결제 규칙
DROP PROCEDURE IF EXISTS PR_CHECK_INST//
CREATE PROCEDURE PR_CHECK_INST(IN P_CODE VARCHAR(4000), IN P_TYPE VARCHAR(4000), IN P_WHERE VARCHAR(4000))
main: BEGIN
    DECLARE V_TYPE VARCHAR(20);
    DECLARE V_USE CHAR(1);
    DECLARE EXIT HANDLER FOR NOT FOUND BEGIN  END;
    
    IF P_CODE IS NULL THEN LEAVE main; END IF;
    SELECT INSTITUTION_TYPE, USE_YN INTO V_TYPE, V_USE FROM FINANCIAL_INSTITUTION WHERE INSTITUTION_CODE = P_CODE;
    IF V_TYPE <> P_TYPE THEN
        SET @err_msg = IFNULL(SUBSTRING('-20022 ' || (IFNULL(P_WHERE, '') || '에는 ' || IFNULL(P_TYPE, '') || ' 코드만 (' || IFNULL(P_CODE, '') || '는 ' || IFNULL(V_TYPE, '') || ')'), 1, 128), '-20022 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    IF V_USE <> 'Y' THEN
        SET @err_msg = IFNULL(SUBSTRING('-20022 ' || (IFNULL(P_WHERE, '') || ': 사용하지 않는 금융기관 (' || IFNULL(P_CODE, '') || ')'), 1, 128), '-20022 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
END//








-- TRG_PC_GUARD: 손으로 옮김 (03b_manual.sql)

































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









-- TRG_DP_ROW: 손으로 옮김 (03b_manual.sql)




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



-- TRG_SHIP_SURCHARGE: 손으로 옮김 (03b_manual.sql)

-- FN_PURGE_COURIER: 손으로 옮김 (03b_manual.sql)

-- ── 배송 규칙
DROP PROCEDURE IF EXISTS PR_PURGE_COURIER//
CREATE PROCEDURE PR_PURGE_COURIER(IN p_days DECIMAL(20,4))
main: BEGIN
    DECLARE v DECIMAL(20,4);
    
    SET v = FN_PURGE_COURIER(p_days);

END//




-- ── 알림 규칙
DROP PROCEDURE IF EXISTS PR_PURGE_NOTIFICATION//
CREATE PROCEDURE PR_PURGE_NOTIFICATION(IN p_months DECIMAL(20,4), IN p_now DATETIME)
main: BEGIN
    
    
    UPDATE NOTIFICATION
       SET RECEIVER_PHONE = FN_NVL2(RECEIVER_PHONE, '(파기)', NULL), RECEIVER_EMAIL = FN_NVL2(RECEIVER_EMAIL, '(파기)', NULL),
           SENT_TITLE = FN_NVL2(SENT_TITLE, '(파기)', NULL), SENT_BODY = '(파기)', UPDATED_BY = 'SYSTEM', UPDATED_AT = p_now
     WHERE ORDER_NO IS NULL AND SEND_STATUS IN ('성공', '실패') AND REQUESTED_AT < DATE_ADD(p_now, INTERVAL (-p_months) MONTH) AND SENT_BODY <> '(파기)';

END//



-- ── 통계 규칙
DROP FUNCTION IF EXISTS FN_ADMIN_HAS_MENU//
CREATE FUNCTION FN_ADMIN_HAS_MENU(p_admin VARCHAR(4000), p_menu VARCHAR(4000), p_level VARCHAR(4000)) RETURNS VARCHAR(4000) READS SQL DATA
main: BEGIN
    DECLARE v_cnt DECIMAL(20,4);
    
    SELECT COUNT(*) INTO v_cnt
      FROM ADMIN A JOIN ADMIN_MENU M ON M.ADMIN_ID = A.ADMIN_ID
     WHERE A.ADMIN_ID = p_admin AND A.ACCOUNT_TYPE = '사람' AND A.ADMIN_STATUS = '재직'
       AND M.MENU = p_menu AND (M.ACCESS_LEVEL = '처리' OR p_level = '조회');
    RETURN CASE WHEN v_cnt > 0 THEN 'Y' ELSE 'N' END;

END//







-- ── 영역 사이 규칙
DROP PROCEDURE IF EXISTS PR_CHECK_COUPON_USE//
CREATE PROCEDURE PR_CHECK_COUPON_USE(IN p_coupon DECIMAL(20,4), IN p_order VARCHAR(4000), IN p_code DECIMAL(20,4))
main: BEGIN
    DECLARE c__COUPON_ID BIGINT;
    DECLARE c__EXPIRES_AT DATETIME;
    DECLARE c__HOLD_STATUS VARCHAR(10);
    DECLARE c__ISSUED_AT DATETIME;
    DECLARE c__MEMBER_ID BIGINT;
    DECLARE c__RESERVED_ORDER_NO VARCHAR(20);
    DECLARE cp__MIN_ORDER_AMOUNT BIGINT;
    DECLARE cp__TARGET_CATEGORY_ID BIGINT;
    DECLARE cp__TARGET_PRODUCT_ID BIGINT;
    DECLARE cp__TARGET_TYPE VARCHAR(10);
    DECLARE cp__VALID_FROM DATETIME;
    DECLARE cp__VALID_TO DATETIME;
    DECLARE v_member DECIMAL(20,4);
    DECLARE v_amount DECIMAL(20,4);
    DECLARE v_ordered DATETIME;
    DECLARE v_status VARCHAR(30);
    DECLARE v_uses DECIMAL(20,4);
    DECLARE v_product DECIMAL(20,4);
    DECLARE v_cat DECIMAL(20,4);
    DECLARE v_parent DECIMAL(20,4);
    
    SELECT COUPON_ID, EXPIRES_AT, HOLD_STATUS, ISSUED_AT, MEMBER_ID, RESERVED_ORDER_NO INTO c__COUPON_ID, c__EXPIRES_AT, c__HOLD_STATUS, c__ISSUED_AT, c__MEMBER_ID, c__RESERVED_ORDER_NO FROM MEMBER_COUPON WHERE MEMBER_COUPON_ID = p_coupon FOR UPDATE;
    SELECT MIN_ORDER_AMOUNT, TARGET_CATEGORY_ID, TARGET_PRODUCT_ID, TARGET_TYPE, VALID_FROM, VALID_TO INTO cp__MIN_ORDER_AMOUNT, cp__TARGET_CATEGORY_ID, cp__TARGET_PRODUCT_ID, cp__TARGET_TYPE, cp__VALID_FROM, cp__VALID_TO FROM COUPON WHERE COUPON_ID = c__COUPON_ID;
    SELECT MEMBER_ID, PRODUCT_AMOUNT, ORDERED_AT, ORDER_STATUS INTO v_member, v_amount, v_ordered, v_status FROM ORDERS WHERE ORDER_NO = p_order;
    IF v_status = '주문취소' THEN LEAVE main; END IF;   
    IF v_member IS NULL OR v_member <> c__MEMBER_ID THEN
        SET @err_msg = IFNULL(SUBSTRING('-20502 ' || ('PR_CHECK_COUPON_USE 주문 회원의 쿠폰이 아님 (비회원은 쿠폰 못 씀)'), 1, 128), '-20502 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    
    IF NOT (c__HOLD_STATUS IN ('사용가능', '사용완료') OR (c__HOLD_STATUS = '예약중' AND c__RESERVED_ORDER_NO = p_order)) THEN
        SET @err_msg = IFNULL(SUBSTRING('-20503 ' || ('PR_CHECK_COUPON_USE 만료·회수됐거나 다른 주문에 예약된 쿠폰'), 1, 128), '-20503 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    IF v_ordered > c__EXPIRES_AT OR v_ordered < c__ISSUED_AT OR (cp__VALID_FROM IS NOT NULL AND v_ordered < cp__VALID_FROM) OR (cp__VALID_TO IS NOT NULL AND v_ordered > cp__VALID_TO) THEN
        SET @err_msg = IFNULL(SUBSTRING('-20504 ' || ('PR_CHECK_COUPON_USE 주문 시각이 쿠폰 사용 기간 밖'), 1, 128), '-20504 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    IF v_amount < cp__MIN_ORDER_AMOUNT THEN
        SET @err_msg = IFNULL(SUBSTRING('-20505 ' || ('PR_CHECK_COUPON_USE 최소주문금액 미달'), 1, 128), '-20505 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    
    SELECT (SELECT COUNT(*) FROM ORDERS o WHERE o.ORDER_COUPON_ID = p_coupon AND o.ORDER_STATUS <> '주문취소')
         + (SELECT COUNT(*) FROM ORDER_DETAIL d JOIN ORDERS o ON o.ORDER_NO = d.ORDER_NO
             WHERE d.MEMBER_COUPON_ID = p_coupon AND o.ORDER_STATUS <> '주문취소' AND IFNULL(d.ITEM_STATUS, '-') <> '취소')
      INTO v_uses FROM DUAL;
    IF v_uses > 1 THEN SET @err_msg = IFNULL(SUBSTRING('-20506 ' || ('PR_CHECK_COUPON_USE 이미 다른 주문·상품 줄에 쓴 쿠폰'), 1, 128), '-20506 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg; END IF;
    
    IF p_code IS NOT NULL AND cp__TARGET_TYPE <> '전체' THEN
        SELECT d.PRODUCT_ID, p.CATEGORY_ID, c2.PARENT_CATEGORY_ID INTO v_product, v_cat, v_parent
          FROM ORDER_DETAIL d JOIN PRODUCT p ON p.PRODUCT_ID = d.PRODUCT_ID JOIN CATEGORY c2 ON c2.CATEGORY_ID = p.CATEGORY_ID
         WHERE d.ORDER_NO = p_order AND d.ORDER_CODE = p_code;
        IF (cp__TARGET_TYPE = '상품' AND cp__TARGET_PRODUCT_ID <> v_product)
           OR (cp__TARGET_TYPE = '카테고리' AND cp__TARGET_CATEGORY_ID NOT IN (v_cat, IFNULL(v_parent, -1))) THEN
            SET @err_msg = IFNULL(SUBSTRING('-20507 ' || ('PR_CHECK_COUPON_USE 쿠폰 적용 대상(상품·카테고리)이 아닌 상품 줄'), 1, 128), '-20507 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
    END IF;

END//



-- ── 영역 사이 규칙
DROP PROCEDURE IF EXISTS PR_CHECK_ACTIVE_ADMIN//
CREATE PROCEDURE PR_CHECK_ACTIVE_ADMIN(IN p_admin VARCHAR(4000), IN p_where VARCHAR(4000))
main: BEGIN
    DECLARE v_cnt DECIMAL(20,4);
    
    IF p_admin IS NULL THEN LEAVE main; END IF;
    SELECT COUNT(*) INTO v_cnt FROM ADMIN WHERE ADMIN_ID = p_admin AND ADMIN_STATUS = '재직' AND ACCOUNT_TYPE = '사람';
    IF v_cnt = 0 THEN SET @err_msg = IFNULL(SUBSTRING('-20510 ' || (IFNULL(p_where, '') || ': 재직 중인 사람 관리자만'), 1, 128), '-20510 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg; END IF;

END//









-- ── 영역 사이 규칙
DROP PROCEDURE IF EXISTS PR_SYNC_ORDER_STATUS//
CREATE PROCEDURE PR_SYNC_ORDER_STATUS(IN p_order VARCHAR(4000))
main: BEGIN
    DECLARE v_old VARCHAR(30);
    DECLARE v_new VARCHAR(30);
    DECLARE v_lines DECIMAL(20,4);
    DECLARE v_shipped DECIMAL(20,4);
    DECLARE v_done DECIMAL(20,4);
    DECLARE v_at DATETIME;
    
    SELECT ORDER_STATUS INTO v_old FROM ORDERS WHERE ORDER_NO = p_order FOR UPDATE;
    IF v_old NOT IN ('상품준비중', '배송중') THEN LEAVE main; END IF;
    SELECT COUNT(*), SUM(CASE WHEN SHIPPED > 0 THEN 1 ELSE 0 END), SUM(CASE WHEN DONE >= NEED THEN 1 ELSE 0 END), MAX(LAST_AT)
      INTO v_lines, v_shipped, v_done, v_at
      FROM (SELECT D.ORDER_CODE, D.QUANTITY - D.CANCELED_QTY NEED,
                   IFNULL(SUM(CASE WHEN S.SHIPMENT_STATUS IN ('배송중', '배송완료') THEN I.QUANTITY END), 0) SHIPPED,
                   IFNULL(SUM(CASE WHEN S.SHIPMENT_STATUS = '배송완료' THEN I.QUANTITY END), 0) DONE,
                   MAX(IFNULL(S.DELIVERED_AT, S.SHIPPED_AT)) LAST_AT
              FROM ORDER_DETAIL D
              LEFT JOIN DISPATCH_ITEM I ON I.ORDER_NO = D.ORDER_NO AND I.ORDER_CODE = D.ORDER_CODE
              LEFT JOIN DISPATCH S ON S.DISPATCH_ID = I.DISPATCH_ID AND S.SHIPMENT_TYPE IN ('출고', '재발송')
             WHERE D.ORDER_NO = p_order AND D.QUANTITY - D.CANCELED_QTY > 0
             GROUP BY D.ORDER_CODE, D.QUANTITY - D.CANCELED_QTY) AS dt1;
    IF v_lines = 0 THEN LEAVE main; END IF;
    SET v_new = CASE WHEN v_done = v_lines THEN '배송완료' WHEN v_shipped > 0 THEN '배송중' ELSE '상품준비중' END;
    IF v_new = v_old THEN LEAVE main; END IF;
    
    IF (IFNULL(@delivery_load, 0) = 0) OR v_at IS NULL THEN SET v_at = NOW(); END IF;
    UPDATE ORDERS SET ORDER_STATUS = v_new, STATUS_CHANGED_AT = v_at WHERE ORDER_NO = p_order;
    INSERT INTO ORDER_HISTORY (ORDER_HISTORY_ID, ORDER_NO, HISTORY_TYPE, BEFORE_VALUE, AFTER_VALUE, ACTOR, REASON, OCCURRED_AT)
    VALUES (NEXTVAL('SEQ_ORDER_HISTORY'), p_order, '주문상태', v_old, v_new, '시스템', '발송 상태에 따라 자동 (PR_SYNC_ORDER_STATUS)', v_at);

END//






















-- ── 영역 사이 규칙
DROP FUNCTION IF EXISTS FN_GUEST_ORDER_ACCESS//
CREATE FUNCTION FN_GUEST_ORDER_ACCESS(p_order VARCHAR(4000), p_auth_id DECIMAL(20,4)) RETURNS VARCHAR(4000) READS SQL DATA
main: BEGIN
    DECLARE v_n DECIMAL(20,4);
    
    SELECT COUNT(*) INTO v_n FROM ORDERS O JOIN GUEST_PHONE_AUTH A ON A.GUEST_ID = O.GUEST_ID
     WHERE O.ORDER_NO = p_order AND A.GUEST_PHONE_AUTH_ID = p_auth_id
       AND A.AUTH_PURPOSE = '주문조회' AND A.SUCCESS_YN = 'Y' AND NOW() <= A.EXPIRES_AT;
    RETURN CASE WHEN v_n > 0 THEN 'Y' ELSE 'N' END;

END//








DELIMITER ;

-- ── sql/mysql/03b_manual.sql
SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs;
-- 손으로 쓴 트리거·프로시저 (여러 행을 함께 보는 규칙은 행 단위 트리거에서 같은 표를 다시 읽어 검사, 상태는 세션 변수로)
--   sql/mysql/03_auto.sql 다음에 실행되어 같은 이름이 있으면 이 파일 것이 남음
SET SESSION sql_mode = CONCAT(@@SESSION.sql_mode, ',PIPES_AS_CONCAT');
DELIMITER //

DROP PROCEDURE IF EXISTS PR_PUSE_CHECK//
CREATE PROCEDURE PR_PUSE_CHECK(p_use BIGINT, p_src BIGINT)
BEGIN
    DECLARE v_type, v_type2 VARCHAR(20); DECLARE v_mem, v_mem2 BIGINT; DECLARE v_amt, v_sum DECIMAL(20,4);
    SELECT POINT_TYPE, MEMBER_ID, -POINT_AMOUNT INTO v_type, v_mem, v_amt FROM POINT_HISTORY WHERE POINT_HISTORY_ID = p_use;
    SELECT POINT_TYPE, MEMBER_ID INTO v_type2, v_mem2 FROM POINT_HISTORY WHERE POINT_HISTORY_ID = p_src;
    IF v_type NOT IN ('사용', '소멸') OR v_type2 NOT IN ('적립', '복원') OR v_mem <> v_mem2 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = '-20301 TRG_PUSE_RULES 사용 건은 사용·소멸, 차감 대상은 적립·복원, 둘은 같은 회원이어야 함';
    END IF;
    SELECT IFNULL(SUM(DEDUCT_AMOUNT), 0) INTO v_sum FROM POINT_USE_DETAIL WHERE USE_POINT_HISTORY_ID = p_use;
    IF v_sum > v_amt THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = '-20302 TRG_PUSE_RULES 차감 합계가 사용 금액을 넘음'; END IF;
    SELECT POINT_AMOUNT INTO v_amt FROM POINT_HISTORY WHERE POINT_HISTORY_ID = p_src;
    SELECT IFNULL(SUM(DEDUCT_AMOUNT), 0) INTO v_sum FROM POINT_USE_DETAIL WHERE SOURCE_POINT_HISTORY_ID = p_src;
    IF v_sum > v_amt THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = '-20302 TRG_PUSE_RULES 한 적립 건에서 적립 금액보다 많이 뺌'; END IF;
END//



-- ── 회원: 보유쿠폰 상태 (-20308 허용 안 되는 변경), 바뀌면 쿠폰이력 자동
DROP FUNCTION IF EXISTS FN_MCOUPON_HTYPE//
CREATE FUNCTION FN_MCOUPON_HTYPE(o VARCHAR(20), n VARCHAR(20), p_expires DATETIME) RETURNS VARCHAR(20) NOT DETERMINISTIC NO SQL
BEGIN
    RETURN CASE WHEN o IS NULL THEN '발급'
        WHEN o = '사용가능' AND n = '예약중' THEN '예약' WHEN o = '예약중' AND n = '사용가능' THEN '예약해제'
        WHEN o = '예약중' AND n = '사용완료' THEN '사용' WHEN o = '사용완료' AND n = '사용가능' AND p_expires >= NOW() THEN '사용취소'
        WHEN o IN ('사용가능', '예약중', '사용완료') AND n = '만료' THEN '만료' WHEN o = '사용가능' AND n = '회수' THEN '회수' END;
END//
DROP PROCEDURE IF EXISTS PR_MCOUPON_HIST//
CREATE PROCEDURE PR_MCOUPON_HIST(p_id BIGINT, o VARCHAR(20), n VARCHAR(20), p_expires DATETIME, p_order VARCHAR(20))
BEGIN
    DECLARE v_type VARCHAR(20) DEFAULT FN_MCOUPON_HTYPE(o, n, p_expires); DECLARE v_admin VARCHAR(50) DEFAULT @admin_id;
    DECLARE v_hadmin VARCHAR(50); DECLARE v_order VARCHAR(20) DEFAULT p_order; DECLARE v_actor VARCHAR(20);
    DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN GET DIAGNOSTICS CONDITION 1 @err_text = MESSAGE_TEXT; SET @g_coupon_hist_auto = 0; SET @err_text = SUBSTRING(@err_text, 1, 128); RESIGNAL SET MESSAGE_TEXT = @err_text; END;
    IF v_admin IS NOT NULL AND v_admin <> 'SYSTEM' THEN SET v_hadmin = v_admin; END IF;
    SET v_type = IFNULL(v_type, CASE WHEN o IS NULL THEN '발급' WHEN n = '사용완료' THEN '사용' WHEN n = '만료' THEN '만료' WHEN n = '회수' THEN '회수' ELSE '예약해제' END);
    IF v_order IS NULL AND v_type IN ('사용', '사용취소') THEN
        SELECT MAX(ORDER_NO) INTO v_order FROM (SELECT ORDER_NO FROM ORDERS WHERE ORDER_COUPON_ID = p_id
            UNION ALL SELECT ORDER_NO FROM ORDER_DETAIL WHERE MEMBER_COUPON_ID = p_id) dt;
    END IF;
    SET v_actor = CASE WHEN v_hadmin IS NOT NULL THEN '관리자' WHEN FN_MCOUPON_HTYPE(o, n, p_expires) = '예약' THEN '회원' ELSE '시스템' END;
    SET @g_coupon_hist_auto = 1;
    INSERT INTO COUPON_HISTORY (COUPON_HISTORY_ID, MEMBER_COUPON_ID, ORDER_NO, HISTORY_TYPE, BEFORE_STATUS, AFTER_STATUS, ACTOR_TYPE, ADMIN_ID, OCCURRED_AT, CREATED_BY)
    VALUES (NEXTVAL('SEQ_COUPON_HISTORY'), p_id, v_order, v_type, o, n, v_actor, v_hadmin, NOW(), IFNULL(v_admin, 'SYSTEM'));
    SET @g_coupon_hist_auto = 0;
END//



-- ── 배송 → 주문: 출고·재발송 상자 상태나 상자에 든 수량이 바뀌면 주문·상품 줄 상태를 다시 맞춤 (PR_SYNC_ORDER_STATUS)
DROP PROCEDURE IF EXISTS PR_SYNC_ORDERS_OF_DISPATCH//
CREATE PROCEDURE PR_SYNC_ORDERS_OF_DISPATCH(p_disp BIGINT)
BEGIN
    DECLARE v_order VARCHAR(20); DECLARE done INT DEFAULT 0;
    DECLARE c CURSOR FOR SELECT DISTINCT ORDER_NO FROM DISPATCH_ITEM WHERE DISPATCH_ID = p_disp;
    DECLARE CONTINUE HANDLER FOR NOT FOUND SET done = 1;
    OPEN c;
    l: LOOP FETCH c INTO v_order; IF done THEN LEAVE l; END IF; CALL PR_SYNC_ORDER_STATUS(v_order); END LOOP;
    CLOSE c;
END//

-- ── 배송: 기본배송비 (지금 적용 중인 기본 정책)
DROP FUNCTION IF EXISTS FN_BASE_FEE//
CREATE FUNCTION FN_BASE_FEE() RETURNS BIGINT READS SQL DATA
BEGIN
    DECLARE v BIGINT;
    SELECT BASE_FEE INTO v FROM SHIPPING_POLICY WHERE POLICY_TYPE = '기본' AND APPLIED_AT <= NOW() ORDER BY APPLIED_AT DESC LIMIT 1;
    RETURN IFNULL(v, 0);
END//



-- ── 배송: 배송문제 행 규칙 (-20114 ~ -20130)
DROP PROCEDURE IF EXISTS PR_DP_ROW//
CREATE PROCEDURE PR_DP_ROW(p_ins INT, p_type VARCHAR(30), p_item BIGINT, p_disp BIGINT, p_occ DATETIME, p_admin VARCHAR(50), p_old_admin VARCHAR(50), p_moved INT)
main: BEGIN
    DECLARE v_cnt INT; DECLARE v_scope VARCHAR(10); DECLARE v_use, v_pre CHAR(1); DECLARE v_st VARCHAR(20); DECLARE v_sent DATETIME; DECLARE v_found INT DEFAULT 1;
    BEGIN
        DECLARE EXIT HANDLER FOR NOT FOUND SET v_found = 0;
        SELECT SCOPE, USE_YN, BEFORE_SHIP_YN INTO v_scope, v_use, v_pre FROM DELIVERY_PROBLEM_TYPE WHERE PROBLEM_TYPE_CODE = p_type;
    END;
    IF v_found = 0 THEN LEAVE main; END IF;
    IF (v_scope = '상품' AND p_item IS NULL) OR (v_scope = '상자' AND p_item IS NOT NULL) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = '-20116 TRG_DP_ROW 적용범위: 상품 문제면 발송상품ID 필수, 상자 문제면 NULL';
    END IF;
    IF p_ins = 1 AND v_use = 'N' THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = '-20117 TRG_DP_ROW 안 쓰는 유형: 사용여부 N인 문제유형'; END IF;
    IF p_item IS NOT NULL THEN
        SELECT COUNT(*) INTO v_cnt FROM DISPATCH_ITEM WHERE DISPATCH_ITEM_ID = p_item AND DISPATCH_ID = p_disp;
        IF v_cnt = 0 THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = '-20114 TRG_DP_ROW 상자 불일치: 문제 상품이 그 발송(상자) 안에 없어요'; END IF;
    END IF;
    IF IFNULL(@delivery_load, 0) = 0 AND p_occ > NOW() + INTERVAL 10 MINUTE THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = '-20130 TRG_DP_ROW 미래 시각: 발생일시는 지금 이후일 수 없음';
    END IF;
    IF p_admin IS NOT NULL AND (p_ins = 1 OR IFNULL(p_old_admin, '-') <> p_admin) AND NOT FN_ADMIN_ACTIVE(p_admin) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = '-20120 TRG_DP_ROW 재직 관리자 아님: 퇴사·휴직·잠금 관리자에게 맡길 수 없음';
    END IF;
    IF IFNULL(@delivery_load, 0) = 1 OR NOT (p_ins = 1 OR p_moved = 1) THEN LEAVE main; END IF;
    SELECT SHIPMENT_STATUS, SHIPPED_AT INTO v_st, v_sent FROM DISPATCH WHERE DISPATCH_ID = p_disp;
    IF v_st = '배송취소' THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = '-20126 TRG_DP_ROW 취소된 상자: 배송취소된 상자에는 배송문제를 등록하지 않음'; END IF;
    IF v_st IN ('배송준비중', '배송보류', '배송대기') AND v_pre = 'N' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = '-20127 TRG_DP_ROW 발송 전 문제 아님: 이 유형은 보낸 상자(배송중부터)에만';
    END IF;
    IF v_sent IS NOT NULL AND p_occ < v_sent THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = '-20128 TRG_DP_ROW 발생 시점: 보낸 상자의 문제는 발송일시 이후에 생김'; END IF;
END//

-- ── 배송: 택배 기사 개인정보 파기 (배송완료 p_days일 지난 기사 이름·연락처 → (파기)). 이 함수가 켠 동안만 배송이력을 고칠 수 있음 (@g_courier_purge_on)
DROP FUNCTION IF EXISTS FN_PURGE_COURIER//
CREATE FUNCTION FN_PURGE_COURIER(p_days INT) RETURNS INT MODIFIES SQL DATA
BEGIN
    DECLARE v_cnt INT;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN GET DIAGNOSTICS CONDITION 1 @err_text = MESSAGE_TEXT; SET @g_courier_purge_on = 0; SET @err_text = SUBSTRING(@err_text, 1, 128); RESIGNAL SET MESSAGE_TEXT = @err_text; END;
    SET @g_courier_purge_on = 1;
    UPDATE SHIPMENT_HISTORY H SET COURIER_NAME = IF(COURIER_NAME IS NOT NULL, '(파기)', NULL), COURIER_PHONE = IF(COURIER_PHONE IS NOT NULL, '(파기)', NULL)
     WHERE IFNULL(COURIER_PHONE, '(파기)') <> '(파기)'
       AND EXISTS (SELECT 1 FROM DISPATCH D WHERE D.DISPATCH_ID = H.DISPATCH_ID AND D.DELIVERED_AT < NOW() - INTERVAL IFNULL(p_days, 90) DAY);
    SET v_cnt = ROW_COUNT();
    SET @g_courier_purge_on = 0;
    RETURN v_cnt;
END//

-- ── 결제: 결제취소 가드 (-20018 끝난 취소 수정 금지, -20034 송금번호 중복, -20037 시각, -20027 반품 입고 전 환불, -20019 무통장은 계좌환불)
DROP PROCEDURE IF EXISTS PR_PC_GUARD//
CREATE PROCEDURE PR_PC_GUARD(p_ins INT, p_transfer VARCHAR(100), p_transfer_changed INT, p_canceled DATETIME, p_by VARCHAR(10), p_old_created DATETIME,
                             p_due DATETIME, p_claim BIGINT, p_claim_changed INT, p_detail BIGINT, p_method VARCHAR(20))
BEGIN
    DECLARE V_CNT INT; DECLARE V_METHOD VARCHAR(20); DECLARE V_TYPE VARCHAR(30); DECLARE V_RECEIVED DATETIME;
    IF p_transfer IS NOT NULL AND (p_ins = 1 OR p_transfer_changed = 1) THEN
        SELECT COUNT(*) INTO V_CNT FROM BANK_DEPOSIT WHERE RETURN_TRANSFER_NO = p_transfer;
        IF V_CNT > 0 THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = '-20034 이 송금거래번호는 이미 입금 반환 증빙으로 쓰임'; END IF;
    END IF;
    IF IFNULL(@load_mode, 0) = 0 THEN
        IF p_canceled IS NOT NULL AND p_by <> 'PG' AND p_canceled < (CASE WHEN p_ins = 1 THEN NOW() ELSE p_old_created END) - INTERVAL 5 MINUTE THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = '-20037 취소완료일시가 취소 요청 시각보다 앞설 수 없음';
        END IF;
        IF p_ins = 1 AND p_due < CURDATE() THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = '-20037 환급기한일은 오늘 이후여야 함'; END IF;
    END IF;
    IF p_claim IS NOT NULL AND (p_ins = 1 OR p_claim_changed = 1) THEN
        SELECT MAX(CLAIM_TYPE), MAX(RECEIVED_AT) INTO V_TYPE, V_RECEIVED FROM CLAIM WHERE CLAIM_ID = p_claim;
        IF V_TYPE = '반품' AND V_RECEIVED IS NULL THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = '-20027 반품 상품이 입고되기 전에는 환불할 수 없음 (입고일시 먼저)';
        END IF;
    END IF;
    SELECT MAX(PAY_METHOD) INTO V_METHOD FROM PAYMENT_DETAIL WHERE PAYMENT_DETAIL_ID = p_detail;
    IF V_METHOD = '무통장입금' AND p_method <> '계좌환불' THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = '-20019 무통장 결제는 계좌환불만 (PG에 없는 거래)'; END IF;
END//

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

-- ── sql/mysql/03c_rules.sql
-- 나중에 더한 규칙 (2026-12-04 이후, 직접 고치는 파일)
-- 2026-12-03 A5 결정 대기 항목 처리 (docs/MySQL_전환_문제점_2026-12-03.md 2-2절)
--   S9 끝 상태 4개 되돌리기 금지 / 쿠폰은 정상 회원만 / 쿠폰 발급한수량 DB가 셈 / 주문취소 때 예약 쿠폰 즉시 해제
--   결제기한 지난 주문 자동취소(결제 행 잠금 후 다시 확인) / 예약 기한 지난 쿠폰 해제 / 10분 EVENT
-- 이관 모드(@load_mode = 1)에서는 "지금 기준" 규칙과 자동 처리를 건너뜀 (docs/데이터_이관_절차.md)
SET SESSION sql_mode = CONCAT(@@SESSION.sql_mode, ',PIPES_AS_CONCAT');
DELIMITER //





-- ── 결제기한 지난 미결제 주문 자동취소 (C8 결제 vs 자동취소 경합)
--   주문마다 한 트랜잭션: 결제 → 주문 순서로 잠근 뒤 다시 확인 (결제완료 처리도 결제 행을 먼저 잠그므로 둘 중 하나만 이김)
--   건너뜀: 이미 결제가 시작됨(미결제가 아님), PG 응답 대기(승인요청) 결제상세 있음, 그새 주문상태가 바뀜
--   취소하면 주문이력(시스템) + 예약 쿠폰 해제(위 트리거). 재고는 결제 때 빼므로 되돌릴 것 없음
DROP PROCEDURE IF EXISTS PR_AUTO_CANCEL_UNPAID//
CREATE PROCEDURE PR_AUTO_CANCEL_UNPAID(IN p_now DATETIME, IN p_own_tx TINYINT, OUT p_count INT)   -- p_own_tx = 1: 주문마다 COMMIT (배치), 0: 부른 쪽 트랜잭션 안에서 (시험)
BEGIN
    DECLARE v_now DATETIME DEFAULT IFNULL(p_now, NOW());
    DECLARE v_done INT DEFAULT 0; DECLARE v_no VARCHAR(20); DECLARE v_pay VARCHAR(20); DECLARE v_npay INT;
    DECLARE v_ord VARCHAR(20); DECLARE v_due DATETIME; DECLARE v_wait INT;
    DECLARE cur CURSOR FOR SELECT ORDER_NO FROM ORDERS WHERE ORDER_STATUS = '주문접수' AND PAYMENT_DUE_AT < v_now ORDER BY ORDER_NO;
    DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_done = 1;
    SET p_count = 0;
    OPEN cur;
    each_order: LOOP
        FETCH cur INTO v_no;
        IF v_done = 1 THEN LEAVE each_order; END IF;
        IF p_own_tx = 1 THEN START TRANSACTION; END IF;
        SELECT COUNT(*), MAX(PAY_STATUS) INTO v_npay, v_pay FROM PAYMENT WHERE ORDER_NO = v_no FOR UPDATE;
        SELECT ORDER_STATUS, PAYMENT_DUE_AT INTO v_ord, v_due FROM ORDERS WHERE ORDER_NO = v_no FOR UPDATE;
        SELECT COUNT(*) INTO v_wait FROM PAYMENT P JOIN PAYMENT_DETAIL D ON D.PAYMENT_ID = P.PAYMENT_ID
         WHERE P.ORDER_NO = v_no AND D.APPROVAL_STATUS IN ('승인요청', '승인');
        IF v_ord = '주문접수' AND v_due < v_now AND (v_npay = 0 OR v_pay = '미결제') AND v_wait = 0 THEN
            UPDATE ORDERS SET ORDER_STATUS = '주문취소', CANCEL_TYPE = '결제기한초과', CANCELED_AT = v_now, STATUS_CHANGED_AT = v_now,
                   UPDATED_BY = 'SYSTEM', UPDATED_AT = NOW()
             WHERE ORDER_NO = v_no;
            INSERT INTO ORDER_HISTORY (ORDER_HISTORY_ID, ORDER_NO, HISTORY_TYPE, BEFORE_VALUE, AFTER_VALUE, ACTOR, REASON, OCCURRED_AT)
            VALUES (NEXTVAL('SEQ_ORDER_HISTORY'), v_no, '주문상태', '주문접수', '주문취소', '시스템', '결제기한초과 자동취소 (PR_AUTO_CANCEL_UNPAID)', v_now);
            SET p_count = p_count + 1;
        END IF;
        IF p_own_tx = 1 THEN COMMIT; END IF;
        SET v_done = 0;
    END LOOP;
    CLOSE cur;
END//

-- ── 예약 기한이 지난 쿠폰 해제 (주문이 아직 취소 안 됐어도: 예약기한 = 보통 결제기한)
DROP PROCEDURE IF EXISTS PR_RELEASE_EXPIRED_COUPON//
CREATE PROCEDURE PR_RELEASE_EXPIRED_COUPON(IN p_now DATETIME, OUT p_count INT)
BEGIN
    UPDATE MEMBER_COUPON SET HOLD_STATUS = '사용가능', RESERVED_ORDER_NO = NULL, RESERVED_UNTIL = NULL, UPDATED_BY = 'SYSTEM', UPDATED_AT = NOW()
     WHERE HOLD_STATUS = '예약중' AND RESERVED_UNTIL < IFNULL(p_now, NOW());
    SET p_count = ROW_COUNT();
END//

-- 10분마다: 기한 지난 주문 취소 → 남은 예약 쿠폰 해제
--   꺼진 채로 만듦 (시험 DB의 지난 날짜 샘플 주문을 취소하지 않게). 운영 배포 때: ALTER EVENT EV_ORDER_TIMEOUT ENABLE;
DROP EVENT IF EXISTS EV_ORDER_TIMEOUT//
CREATE EVENT EV_ORDER_TIMEOUT ON SCHEDULE EVERY 10 MINUTE DISABLE
  COMMENT '결제기한 지난 미결제 주문 자동취소 + 예약 기한 지난 쿠폰 해제'
  DO BEGIN CALL PR_AUTO_CANCEL_UNPAID(NULL, 1, @ev_cancel); CALL PR_RELEASE_EXPIRED_COUPON(NULL, @ev_release); END//




DELIMITER ;

-- ── sql/mysql/04_stats_base.sql
SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs;
-- 통계 기준 시각 (FN_STATS_NOW·FN_STATS_BASE_DATE): 시험·재계산 때 @stats_now로 "지금"을 고정할 수 있음
DELIMITER //
DROP FUNCTION IF EXISTS FN_STATS_NOW//
CREATE FUNCTION FN_STATS_NOW() RETURNS DATETIME NOT DETERMINISTIC NO SQL BEGIN RETURN IFNULL(@stats_now, NOW()); END//
DROP FUNCTION IF EXISTS FN_STATS_BASE_DATE//
CREATE FUNCTION FN_STATS_BASE_DATE() RETURNS DATE NOT DETERMINISTIC NO SQL BEGIN RETURN DATE(IFNULL(@stats_now, NOW())); END//
DELIMITER ;

-- ── sql/mysql/04_stats_auto.sql
-- MySQL 원본 (직접 고치는 파일)
SET SESSION sql_mode = CONCAT(@@SESSION.sql_mode, ',PIPES_AS_CONCAT');

-- 통계 요약 표 MV_DAILY_SALES: 원본 뷰 MV_DAILY_SALES__SRC + 표 MV_DAILY_SALES
CREATE OR REPLACE VIEW MV_DAILY_SALES__SRC AS
SELECT SALES_DATE, ORDER_CHANNEL,
       SUM(PAY_AMOUNT) PAY_AMOUNT, SUM(PAY_COUNT) PAY_COUNT, SUM(ORDER_COUNT) ORDER_COUNT,
       SUM(REFUND_AMOUNT) REFUND_AMOUNT, SUM(CANCEL_REFUND_AMOUNT) CANCEL_REFUND_AMOUNT, SUM(RETURN_REFUND_AMOUNT) RETURN_REFUND_AMOUNT,
       SUM(REFUND_COUNT) REFUND_COUNT, SUM(USED_POINT) USED_POINT,
       SUM(PAY_AMOUNT) - SUM(REFUND_AMOUNT) NET_SALES,
       
       SUM(PRODUCT_AMOUNT) PRODUCT_AMOUNT, SUM(LIST_DISCOUNT) LIST_DISCOUNT, SUM(SPECIAL_DISCOUNT) SPECIAL_DISCOUNT,
       SUM(PRODUCT_COUPON_DISCOUNT) PRODUCT_COUPON_DISCOUNT, SUM(ORDER_COUPON_DISCOUNT) ORDER_COUPON_DISCOUNT, SUM(GRADE_DISCOUNT) GRADE_DISCOUNT,
       SUM(SHIPPING_FEE) SHIPPING_FEE, SUM(ORDER_PAY_AMOUNT) ORDER_PAY_AMOUNT
  FROM (SELECT DATE(D.APPROVED_AT) SALES_DATE, O.ORDER_CHANNEL, D.PAY_AMOUNT, 0 PAY_COUNT, 0 ORDER_COUNT,
               0 REFUND_AMOUNT, 0 CANCEL_REFUND_AMOUNT, 0 RETURN_REFUND_AMOUNT, 0 REFUND_COUNT, 0 USED_POINT,
               0 PRODUCT_AMOUNT, 0 LIST_DISCOUNT, 0 SPECIAL_DISCOUNT, 0 PRODUCT_COUPON_DISCOUNT, 0 ORDER_COUPON_DISCOUNT, 0 GRADE_DISCOUNT, 0 SHIPPING_FEE, 0 ORDER_PAY_AMOUNT
          FROM PAYMENT_DETAIL D JOIN PAYMENT P ON P.PAYMENT_ID = D.PAYMENT_ID JOIN ORDERS O ON O.ORDER_NO = P.ORDER_NO
         WHERE D.APPROVAL_STATUS = '승인' AND D.PAY_PURPOSE = '주문결제'
        UNION ALL
        SELECT DATE(P.PAID_AT), O.ORDER_CHANNEL, 0, 1, 0, 0, 0, 0, 0, O.USED_POINT,
               O.PRODUCT_AMOUNT, L.LIST_DISCOUNT, L.SPECIAL_DISCOUNT, L.PRODUCT_COUPON_DISCOUNT, L.ORDER_COUPON_DISCOUNT, O.GRADE_DISCOUNT,
               O.DELIVERY_FEE + O.REMOTE_AREA_FEE, IFNULL(O.FINAL_AMOUNT, 0)
          FROM PAYMENT P JOIN ORDERS O ON O.ORDER_NO = P.ORDER_NO
          
          JOIN (SELECT ORDER_NO, SUM(CASE WHEN IFNULL(BONUS_YN, 'N') = 'N' THEN (IFNULL(ORIGINAL_PRICE, SALE_PRICE) - SALE_PRICE) * QUANTITY - IFNULL(SPECIAL_DISCOUNT, 0) ELSE 0 END) LIST_DISCOUNT,   -- 특가로 깎인 몫은 SPECIAL_DISCOUNT에 따로 (두 번 세지 않게)
                       SUM(IFNULL(SPECIAL_DISCOUNT, 0)) SPECIAL_DISCOUNT, SUM(PRODUCT_COUPON_DISCOUNT) PRODUCT_COUPON_DISCOUNT, SUM(IFNULL(ITEM_COUPON_DISCOUNT, 0)) ORDER_COUPON_DISCOUNT
                  FROM ORDER_DETAIL GROUP BY ORDER_NO) L ON L.ORDER_NO = O.ORDER_NO
         WHERE P.PAID_AT IS NOT NULL
        UNION ALL
        SELECT DATE(O.ORDERED_AT), O.ORDER_CHANNEL, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
          FROM ORDERS O
        UNION ALL
        SELECT DATE(C.CANCELED_AT), O.ORDER_CHANNEL, 0, 0, 0, C.CANCEL_AMOUNT,
               CASE WHEN IFNULL(CL.CLAIM_TYPE, '-') = '반품' THEN 0 ELSE C.CANCEL_AMOUNT END CANCEL_REFUND_AMOUNT,   -- 별칭: 없으면 mysqldump가 64자 넘는 이름을 붙여 다시 넣을 때 막힘
               CASE WHEN IFNULL(CL.CLAIM_TYPE, '-') = '반품' THEN C.CANCEL_AMOUNT ELSE 0 END RETURN_REFUND_AMOUNT, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0
          FROM PAYMENT_CANCEL C JOIN PAYMENT_DETAIL D ON D.PAYMENT_DETAIL_ID = C.PAYMENT_DETAIL_ID
          JOIN PAYMENT P ON P.PAYMENT_ID = D.PAYMENT_ID JOIN ORDERS O ON O.ORDER_NO = P.ORDER_NO
          LEFT JOIN CLAIM CL ON CL.CLAIM_ID = C.CLAIM_ID
         WHERE C.CANCEL_STATUS = '완료' AND C.CANCEL_TYPE = '주문취소' AND D.PAY_PURPOSE = '주문결제') AS dt1
 GROUP BY SALES_DATE, ORDER_CHANNEL;
DROP TABLE IF EXISTS MV_DAILY_SALES;
CREATE TABLE MV_DAILY_SALES ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_as_cs AS SELECT * FROM MV_DAILY_SALES__SRC;

-- 통계 요약 표 MV_DAILY_SALES_METHOD: 원본 뷰 MV_DAILY_SALES_METHOD__SRC + 표 MV_DAILY_SALES_METHOD
CREATE OR REPLACE VIEW MV_DAILY_SALES_METHOD__SRC AS
SELECT SALES_DATE, PAY_METHOD, SUM(PAY_AMOUNT) PAY_AMOUNT, SUM(REFUND_AMOUNT) REFUND_AMOUNT, SUM(PAY_AMOUNT) - SUM(REFUND_AMOUNT) NET_SALES
  FROM (SELECT DATE(D.APPROVED_AT) SALES_DATE, D.PAY_METHOD, D.PAY_AMOUNT, 0 REFUND_AMOUNT
          FROM PAYMENT_DETAIL D
         WHERE D.APPROVAL_STATUS = '승인' AND D.PAY_PURPOSE = '주문결제'
        UNION ALL
        SELECT DATE(C.CANCELED_AT), D.PAY_METHOD, 0, C.CANCEL_AMOUNT
          FROM PAYMENT_CANCEL C JOIN PAYMENT_DETAIL D ON D.PAYMENT_DETAIL_ID = C.PAYMENT_DETAIL_ID
         WHERE C.CANCEL_STATUS = '완료' AND C.CANCEL_TYPE = '주문취소' AND D.PAY_PURPOSE = '주문결제') AS dt1
 GROUP BY SALES_DATE, PAY_METHOD;
DROP TABLE IF EXISTS MV_DAILY_SALES_METHOD;
CREATE TABLE MV_DAILY_SALES_METHOD ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_as_cs AS SELECT * FROM MV_DAILY_SALES_METHOD__SRC;

-- 통계 요약 표 MV_DAILY_PRODUCT_SALES: 원본 뷰 MV_DAILY_PRODUCT_SALES__SRC + 표 MV_DAILY_PRODUCT_SALES
CREATE OR REPLACE VIEW MV_DAILY_PRODUCT_SALES__SRC AS
SELECT SALES_DATE, PRODUCT_ID, OPTION_SEQ, ORDER_CHANNEL,
       SUM(PAID_QTY) PAID_QTY, SUM(PAID_AMOUNT) PAID_AMOUNT, SUM(PAID_COST) PAID_COST,
       SUM(REFUND_QTY) REFUND_QTY, SUM(CANCEL_QTY) CANCEL_QTY, SUM(RETURN_QTY) RETURN_QTY,
       SUM(REFUND_AMOUNT) REFUND_AMOUNT, SUM(REFUND_COST) REFUND_COST,
       SUM(LIST_DISCOUNT) LIST_DISCOUNT, SUM(COUPON_DISCOUNT) COUPON_DISCOUNT, SUM(GRADE_DISCOUNT) GRADE_DISCOUNT
  FROM (SELECT DATE(P.PAID_AT) SALES_DATE, OD.PRODUCT_ID, OD.OPTION_SEQ, O.ORDER_CHANNEL,
               OD.QUANTITY PAID_QTY, OD.ITEM_PAY_AMOUNT PAID_AMOUNT, OD.UNIT_COST * OD.QUANTITY PAID_COST,
               0 REFUND_QTY, 0 CANCEL_QTY, 0 RETURN_QTY, 0 REFUND_AMOUNT, 0 REFUND_COST,
               CASE WHEN IFNULL(OD.BONUS_YN, 'N') = 'N' THEN (IFNULL(OD.ORIGINAL_PRICE, OD.SALE_PRICE) - OD.SALE_PRICE) * OD.QUANTITY ELSE 0 END LIST_DISCOUNT,
               OD.PRODUCT_COUPON_DISCOUNT + IFNULL(OD.ITEM_COUPON_DISCOUNT, 0) COUPON_DISCOUNT, IFNULL(OD.ITEM_GRADE_DISCOUNT, 0) GRADE_DISCOUNT
          FROM ORDER_DETAIL OD JOIN ORDERS O ON O.ORDER_NO = OD.ORDER_NO JOIN PAYMENT P ON P.ORDER_NO = O.ORDER_NO
         WHERE P.PAID_AT IS NOT NULL
        UNION ALL
        SELECT DATE(C.COMPLETED_AT), OD.PRODUCT_ID, OD.OPTION_SEQ, O.ORDER_CHANNEL, 0, 0, 0, C.CLAIM_QTY,
               CASE WHEN C.CLAIM_TYPE = '취소' THEN C.CLAIM_QTY ELSE 0 END, CASE WHEN C.CLAIM_TYPE = '반품' THEN C.CLAIM_QTY ELSE 0 END,
               IFNULL(C.REFUND_AMOUNT, 0), OD.UNIT_COST * C.CLAIM_QTY, 0, 0, 0
          FROM CLAIM C JOIN ORDER_DETAIL OD ON OD.ORDER_NO = C.ORDER_NO AND OD.ORDER_CODE = C.ORDER_CODE
          JOIN ORDERS O ON O.ORDER_NO = OD.ORDER_NO JOIN PAYMENT P ON P.ORDER_NO = O.ORDER_NO
         WHERE C.CLAIM_TYPE IN ('취소', '반품') AND C.CLAIM_STATUS = '완료' AND P.PAID_AT IS NOT NULL) AS dt1
 GROUP BY SALES_DATE, PRODUCT_ID, OPTION_SEQ, ORDER_CHANNEL;
DROP TABLE IF EXISTS MV_DAILY_PRODUCT_SALES;
CREATE TABLE MV_DAILY_PRODUCT_SALES ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_as_cs AS SELECT * FROM MV_DAILY_PRODUCT_SALES__SRC;

-- 통계 요약 표 MV_DAILY_CART_ADD: 원본 뷰 MV_DAILY_CART_ADD__SRC + 표 MV_DAILY_CART_ADD
CREATE OR REPLACE VIEW MV_DAILY_CART_ADD__SRC AS
SELECT DATE(ADDED_AT) ADD_DATE, PRODUCT_ID, OPTION_SEQ, ADD_CHANNEL,
       COUNT(*) ADD_COUNT, SUM(QUANTITY) ADD_QTY, COUNT(DISTINCT IFNULL(CAST(MEMBER_ID AS CHAR), 'G:' || IFNULL(GUEST_KEY, ''))) ADD_PEOPLE
  FROM CART_ADD_HISTORY
 GROUP BY DATE(ADDED_AT), PRODUCT_ID, OPTION_SEQ, ADD_CHANNEL;
DROP TABLE IF EXISTS MV_DAILY_CART_ADD;
CREATE TABLE MV_DAILY_CART_ADD ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_as_cs AS SELECT * FROM MV_DAILY_CART_ADD__SRC;

-- 통계 요약 표 MV_DAILY_MEMBER_ACTIVITY: 원본 뷰 MV_DAILY_MEMBER_ACTIVITY__SRC + 표 MV_DAILY_MEMBER_ACTIVITY
CREATE OR REPLACE VIEW MV_DAILY_MEMBER_ACTIVITY__SRC AS
SELECT ACT_DATE, SUM(LOGIN_COUNT) LOGIN_COUNT, SUM(LOGIN_MEMBERS) LOGIN_MEMBERS, SUM(JOIN_COUNT) JOIN_COUNT
  FROM (SELECT DATE(LOGIN_AT) ACT_DATE, COUNT(*) LOGIN_COUNT, COUNT(DISTINCT MEMBER_ID) LOGIN_MEMBERS, 0 JOIN_COUNT
          FROM LOGIN_HISTORY WHERE LOGIN_SUCCESS_YN = 'Y' GROUP BY DATE(LOGIN_AT)
        UNION ALL
        SELECT DATE(JOINED_AT), 0, 0, COUNT(*) FROM MEMBER WHERE JOINED_AT IS NOT NULL GROUP BY DATE(JOINED_AT)) AS dt1
 GROUP BY ACT_DATE;
DROP TABLE IF EXISTS MV_DAILY_MEMBER_ACTIVITY;
CREATE TABLE MV_DAILY_MEMBER_ACTIVITY ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_as_cs AS SELECT * FROM MV_DAILY_MEMBER_ACTIVITY__SRC;

-- 통계 요약 표 MV_DAILY_DELIVERY: 원본 뷰 MV_DAILY_DELIVERY__SRC + 표 MV_DAILY_DELIVERY
CREATE OR REPLACE VIEW MV_DAILY_DELIVERY__SRC AS
SELECT STAT_DATE, DELIVERY_METHOD, CARRIER_CODE,
       SUM(SHIP_COUNT) SHIP_COUNT, SUM(RESEND_COUNT) RESEND_COUNT, SUM(PICKUP_COUNT) PICKUP_COUNT,
       SUM(ON_TIME_COUNT) ON_TIME_COUNT, SUM(SHIP_HOURS) SHIP_HOURS,
       SUM(DELIVERED_COUNT) DELIVERED_COUNT, SUM(DELIVERY_HOURS) DELIVERY_HOURS
  FROM (SELECT DATE(S.SHIPPED_AT) STAT_DATE, S.DELIVERY_METHOD, IFNULL(S.CARRIER_CODE, '-') CARRIER_CODE,
               CASE WHEN S.SHIPMENT_TYPE = '출고' THEN 1 ELSE 0 END SHIP_COUNT,
               CASE WHEN S.SHIPMENT_TYPE = '재발송' THEN 1 ELSE 0 END RESEND_COUNT,
               CASE WHEN S.SHIPMENT_TYPE = '회수' THEN 1 ELSE 0 END PICKUP_COUNT,
               CASE WHEN S.SHIPMENT_TYPE = '출고' AND S.SHIPPED_AT < M.PROMISED_SHIP_DATE + INTERVAL 1 DAY THEN 1 ELSE 0 END ON_TIME_COUNT,
               CASE WHEN S.SHIPMENT_TYPE = '출고' THEN (TIMESTAMPDIFF(SECOND, (SELECT MAX(P.PAID_AT) FROM DISPATCH_ITEM I JOIN PAYMENT P ON P.ORDER_NO = I.ORDER_NO WHERE I.DISPATCH_ID = S.DISPATCH_ID), S.SHIPPED_AT) / 3600) ELSE 0 END SHIP_HOURS,
               0 DELIVERED_COUNT, 0 DELIVERY_HOURS
          FROM DISPATCH S JOIN SHIPMENT M ON M.SHIPMENT_ID = S.SHIPMENT_ID
         WHERE S.SHIPPED_AT IS NOT NULL
        UNION ALL
        SELECT DATE(S.DELIVERED_AT), S.DELIVERY_METHOD, IFNULL(S.CARRIER_CODE, '-'), 0, 0, 0, 0, 0, 1, (TIMESTAMPDIFF(SECOND, S.SHIPPED_AT, S.DELIVERED_AT) / 3600)
          FROM DISPATCH S
         WHERE S.DELIVERED_AT IS NOT NULL AND S.SHIPPED_AT IS NOT NULL AND S.SHIPMENT_TYPE IN ('출고', '재발송')) AS dt1
 GROUP BY STAT_DATE, DELIVERY_METHOD, CARRIER_CODE;
DROP TABLE IF EXISTS MV_DAILY_DELIVERY;
CREATE TABLE MV_DAILY_DELIVERY ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_as_cs AS SELECT * FROM MV_DAILY_DELIVERY__SRC;

-- 통계 요약 표 MV_DAILY_DELIVERY_PROBLEM: 원본 뷰 MV_DAILY_DELIVERY_PROBLEM__SRC + 표 MV_DAILY_DELIVERY_PROBLEM
CREATE OR REPLACE VIEW MV_DAILY_DELIVERY_PROBLEM__SRC AS
SELECT STAT_DATE, PROBLEM_TYPE_CODE, CARRIER_CODE,
       SUM(OCCURRED_COUNT) OCCURRED_COUNT, SUM(RESOLVED_COUNT) RESOLVED_COUNT, SUM(RESOLVE_HOURS) RESOLVE_HOURS
  FROM (SELECT DATE(P.OCCURRED_AT) STAT_DATE, P.PROBLEM_TYPE_CODE, IFNULL(S.CARRIER_CODE, '-') CARRIER_CODE,
               1 OCCURRED_COUNT, 0 RESOLVED_COUNT, 0 RESOLVE_HOURS
          FROM DELIVERY_PROBLEM P JOIN DISPATCH S ON S.DISPATCH_ID = P.DISPATCH_ID
         WHERE P.PROBLEM_STATUS <> '취소'  
        UNION ALL
        SELECT DATE(P.RESOLVED_AT), P.PROBLEM_TYPE_CODE, IFNULL(S.CARRIER_CODE, '-'), 0, 1, (TIMESTAMPDIFF(SECOND, P.OCCURRED_AT, P.RESOLVED_AT) / 3600)
          FROM DELIVERY_PROBLEM P JOIN DISPATCH S ON S.DISPATCH_ID = P.DISPATCH_ID
         WHERE P.RESOLVED_AT IS NOT NULL) AS dt1
 GROUP BY STAT_DATE, PROBLEM_TYPE_CODE, CARRIER_CODE;
DROP TABLE IF EXISTS MV_DAILY_DELIVERY_PROBLEM;
CREATE TABLE MV_DAILY_DELIVERY_PROBLEM ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_as_cs AS SELECT * FROM MV_DAILY_DELIVERY_PROBLEM__SRC;

-- 통계 요약 표 MV_DAILY_COST: 원본 뷰 MV_DAILY_COST__SRC + 표 MV_DAILY_COST
CREATE OR REPLACE VIEW MV_DAILY_COST__SRC AS
SELECT COST_DATE, COST_TYPE, SUM(AMOUNT) AMOUNT
  FROM (SELECT DATE(COST_DATE) COST_DATE, COST_TYPE, AMOUNT FROM OTHER_COST WHERE COST_STATUS = '정상'
        UNION ALL
        SELECT DATE(SETTLEMENT_DATE), 'PG수수료', PG_FEE FROM PG_RECONCILIATION WHERE PG_FEE IS NOT NULL) AS dt1
 GROUP BY COST_DATE, COST_TYPE;
DROP TABLE IF EXISTS MV_DAILY_COST;
CREATE TABLE MV_DAILY_COST ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_as_cs AS SELECT * FROM MV_DAILY_COST__SRC;

-- 통계 요약 표 MV_HOURLY_SALES: 원본 뷰 MV_HOURLY_SALES__SRC + 표 MV_HOURLY_SALES
CREATE OR REPLACE VIEW MV_HOURLY_SALES__SRC AS
SELECT DATE(P.PAID_AT) SALES_DATE, CAST(DATE_FORMAT(P.PAID_AT, '%H') AS UNSIGNED) HOUR_OF_DAY, COUNT(*) ORDER_COUNT, SUM(O.FINAL_AMOUNT) ORDER_AMOUNT
  FROM PAYMENT P JOIN ORDERS O ON O.ORDER_NO = P.ORDER_NO
 WHERE P.PAID_AT IS NOT NULL
 GROUP BY DATE(P.PAID_AT), CAST(DATE_FORMAT(P.PAID_AT, '%H') AS UNSIGNED);
DROP TABLE IF EXISTS MV_HOURLY_SALES;
CREATE TABLE MV_HOURLY_SALES ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_as_cs AS SELECT * FROM MV_HOURLY_SALES__SRC;

-- 통계 요약 표 MV_DAILY_MEMBER_SALES: 원본 뷰 MV_DAILY_MEMBER_SALES__SRC + 표 MV_DAILY_MEMBER_SALES
CREATE OR REPLACE VIEW MV_DAILY_MEMBER_SALES__SRC AS
SELECT SALES_DATE, MEMBER_ID, GRADE_NAME,
       SUM(ORDER_COUNT) ORDER_COUNT, SUM(ORDER_AMOUNT) ORDER_AMOUNT, SUM(FIRST_ORDER_COUNT) FIRST_ORDER_COUNT, SUM(REFUND_AMOUNT) REFUND_AMOUNT
  FROM (SELECT DATE(P.PAID_AT) SALES_DATE, O.MEMBER_ID, IFNULL(O.GRADE_NAME, '등급없음') GRADE_NAME,
               1 ORDER_COUNT, O.FINAL_AMOUNT ORDER_AMOUNT,
               CASE WHEN ROW_NUMBER() OVER (PARTITION BY O.MEMBER_ID ORDER BY P.PAID_AT, O.ORDER_NO) = 1 THEN 1 ELSE 0 END FIRST_ORDER_COUNT,
               0 REFUND_AMOUNT
          FROM PAYMENT P JOIN ORDERS O ON O.ORDER_NO = P.ORDER_NO
         WHERE P.PAID_AT IS NOT NULL AND O.MEMBER_ID IS NOT NULL
        UNION ALL
        SELECT DATE(C.CANCELED_AT), O.MEMBER_ID, IFNULL(O.GRADE_NAME, '등급없음'),
               0, 0, 0, C.CANCEL_AMOUNT
          FROM PAYMENT_CANCEL C JOIN PAYMENT_DETAIL D ON D.PAYMENT_DETAIL_ID = C.PAYMENT_DETAIL_ID
          JOIN PAYMENT P ON P.PAYMENT_ID = D.PAYMENT_ID JOIN ORDERS O ON O.ORDER_NO = P.ORDER_NO
         WHERE C.CANCEL_STATUS = '완료' AND C.CANCEL_TYPE = '주문취소' AND D.PAY_PURPOSE = '주문결제' AND O.MEMBER_ID IS NOT NULL) AS dt1
 GROUP BY SALES_DATE, MEMBER_ID, GRADE_NAME;
DROP TABLE IF EXISTS MV_DAILY_MEMBER_SALES;
CREATE TABLE MV_DAILY_MEMBER_SALES ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_as_cs AS SELECT * FROM MV_DAILY_MEMBER_SALES__SRC;

-- 통계 요약 표 MV_DAILY_GUEST_ORDERS: 원본 뷰 MV_DAILY_GUEST_ORDERS__SRC + 표 MV_DAILY_GUEST_ORDERS
CREATE OR REPLACE VIEW MV_DAILY_GUEST_ORDERS__SRC AS
SELECT SALES_DATE, SUM(ORDER_COUNT) ORDER_COUNT, SUM(ORDER_AMOUNT) ORDER_AMOUNT, SUM(REFUND_AMOUNT) REFUND_AMOUNT,
       SUM(ORDER_AMOUNT) - SUM(REFUND_AMOUNT) NET_AMOUNT
  FROM (SELECT DATE(P.PAID_AT) SALES_DATE, 1 ORDER_COUNT, O.FINAL_AMOUNT ORDER_AMOUNT, 0 REFUND_AMOUNT
          FROM PAYMENT P JOIN ORDERS O ON O.ORDER_NO = P.ORDER_NO
         WHERE P.PAID_AT IS NOT NULL AND O.GUEST_ID IS NOT NULL
        UNION ALL
        SELECT DATE(C.CANCELED_AT), 0, 0, C.CANCEL_AMOUNT
          FROM PAYMENT_CANCEL C JOIN PAYMENT_DETAIL D ON D.PAYMENT_DETAIL_ID = C.PAYMENT_DETAIL_ID
          JOIN PAYMENT P ON P.PAYMENT_ID = D.PAYMENT_ID JOIN ORDERS O ON O.ORDER_NO = P.ORDER_NO
         WHERE C.CANCEL_STATUS = '완료' AND C.CANCEL_TYPE = '주문취소' AND D.PAY_PURPOSE = '주문결제' AND O.GUEST_ID IS NOT NULL) AS dt1
 GROUP BY SALES_DATE;
DROP TABLE IF EXISTS MV_DAILY_GUEST_ORDERS;
CREATE TABLE MV_DAILY_GUEST_ORDERS ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_as_cs AS SELECT * FROM MV_DAILY_GUEST_ORDERS__SRC;

-- 통계 요약 표 MV_DAILY_CART_CONVERSION: 원본 뷰 MV_DAILY_CART_CONVERSION__SRC + 표 MV_DAILY_CART_CONVERSION
CREATE OR REPLACE VIEW MV_DAILY_CART_CONVERSION__SRC AS
SELECT ADD_DATE, PRODUCT_ID, OPTION_SEQ, MEMBER_ID, SUM(QUANTITY) ADD_QTY, CASE WHEN MAX(HIT) > 0 THEN 'Y' ELSE 'N' END CONVERTED_YN
  FROM (SELECT H.CART_ADD_ID, DATE(H.ADDED_AT) ADD_DATE, H.PRODUCT_ID, H.OPTION_SEQ, H.MEMBER_ID, H.QUANTITY,
               MAX(CASE WHEN X.ORDERED_AT IS NOT NULL THEN 1 ELSE 0 END) HIT
          FROM CART_ADD_HISTORY H
          LEFT JOIN (SELECT O.MEMBER_ID, D.PRODUCT_ID, D.OPTION_SEQ, O.ORDERED_AT
                       FROM ORDER_DETAIL D JOIN ORDERS O ON O.ORDER_NO = D.ORDER_NO JOIN PAYMENT P ON P.ORDER_NO = O.ORDER_NO
                      WHERE P.PAID_AT IS NOT NULL) X
            ON X.MEMBER_ID = H.MEMBER_ID AND X.PRODUCT_ID = H.PRODUCT_ID AND X.OPTION_SEQ = H.OPTION_SEQ
           AND X.ORDERED_AT >= H.ADDED_AT AND X.ORDERED_AT < H.ADDED_AT + INTERVAL 7 DAY
         WHERE H.MEMBER_ID IS NOT NULL
         GROUP BY H.CART_ADD_ID, DATE(H.ADDED_AT), H.PRODUCT_ID, H.OPTION_SEQ, H.MEMBER_ID, H.QUANTITY) AS dt1
 GROUP BY ADD_DATE, PRODUCT_ID, OPTION_SEQ, MEMBER_ID;
DROP TABLE IF EXISTS MV_DAILY_CART_CONVERSION;
CREATE TABLE MV_DAILY_CART_CONVERSION ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_as_cs AS SELECT * FROM MV_DAILY_CART_CONVERSION__SRC;

-- 통계 요약 표 MV_DAILY_STOCK: 원본 뷰 MV_DAILY_STOCK__SRC + 표 MV_DAILY_STOCK (2026-12-29 재고 통계)
--   옵션마다, 재고가 바뀐 날만 1행. 판매 재고 = 상품이력(재고), 비판매 재고 = 비판매재고이력. 나간 수는 양수로
--   SALEABLE_END = 그날 끝 마지막 바뀐후재고 (C14와 같은 순서: 바뀐일시, 상품이력ID). 비판매만 바뀐 날도 그때까지의 마지막 값
--   NONSALE_END = 비판매 변동 누적 (묶음마다 남은수량 0에서 시작, 트리거 -20414로 이력과 같음)
--   *_DELTA = 앞 행(같은 옵션) 대비 → 날짜별로 더해 누적하면 전체 재고 추이 (바뀌지 않은 옵션까지 날마다 행을 두지 않으려고)
CREATE OR REPLACE VIEW MV_DAILY_STOCK__SRC AS
SELECT STAT_DATE, PRODUCT_ID, OPTION_SEQ, IN_QTY, OUT_QTY, RESTORE_QTY, ADJUST_QTY, TO_NONSALE_QTY, FROM_NONSALE_QTY,
       NONSALE_IN_QTY, RELEASE_QTY, REFURB_QTY, DISPOSE_QTY, NONSALE_FIX_QTY,
       SALEABLE_END, SALEABLE_END - IFNULL(LAG(SALEABLE_END) OVER (PARTITION BY PRODUCT_ID, OPTION_SEQ ORDER BY STAT_DATE), 0) SALEABLE_DELTA,
       NONSALE_END, NONSALE_END - IFNULL(LAG(NONSALE_END) OVER (PARTITION BY PRODUCT_ID, OPTION_SEQ ORDER BY STAT_DATE), 0) NONSALE_DELTA
  FROM (SELECT G.*,
               IFNULL((SELECT H.STOCK_AFTER FROM PRODUCT_HISTORY H
                        WHERE H.PRODUCT_ID = G.PRODUCT_ID AND H.OPTION_SEQ = G.OPTION_SEQ AND H.HISTORY_TYPE = '재고'
                          AND H.OCCURRED_AT < G.STAT_DATE + INTERVAL 1 DAY
                        ORDER BY H.OCCURRED_AT DESC, H.PRODUCT_HISTORY_ID DESC LIMIT 1), 0) SALEABLE_END,
               SUM(G.NONSALE_CHANGE) OVER (PARTITION BY G.PRODUCT_ID, G.OPTION_SEQ ORDER BY G.STAT_DATE) NONSALE_END
          FROM (SELECT STAT_DATE, PRODUCT_ID, OPTION_SEQ,
                       SUM(CASE WHEN SRC = 'S' AND CHANGE_TYPE = '입고' THEN CHANGE_QTY ELSE 0 END) IN_QTY,
                       -SUM(CASE WHEN SRC = 'S' AND CHANGE_TYPE IN ('주문차감', '교환차감') THEN CHANGE_QTY ELSE 0 END) OUT_QTY,
                       SUM(CASE WHEN SRC = 'S' AND CHANGE_TYPE IN ('주문취소복원', '반품복원', '교환취소복원') THEN CHANGE_QTY ELSE 0 END) RESTORE_QTY,
                       SUM(CASE WHEN SRC = 'S' AND CHANGE_TYPE = '수동조정' THEN CHANGE_QTY ELSE 0 END) ADJUST_QTY,
                       -SUM(CASE WHEN SRC = 'S' AND CHANGE_TYPE = '비판매격리' THEN CHANGE_QTY ELSE 0 END) TO_NONSALE_QTY,
                       SUM(CASE WHEN SRC = 'S' AND CHANGE_TYPE = '비판매정상전환' THEN CHANGE_QTY ELSE 0 END) FROM_NONSALE_QTY,
                       SUM(CASE WHEN SRC = 'N' AND CHANGE_TYPE = '격리' THEN CHANGE_QTY ELSE 0 END) NONSALE_IN_QTY,
                       -SUM(CASE WHEN SRC = 'N' AND CHANGE_TYPE = '정상전환' THEN CHANGE_QTY ELSE 0 END) RELEASE_QTY,
                       -SUM(CASE WHEN SRC = 'N' AND CHANGE_TYPE = '리퍼판매' THEN CHANGE_QTY ELSE 0 END) REFURB_QTY,
                       -SUM(CASE WHEN SRC = 'N' AND CHANGE_TYPE = '폐기' THEN CHANGE_QTY ELSE 0 END) DISPOSE_QTY,
                       SUM(CASE WHEN SRC = 'N' AND CHANGE_TYPE = '수량정정' THEN CHANGE_QTY ELSE 0 END) NONSALE_FIX_QTY,
                       SUM(CASE WHEN SRC = 'N' THEN CHANGE_QTY ELSE 0 END) NONSALE_CHANGE
                  FROM (SELECT DATE(H.OCCURRED_AT) STAT_DATE, H.PRODUCT_ID, H.OPTION_SEQ, 'S' SRC, H.CHANGE_TYPE, H.CHANGE_QTY
                          FROM PRODUCT_HISTORY H WHERE H.HISTORY_TYPE = '재고'
                        UNION ALL
                        SELECT DATE(X.OCCURRED_AT), S.PRODUCT_ID, S.OPTION_SEQ, 'N', X.CHANGE_TYPE, X.CHANGE_QTY
                          FROM NONSALE_STOCK_HISTORY X JOIN NONSALE_STOCK S ON S.NONSALE_STOCK_ID = X.NONSALE_STOCK_ID) AS dt1
                 GROUP BY STAT_DATE, PRODUCT_ID, OPTION_SEQ) AS G) AS dt2;
DROP TABLE IF EXISTS MV_DAILY_STOCK;
CREATE TABLE MV_DAILY_STOCK ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_as_cs AS SELECT * FROM MV_DAILY_STOCK__SRC;

-- 통계 뷰 V_PRODUCT_SALES
CREATE OR REPLACE VIEW V_PRODUCT_SALES AS
SELECT S.SALES_DATE, S.PRODUCT_ID, S.OPTION_SEQ, S.ORDER_CHANNEL,
       PR.PRODUCT_CODE, PR.PRODUCT_NAME, PO.OPTION_CODE, PO.STOCK_QTY,
       SUB.CATEGORY_NAME SUB_CATEGORY, IFNULL(TOP.CATEGORY_NAME, SUB.CATEGORY_NAME) TOP_CATEGORY,
       S.PAID_QTY, S.PAID_AMOUNT, S.REFUND_QTY, S.CANCEL_QTY, S.RETURN_QTY, S.REFUND_AMOUNT,
       S.LIST_DISCOUNT, S.COUPON_DISCOUNT, S.GRADE_DISCOUNT,
       S.PAID_QTY - S.REFUND_QTY NET_QTY, S.PAID_AMOUNT - S.REFUND_AMOUNT NET_AMOUNT,
       S.PAID_COST - S.REFUND_COST NET_COST, (S.PAID_AMOUNT - S.REFUND_AMOUNT) - (S.PAID_COST - S.REFUND_COST) PROFIT
  FROM MV_DAILY_PRODUCT_SALES S
  JOIN PRODUCT PR ON PR.PRODUCT_ID = S.PRODUCT_ID
  JOIN PRODUCT_OPTION PO ON PO.PRODUCT_ID = S.PRODUCT_ID AND PO.OPTION_SEQ = S.OPTION_SEQ
  JOIN CATEGORY SUB ON SUB.CATEGORY_ID = PR.CATEGORY_ID
  LEFT JOIN CATEGORY TOP ON TOP.CATEGORY_ID = SUB.PARENT_CATEGORY_ID;

-- 통계 뷰 V_TODAY_SUMMARY
CREATE OR REPLACE VIEW V_TODAY_SUMMARY AS
SELECT X.*, X.PAY_AMOUNT - X.REFUND_AMOUNT NET_SALES
  FROM (SELECT FN_STATS_BASE_DATE() BASE_DATE,
         (SELECT IFNULL(SUM(D.PAY_AMOUNT), 0) FROM PAYMENT_DETAIL D
           WHERE D.APPROVAL_STATUS = '승인' AND D.PAY_PURPOSE = '주문결제' AND DATE(D.APPROVED_AT) = FN_STATS_BASE_DATE()) PAY_AMOUNT,
         (SELECT COUNT(*) FROM PAYMENT P WHERE DATE(P.PAID_AT) = FN_STATS_BASE_DATE()) PAY_COUNT,
         (SELECT IFNULL(SUM(C.CANCEL_AMOUNT), 0) FROM PAYMENT_CANCEL C JOIN PAYMENT_DETAIL D ON D.PAYMENT_DETAIL_ID = C.PAYMENT_DETAIL_ID
           WHERE C.CANCEL_STATUS = '완료' AND C.CANCEL_TYPE = '주문취소' AND D.PAY_PURPOSE = '주문결제' AND DATE(C.CANCELED_AT) = FN_STATS_BASE_DATE()) REFUND_AMOUNT,
         (SELECT COUNT(*) FROM CLAIM WHERE CLAIM_TYPE = '취소' AND DATE(REQUESTED_AT) = FN_STATS_BASE_DATE()) CANCEL_REQUESTS,
         (SELECT COUNT(*) FROM CLAIM WHERE CLAIM_TYPE = '교환' AND DATE(REQUESTED_AT) = FN_STATS_BASE_DATE()) EXCHANGE_REQUESTS,
         (SELECT COUNT(*) FROM CLAIM WHERE CLAIM_TYPE = '반품' AND DATE(REQUESTED_AT) = FN_STATS_BASE_DATE()) RETURN_REQUESTS,
         (SELECT COUNT(*) FROM DISPATCH WHERE SHIPMENT_TYPE IN ('출고', '재발송') AND DATE(SHIPPED_AT) = FN_STATS_BASE_DATE()) SHIPPED_COUNT,
         (SELECT COUNT(*) FROM DISPATCH WHERE SHIPMENT_TYPE IN ('출고', '재발송') AND DATE(DELIVERED_AT) = FN_STATS_BASE_DATE()) DELIVERED_COUNT,
         (SELECT COUNT(*) FROM DELIVERY_PROBLEM WHERE DATE(OCCURRED_AT) = FN_STATS_BASE_DATE()) NEW_PROBLEMS,
         (SELECT COUNT(*) FROM DELIVERY_PROBLEM WHERE PROBLEM_STATUS NOT IN ('해결', '취소')) OPEN_PROBLEMS,
         (SELECT COUNT(*) FROM DELIVERY_PROBLEM P   -- 기한 지남: 정한 다음 시각, 없으면 아직 안 한 첫 필수 단계 기한 (관리자 배송 문제 화면과 같은 기준, 2026-12-22)
           WHERE P.PROBLEM_STATUS NOT IN ('해결', '취소')
             AND IFNULL(P.NEXT_ACTION_AT, (SELECT P.OCCURRED_AT + INTERVAL X.DUE_HOURS HOUR FROM DELIVERY_PROBLEM_STEP X
                                            WHERE X.PROBLEM_TYPE_CODE = P.PROBLEM_TYPE_CODE AND X.REQUIRED_YN = 'Y'
                                              AND NOT EXISTS (SELECT 1 FROM SHIPMENT_HISTORY H WHERE H.DELIVERY_PROBLEM_ID = P.DELIVERY_PROBLEM_ID AND H.ACTION_TYPE = X.ACTION_TYPE)
                                            ORDER BY X.STEP_NO LIMIT 1)) < FN_STATS_NOW()) OVERDUE_PROBLEMS
          ) X;

-- V_HOURLY_PAYMENT: 손으로 옮김 (04_stats_manual.sql)

-- 통계 뷰 V_CART_PRODUCT
CREATE OR REPLACE VIEW V_CART_PRODUCT AS
SELECT C.PRODUCT_ID, C.OPTION_SEQ, PR.PRODUCT_NAME, PO.OPTION_CODE,
       SUM(C.QUANTITY) CART_QTY, COUNT(*) CART_PEOPLE
  FROM CART C JOIN PRODUCT PR ON PR.PRODUCT_ID = C.PRODUCT_ID
  JOIN PRODUCT_OPTION PO ON PO.PRODUCT_ID = C.PRODUCT_ID AND PO.OPTION_SEQ = C.OPTION_SEQ
 GROUP BY C.PRODUCT_ID, C.OPTION_SEQ, PR.PRODUCT_NAME, PO.OPTION_CODE;

-- 통계 뷰 V_OPEN_DELIVERY_PROBLEM
CREATE OR REPLACE VIEW V_OPEN_DELIVERY_PROBLEM AS
SELECT T.CATEGORY, T.PROBLEM_TYPE_NAME, P.PROBLEM_STATUS,
       COUNT(*) OPEN_COUNT, MIN(P.OCCURRED_AT) OLDEST_AT,
       SUM(CASE WHEN P.NEXT_ACTION_AT < FN_STATS_NOW() THEN 1 ELSE 0 END) OVERDUE_COUNT
  FROM DELIVERY_PROBLEM P JOIN DELIVERY_PROBLEM_TYPE T ON T.PROBLEM_TYPE_CODE = P.PROBLEM_TYPE_CODE
 WHERE P.PROBLEM_STATUS NOT IN ('해결', '취소')
 GROUP BY T.CATEGORY, T.PROBLEM_TYPE_NAME, P.PROBLEM_STATUS;

-- 통계 뷰 V_DAILY_PROFIT
CREATE OR REPLACE VIEW V_DAILY_PROFIT AS
SELECT D.SALES_DATE, IFNULL(S.NET_SALES, 0) NET_SALES, IFNULL(C.SALES_COST, 0) SALES_COST, IFNULL(X.OTHER_COST_AMOUNT, 0) OTHER_COST_AMOUNT,
       IFNULL(S.NET_SALES, 0) - IFNULL(C.SALES_COST, 0) - IFNULL(X.OTHER_COST_AMOUNT, 0) PROFIT
  FROM (SELECT SALES_DATE FROM MV_DAILY_SALES UNION SELECT SALES_DATE FROM MV_DAILY_PRODUCT_SALES UNION SELECT COST_DATE FROM MV_DAILY_COST) D
  LEFT JOIN (SELECT SALES_DATE, SUM(NET_SALES) NET_SALES FROM MV_DAILY_SALES GROUP BY SALES_DATE) S ON S.SALES_DATE = D.SALES_DATE
  LEFT JOIN (SELECT SALES_DATE, SUM(PAID_COST) - SUM(REFUND_COST) SALES_COST FROM MV_DAILY_PRODUCT_SALES GROUP BY SALES_DATE) C ON C.SALES_DATE = D.SALES_DATE
  LEFT JOIN (SELECT COST_DATE, SUM(AMOUNT) OTHER_COST_AMOUNT FROM MV_DAILY_COST GROUP BY COST_DATE) X ON X.COST_DATE = D.SALES_DATE;

-- 통계 뷰 V_MONTHLY_MEMBER
CREATE OR REPLACE VIEW V_MONTHLY_MEMBER AS
WITH CM AS (
    SELECT CAST(DATE_FORMAT(SALES_DATE, '%Y-%m-01') AS DATE) SALES_MONTH, GRADE_NAME, MEMBER_ID, SUM(ORDER_COUNT) OC, SUM(ORDER_AMOUNT) OA, SUM(FIRST_ORDER_COUNT) FC
      FROM MV_DAILY_MEMBER_SALES GROUP BY CAST(DATE_FORMAT(SALES_DATE, '%Y-%m-01') AS DATE), GRADE_NAME, MEMBER_ID
    UNION ALL
    SELECT CAST(DATE_FORMAT(SALES_DATE, '%Y-%m-01') AS DATE), '전체', MEMBER_ID, SUM(ORDER_COUNT), SUM(ORDER_AMOUNT), SUM(FIRST_ORDER_COUNT)
      FROM MV_DAILY_MEMBER_SALES GROUP BY CAST(DATE_FORMAT(SALES_DATE, '%Y-%m-01') AS DATE), MEMBER_ID),
G AS (
    SELECT SALES_MONTH, GRADE_NAME, SUM(CASE WHEN OC > 0 THEN 1 ELSE 0 END) BUYERS, SUM(CASE WHEN FC > 0 THEN 1 ELSE 0 END) NEW_BUYERS,
           SUM(CASE WHEN OC >= 2 THEN 1 ELSE 0 END) REPEAT_BUYERS, SUM(OC) ORDER_COUNT, SUM(OA) ORDER_AMOUNT
      FROM CM GROUP BY SALES_MONTH, GRADE_NAME),
GM AS (SELECT CAST(DATE_FORMAT(SALES_DATE, '%Y-%m-01') AS DATE) SALES_MONTH, SUM(ORDER_COUNT) GOC, SUM(ORDER_AMOUNT) GOA FROM MV_DAILY_GUEST_ORDERS GROUP BY CAST(DATE_FORMAT(SALES_DATE, '%Y-%m-01') AS DATE)),
A AS (SELECT G.*, CASE WHEN G.GRADE_NAME = '전체' THEN IFNULL(GM.GOC, 0) ELSE 0 END GOC, CASE WHEN G.GRADE_NAME = '전체' THEN IFNULL(GM.GOA, 0) ELSE 0 END GOA
        FROM G LEFT JOIN GM ON GM.SALES_MONTH = G.SALES_MONTH
      UNION ALL
      SELECT GM.SALES_MONTH, '전체', 0, 0, 0, 0, 0, GM.GOC, GM.GOA FROM GM WHERE NOT EXISTS (SELECT 1 FROM G WHERE G.SALES_MONTH = GM.SALES_MONTH))
SELECT SALES_MONTH, GRADE_NAME, BUYERS, NEW_BUYERS, BUYERS - NEW_BUYERS RETURNING_BUYERS, REPEAT_BUYERS,
       ROUND(REPEAT_BUYERS * 100 / NULLIF(BUYERS, 0), 2) REPEAT_RATE, ORDER_COUNT MEMBER_ORDER_COUNT, ORDER_AMOUNT MEMBER_ORDER_AMOUNT,
       GOC GUEST_ORDER_COUNT, GOA GUEST_ORDER_AMOUNT, ORDER_COUNT + GOC TOTAL_ORDER_COUNT, ORDER_AMOUNT + GOA TOTAL_ORDER_AMOUNT,
       ROUND((ORDER_AMOUNT + GOA) / NULLIF(ORDER_COUNT + GOC, 0)) AVG_ORDER_VALUE
  FROM A WHERE BUYERS > 0 OR GOC > 0;

-- V_MEMBER_SALES: 손으로 옮김 (04_stats_manual.sql)

-- 통계 뷰 V_CART_CONVERSION
CREATE OR REPLACE VIEW V_CART_CONVERSION AS
SELECT X.PRODUCT_ID, X.OPTION_SEQ, PR.PRODUCT_NAME, PO.OPTION_CODE, X.ADD_MEMBERS, X.ORDER_MEMBERS, X.ADD_MEMBERS - X.ORDER_MEMBERS ABANDON_MEMBERS,
       ROUND(X.ORDER_MEMBERS * 100 / NULLIF(X.ADD_MEMBERS, 0), 2) CONVERSION_RATE
  FROM (SELECT PRODUCT_ID, OPTION_SEQ, COUNT(DISTINCT MEMBER_ID) ADD_MEMBERS, COUNT(DISTINCT CASE WHEN CONVERTED_YN = 'Y' THEN MEMBER_ID END) ORDER_MEMBERS
          FROM MV_DAILY_CART_CONVERSION
         WHERE ADD_DATE BETWEEN FN_STATS_BASE_DATE() - INTERVAL 37 DAY AND FN_STATS_BASE_DATE() - INTERVAL 7 DAY
         GROUP BY PRODUCT_ID, OPTION_SEQ) X
  JOIN PRODUCT PR ON PR.PRODUCT_ID = X.PRODUCT_ID
  JOIN PRODUCT_OPTION PO ON PO.PRODUCT_ID = X.PRODUCT_ID AND PO.OPTION_SEQ = X.OPTION_SEQ;

-- V_STATS_REFRESH_STATUS: 손으로 옮김 (04_stats_manual.sql)

-- 통계 뷰 V_CLAIM_PROGRESS
CREATE OR REPLACE VIEW V_CLAIM_PROGRESS AS
WITH S AS (
    SELECT C.CLAIM_ID, C.ORDER_NO, C.ORDER_CODE, C.CLAIM_TYPE, C.CLAIM_QTY, C.CLAIM_STATUS, C.REQUESTED_AT, C.RECEIVED_AT,
           (SELECT CASE WHEN COUNT(*) = 0 THEN NULL
                        WHEN SUM(CASE WHEN X.INSPECTION_STATUS = '검수중' THEN 1 ELSE 0 END) > 0 OR SUM(X.INSPECTED_QTY) < C.CLAIM_QTY THEN '검수중'
                        WHEN COUNT(DISTINCT X.INSPECTION_RESULT) = 1 THEN MAX(X.INSPECTION_RESULT) ELSE '일부불량' END
              FROM CLAIM_INSPECTION X WHERE X.CLAIM_ID = C.CLAIM_ID) INSPECTION_RESULT,
           (SELECT MAX(CASE D.SHIPMENT_STATUS WHEN '배송완료' THEN 4 WHEN '배송중' THEN 3 WHEN '배송실패' THEN 1 ELSE 2 END)
              FROM DISPATCH_ITEM I JOIN DISPATCH D ON D.DISPATCH_ID = I.DISPATCH_ID
             WHERE I.CLAIM_ID = C.CLAIM_ID AND D.SHIPMENT_TYPE = '회수' AND D.SHIPMENT_STATUS <> '배송취소') PICKUP_RANK,
           (SELECT MAX(CASE D.SHIPMENT_STATUS WHEN '배송완료' THEN 4 WHEN '배송중' THEN 3 WHEN '배송실패' THEN 1 ELSE 2 END)
              FROM DISPATCH_ITEM I JOIN DISPATCH D ON D.DISPATCH_ID = I.DISPATCH_ID
             WHERE I.CLAIM_ID = C.CLAIM_ID AND D.SHIPMENT_TYPE = '재발송' AND D.SHIPMENT_STATUS <> '배송취소') EXCHANGE_RANK,
           (SELECT MAX(CASE P.CANCEL_STATUS WHEN '완료' THEN 3 WHEN '실패' THEN 1 ELSE 2 END)
              FROM PAYMENT_CANCEL P WHERE P.CLAIM_ID = C.CLAIM_ID) REFUND_RANK
      FROM CLAIM C)
SELECT S.CLAIM_ID, S.ORDER_NO, S.ORDER_CODE, S.CLAIM_TYPE, S.CLAIM_QTY, S.CLAIM_STATUS, S.REQUESTED_AT,
       CASE WHEN S.PICKUP_RANK = 4 OR S.RECEIVED_AT IS NOT NULL THEN '회수완료' WHEN S.PICKUP_RANK = 3 THEN '회수중'
            WHEN S.PICKUP_RANK = 2 THEN '회수준비' WHEN S.PICKUP_RANK = 1 THEN '회수실패' ELSE '없음' END PICKUP_STAGE,
       CASE WHEN S.INSPECTION_RESULT IS NOT NULL THEN S.INSPECTION_RESULT
            WHEN S.PICKUP_RANK = 4 OR S.RECEIVED_AT IS NOT NULL THEN '검수전' ELSE '없음' END INSPECTION_STAGE,
       CASE S.REFUND_RANK WHEN 3 THEN '환불완료' WHEN 2 THEN '환불처리중' WHEN 1 THEN '환불실패' ELSE '없음' END REFUND_STAGE,
       CASE S.EXCHANGE_RANK WHEN 4 THEN '교환상품배송완료' WHEN 3 THEN '교환상품배송중' WHEN 2 THEN '교환상품준비' WHEN 1 THEN '교환상품배송실패' ELSE '없음' END EXCHANGE_STAGE,
       CASE WHEN S.CLAIM_STATUS IN ('완료', '거절', '철회') THEN S.CLAIM_STATUS
            WHEN IFNULL(S.CLAIM_STATUS, '접수') = '접수' THEN '신청'
            WHEN S.CLAIM_TYPE = '교환' AND S.EXCHANGE_RANK IS NOT NULL
                 THEN CASE S.EXCHANGE_RANK WHEN 4 THEN '교환상품배송완료' WHEN 3 THEN '교환상품배송중' WHEN 2 THEN '교환상품준비' ELSE '교환상품배송실패' END
            WHEN S.REFUND_RANK IS NOT NULL THEN CASE S.REFUND_RANK WHEN 3 THEN '환불완료' WHEN 2 THEN '환불처리중' ELSE '환불실패' END
            WHEN S.PICKUP_RANK = 4 OR S.RECEIVED_AT IS NOT NULL THEN CASE WHEN IFNULL(S.INSPECTION_RESULT, '검수중') = '검수중' THEN '검수중' ELSE '검수완료' END
            WHEN S.PICKUP_RANK IN (2, 3) THEN '회수중'
            WHEN S.PICKUP_RANK = 1 THEN '회수실패'
            ELSE '승인' END CURRENT_STAGE
  FROM S;

-- V_OPS_ALERT: 손으로 옮김 (04_stats_manual.sql)

-- 회원 뷰 V_DORMANT_TARGET
CREATE OR REPLACE VIEW V_DORMANT_TARGET AS
SELECT MEMBER_ID, IFNULL(LAST_LOGIN_AT, JOINED_AT) BASIS_AT, DATE_ADD(IFNULL(LAST_LOGIN_AT, JOINED_AT), INTERVAL (6) MONTH) DORMANT_DUE_AT, DORMANT_NOTICE_AT
  FROM MEMBER WHERE MEMBER_STATUS = '정상';

-- 배송 뷰 V_DELIVERY_PROBLEM_PROGRESS
CREATE OR REPLACE VIEW V_DELIVERY_PROBLEM_PROGRESS AS
WITH X AS (
    SELECT P.DELIVERY_PROBLEM_ID, P.DISPATCH_ID, P.PROBLEM_TYPE_CODE, P.PROBLEM_STATUS, P.OCCURRED_AT, P.NEXT_ACTION_AT, P.ADMIN_ID,
           (SELECT COUNT(*) FROM DELIVERY_PROBLEM_STEP S WHERE S.PROBLEM_TYPE_CODE = P.PROBLEM_TYPE_CODE AND S.REQUIRED_YN = 'Y') REQUIRED_STEPS,
           (SELECT COUNT(*) FROM DELIVERY_PROBLEM_STEP S WHERE S.PROBLEM_TYPE_CODE = P.PROBLEM_TYPE_CODE AND S.REQUIRED_YN = 'Y'
               AND EXISTS (SELECT 1 FROM SHIPMENT_HISTORY H WHERE H.DELIVERY_PROBLEM_ID = P.DELIVERY_PROBLEM_ID AND H.ACTION_TYPE = S.ACTION_TYPE)) DONE_STEPS,
           (SELECT MIN(S.STEP_NO) FROM DELIVERY_PROBLEM_STEP S WHERE S.PROBLEM_TYPE_CODE = P.PROBLEM_TYPE_CODE AND S.REQUIRED_YN = 'Y'
               AND NOT EXISTS (SELECT 1 FROM SHIPMENT_HISTORY H WHERE H.DELIVERY_PROBLEM_ID = P.DELIVERY_PROBLEM_ID AND H.ACTION_TYPE = S.ACTION_TYPE)) NEXT_STEP_NO,
           (SELECT MAX(H.OCCURRED_AT) FROM SHIPMENT_HISTORY H WHERE H.DELIVERY_PROBLEM_ID = P.DELIVERY_PROBLEM_ID AND H.ACTION_TYPE = '상태변경') STATUS_CHANGED_AT
      FROM DELIVERY_PROBLEM P)
SELECT X.DELIVERY_PROBLEM_ID, X.DISPATCH_ID, T.CATEGORY, T.PROBLEM_TYPE_NAME, X.PROBLEM_STATUS, X.OCCURRED_AT, X.ADMIN_ID,
       X.REQUIRED_STEPS, X.DONE_STEPS, X.NEXT_STEP_NO, NS.ACTION_TYPE NEXT_ACTION, NS.GUIDE NEXT_GUIDE,
       X.OCCURRED_AT + INTERVAL NS.DUE_HOURS HOUR NEXT_DUE_AT,
       CASE WHEN X.PROBLEM_STATUS NOT IN ('해결', '취소') AND X.OCCURRED_AT + INTERVAL NS.DUE_HOURS HOUR < NOW() THEN 'Y' ELSE 'N' END OVERDUE_YN,
       X.NEXT_ACTION_AT, X.STATUS_CHANGED_AT
  FROM X JOIN DELIVERY_PROBLEM_TYPE T ON T.PROBLEM_TYPE_CODE = X.PROBLEM_TYPE_CODE
  LEFT JOIN DELIVERY_PROBLEM_STEP NS ON NS.PROBLEM_TYPE_CODE = X.PROBLEM_TYPE_CODE AND NS.STEP_NO = X.NEXT_STEP_NO;

-- 배송 뷰 V_DISPATCH_TRACKING
CREATE OR REPLACE VIEW V_DISPATCH_TRACKING AS
SELECT S.DISPATCH_ID, S.SHIPMENT_ID, S.SHIPMENT_TYPE, S.DELIVERY_METHOD, S.SHIPMENT_STATUS,
       C.CARRIER_NAME, C.CS_PHONE, S.TRACKING_NO, REPLACE(C.TRACKING_URL_TEMPLATE, '{운송장번호}', S.TRACKING_NO) TRACKING_URL,
       S.SHIPPED_AT, S.DELIVERED_AT,
       L.CARRIER_STEP LAST_STEP, L.CARRIER_LOCATION LAST_LOCATION, L.OCCURRED_AT LAST_AT,
       K.COURIER_NAME, K.COURIER_PHONE, K.VEHICLE_NO, K.OCCURRED_AT COURIER_AT
  FROM DISPATCH S
  LEFT JOIN CARRIER C ON C.CARRIER_CODE = S.CARRIER_CODE
  LEFT JOIN (SELECT H.*, ROW_NUMBER() OVER (PARTITION BY H.DISPATCH_ID ORDER BY H.OCCURRED_AT DESC, H.SHIPMENT_HISTORY_ID DESC) RN
               FROM SHIPMENT_HISTORY H WHERE H.SOURCE = '택배사조회') L ON L.DISPATCH_ID = S.DISPATCH_ID AND L.RN = 1
  LEFT JOIN (SELECT H.*, ROW_NUMBER() OVER (PARTITION BY H.DISPATCH_ID ORDER BY H.OCCURRED_AT DESC, H.SHIPMENT_HISTORY_ID DESC) RN
               FROM SHIPMENT_HISTORY H WHERE H.COURIER_NAME IS NOT NULL OR H.COURIER_PHONE IS NOT NULL OR H.VEHICLE_NO IS NOT NULL) K ON K.DISPATCH_ID = S.DISPATCH_ID AND K.RN = 1;

-- 영역 사이 뷰 V_MEMBER_GRADE_BASIS
CREATE OR REPLACE VIEW V_MEMBER_GRADE_BASIS AS
WITH G AS (SELECT GRADE_ID, GRADE_NAME, GRADE_LEVEL, EVAL_MONTHS, UPGRADE_AMOUNT FROM MEMBER_GRADE WHERE GRADE_STATUS = '사용'),
A AS (
    SELECT M.MEMBER_ID, G.GRADE_ID, G.GRADE_NAME, G.GRADE_LEVEL, G.UPGRADE_AMOUNT,
           IFNULL(SUM(ROUND(D.ITEM_PAY_AMOUNT * (D.QUANTITY - D.CANCELED_QTY - D.RETURNED_QTY) / D.QUANTITY)), 0) AMT
      FROM MEMBER M CROSS JOIN G
      LEFT JOIN ORDERS O ON O.MEMBER_ID = M.MEMBER_ID
      LEFT JOIN ORDER_DETAIL D ON D.ORDER_NO = O.ORDER_NO AND D.ITEM_CONFIRMED_AT >= DATE_ADD(CURDATE(), INTERVAL (-G.EVAL_MONTHS) MONTH)
     WHERE M.MEMBER_STATUS <> '탈퇴'
     GROUP BY M.MEMBER_ID, G.GRADE_ID, G.GRADE_NAME, G.GRADE_LEVEL, G.UPGRADE_AMOUNT),
B AS (SELECT A.*, MAX(CASE WHEN AMT >= UPGRADE_AMOUNT THEN GRADE_LEVEL END) OVER (PARTITION BY MEMBER_ID) QL FROM A),
N AS (SELECT B.*, ROW_NUMBER() OVER (PARTITION BY MEMBER_ID ORDER BY GRADE_LEVEL) RN FROM B WHERE GRADE_LEVEL > IFNULL(QL, 0))
SELECT M.MEMBER_ID, CG.GRADE_NAME CURRENT_GRADE_NAME, Q.GRADE_ID QUALIFIED_GRADE_ID, Q.GRADE_NAME QUALIFIED_GRADE_NAME,
       CASE WHEN Q.GRADE_ID IS NOT NULL AND Q.GRADE_ID <> M.GRADE_ID THEN 'Y' ELSE 'N' END CHANGE_NEEDED_YN,
       NX.GRADE_NAME NEXT_GRADE_NAME, NX.AMT NEXT_GRADE_AMOUNT, NX.UPGRADE_AMOUNT - NX.AMT NEXT_GRADE_REMAINING
  FROM MEMBER M JOIN MEMBER_GRADE CG ON CG.GRADE_ID = M.GRADE_ID
  LEFT JOIN B Q ON Q.MEMBER_ID = M.MEMBER_ID AND Q.GRADE_LEVEL = Q.QL
  LEFT JOIN N NX ON NX.MEMBER_ID = M.MEMBER_ID AND NX.RN = 1
 WHERE M.MEMBER_STATUS <> '탈퇴';

-- 영역 사이 뷰 V_ORDER_LOOKUP
CREATE OR REPLACE VIEW V_ORDER_LOOKUP AS
SELECT O.ORDER_NO, T.DISPATCH_ID, O.MEMBER_ID, O.GUEST_ID,
       O.ORDER_STATUS, O.ORDERED_AT, P.PAY_STATUS, P.PAID_AT, O.FINAL_AMOUNT, O.PAYMENT_DUE_AT,
       IF(S.SHIPMENT_ID IS NOT NULL, S.RECEIVER_NAME, O.RECEIVER_NAME) RECEIVER_NAME, REGEXP_REPLACE(IF(S.SHIPMENT_ID IS NOT NULL, S.RECEIVER_PHONE, O.RECEIVER_PHONE), '^(\d{2,3})-?(\d{3,4})-?(\d{4})$', '\1-****-\3') RECEIVER_PHONE_MASKED,
       IF(S.SHIPMENT_ID IS NOT NULL, S.ZIPCODE, O.ZIPCODE) ZIPCODE, IF(S.SHIPMENT_ID IS NOT NULL, S.ROAD_ADDRESS, O.ROAD_ADDRESS) ROAD_ADDRESS,
       IF(S.SHIPMENT_ID IS NOT NULL, S.ADDRESS_DETAIL, O.ADDRESS_DETAIL) ADDRESS_DETAIL, IF(S.SHIPMENT_ID IS NOT NULL, S.RECEIPT_METHOD, O.RECEIPT_METHOD) RECEIPT_METHOD, IFNULL(S.NEW_SHIP_DATE, S.PROMISED_SHIP_DATE) SHIP_DUE_DATE,
       T.SHIPMENT_TYPE, T.SHIPMENT_STATUS, T.CARRIER_NAME, T.TRACKING_NO, T.TRACKING_URL, T.LAST_STEP, T.LAST_AT LAST_STEP_AT, T.SHIPPED_AT, T.DELIVERED_AT
  FROM ORDERS O
  LEFT JOIN PAYMENT P ON P.ORDER_NO = O.ORDER_NO
  LEFT JOIN SHIPMENT S ON S.ORDER_NO = O.ORDER_NO
  LEFT JOIN V_DISPATCH_TRACKING T ON T.SHIPMENT_ID = S.SHIPMENT_ID AND T.SHIPMENT_STATUS <> '배송취소';


-- ── sql/mysql/04_stats_manual.sql
SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs;
-- 통계 손으로 쓴 것: 재귀 CTE·GROUP_CONCAT을 쓰는 뷰 4개 + 요약 표 새로 고침 + 1시간 EVENT
SET SESSION sql_mode = CONCAT(@@SESSION.sql_mode, ',PIPES_AS_CONCAT');

-- 시간대별 결제: 0~23시 목록 (재귀 CTE)
CREATE OR REPLACE VIEW V_HOURLY_PAYMENT AS
SELECT H.HOUR_OF_DAY,
       (SELECT COUNT(*) FROM PAYMENT P WHERE DATE(P.PAID_AT) = FN_STATS_BASE_DATE() AND HOUR(P.PAID_AT) = H.HOUR_OF_DAY) TODAY_COUNT,
       (SELECT COUNT(*) FROM PAYMENT P WHERE P.PAID_AT >= FN_STATS_BASE_DATE() - INTERVAL 7 DAY AND P.PAID_AT < FN_STATS_BASE_DATE()
           AND HOUR(P.PAID_AT) = H.HOUR_OF_DAY) / 7 AVG_7DAYS
  FROM (WITH RECURSIVE HR(N) AS (SELECT 0 UNION ALL SELECT N + 1 FROM HR WHERE N < 23) SELECT N HOUR_OF_DAY FROM HR) H;

-- 회원구매: 마지막 구매 때의 등급 (날짜 내림차순 GROUP_CONCAT의 첫 값)
CREATE OR REPLACE VIEW V_MEMBER_SALES AS
SELECT M.MEMBER_ID, MB.MEMBER_NAME, M.LAST_GRADE_NAME, M.FIRST_PAID_DATE, M.LAST_PAID_DATE, M.ORDER_COUNT, M.ORDER_AMOUNT, M.REFUND_AMOUNT,
       M.ORDER_AMOUNT - M.REFUND_AMOUNT NET_AMOUNT, ROUND(M.ORDER_AMOUNT / NULLIF(M.ORDER_COUNT, 0)) AVG_ORDER_VALUE
  FROM (SELECT MEMBER_ID,
               SUBSTRING_INDEX(GROUP_CONCAT(CASE WHEN ORDER_COUNT > 0 THEN GRADE_NAME END ORDER BY SALES_DATE DESC, GRADE_NAME DESC SEPARATOR '|'), '|', 1) LAST_GRADE_NAME,
               MIN(CASE WHEN ORDER_COUNT > 0 THEN SALES_DATE END) FIRST_PAID_DATE, MAX(CASE WHEN ORDER_COUNT > 0 THEN SALES_DATE END) LAST_PAID_DATE,
               SUM(ORDER_COUNT) ORDER_COUNT, SUM(ORDER_AMOUNT) ORDER_AMOUNT, SUM(REFUND_AMOUNT) REFUND_AMOUNT
          FROM MV_DAILY_MEMBER_SALES GROUP BY MEMBER_ID) M
  JOIN MEMBER MB ON MB.MEMBER_ID = M.MEMBER_ID;

-- 통계갱신현황: 마지막 실패 오류·마지막 실행 상태 (KEEP → 정렬 후 첫 행)
CREATE OR REPLACE VIEW V_STATS_REFRESH_STATUS AS
SELECT FN_STATS_NOW() BASE_AT,
       (SELECT MAX(ENDED_AT) FROM STATS_REFRESH_LOG WHERE RUN_STATUS = '성공') LAST_SUCCESS_AT,
       (SELECT MAX(DATA_AS_OF) FROM STATS_REFRESH_LOG WHERE RUN_STATUS = '성공') DATA_AS_OF,
       (SELECT RUN_STATUS FROM STATS_REFRESH_LOG ORDER BY STARTED_AT DESC, REFRESH_LOG_ID DESC LIMIT 1) LAST_RUN_STATUS,
       (SELECT MAX(ENDED_AT) FROM STATS_REFRESH_LOG WHERE RUN_STATUS = '실패') LAST_FAILED_AT,
       (SELECT ERROR_CODE FROM STATS_REFRESH_LOG WHERE RUN_STATUS = '실패' ORDER BY ENDED_AT DESC, REFRESH_LOG_ID DESC LIMIT 1) LAST_ERROR_CODE,
       CAST(CASE WHEN (SELECT RUN_STATUS FROM STATS_REFRESH_LOG ORDER BY STARTED_AT DESC, REFRESH_LOG_ID DESC LIMIT 1) = '실패' THEN 'Y' ELSE 'N' END AS CHAR(1)) SHOWING_OLD_YN,
       CAST(CASE WHEN (SELECT MAX(DATA_AS_OF) FROM STATS_REFRESH_LOG WHERE RUN_STATUS = '성공') IS NULL
                   OR (SELECT MAX(DATA_AS_OF) FROM STATS_REFRESH_LOG WHERE RUN_STATUS = '성공') < FN_STATS_NOW() - INTERVAL 2 HOUR THEN 'Y' ELSE 'N' END AS CHAR(1)) DELAYED_YN;

-- 운영이상현황: 이상 종류 12개 목록 (UNION ALL)
CREATE OR REPLACE VIEW V_OPS_ALERT AS
WITH N AS (SELECT FN_STATS_NOW() NOW_AT, DATE(FN_STATS_NOW()) TODAY ),
A AS (
    
    SELECT '결제승인응답없음' ALERT_TYPE, 1 SORT_NO, D.CREATED_AT OLDEST_AT
      FROM PAYMENT_DETAIL D, N WHERE D.APPROVAL_STATUS = '승인요청' AND D.CREATED_AT < N.NOW_AT - INTERVAL 10 MINUTE
    UNION ALL
    
    SELECT '결제실패', 2, D.UPDATED_AT FROM PAYMENT_DETAIL D, N WHERE D.APPROVAL_STATUS = '실패' AND D.UPDATED_AT >= N.NOW_AT - INTERVAL 1 DAY
    UNION ALL
    
    SELECT 'PG알림처리실패', 3, W.CREATED_AT FROM PG_WEBHOOK_EVENT W WHERE W.PROCESS_STATUS = '실패'
    UNION ALL
    
    SELECT '환불지연', 4, C.CREATED_AT FROM PAYMENT_CANCEL C, N
     WHERE (C.CANCEL_STATUS IN ('요청', '처리중') AND C.CREATED_AT < N.NOW_AT - INTERVAL 3 DAY)
        OR (C.CANCEL_STATUS = '실패'   -- 다시 시도한 환불이 실패가 아니면 풀린 것 (주문관리 '환불지연' 탭과 같은 기준)
            AND NOT EXISTS (SELECT 1 FROM PAYMENT_CANCEL G WHERE G.PAYMENT_DETAIL_ID = C.PAYMENT_DETAIL_ID AND G.CLAIM_ID <=> C.CLAIM_ID
                               AND G.PAYMENT_CANCEL_ID > C.PAYMENT_CANCEL_ID AND G.CANCEL_STATUS <> '실패'))
    UNION ALL
    
    SELECT '배송누락', 5, P.PAID_AT FROM PAYMENT P
     WHERE P.PAID_AT IS NOT NULL AND NOT EXISTS (SELECT 1 FROM SHIPMENT S WHERE S.ORDER_NO = P.ORDER_NO)
    UNION ALL
    
    SELECT '출고지연', 6, CAST(IFNULL(S.NEW_SHIP_DATE, S.PROMISED_SHIP_DATE) AS DATE) FROM SHIPMENT S JOIN ORDERS O ON O.ORDER_NO = S.ORDER_NO, N
     WHERE O.ORDER_STATUS IN ('상품준비중') AND IFNULL(S.NEW_SHIP_DATE, S.PROMISED_SHIP_DATE) < N.TODAY
       AND NOT EXISTS (SELECT 1 FROM DISPATCH D WHERE D.SHIPMENT_ID = S.SHIPMENT_ID AND D.SHIPMENT_TYPE = '출고' AND D.SHIPPED_AT IS NOT NULL)
    UNION ALL
    
    SELECT '클레임접수지연', 7, C.REQUESTED_AT FROM CLAIM C, N WHERE C.CLAIM_STATUS = '접수' AND C.REQUESTED_AT < N.NOW_AT - INTERVAL 2 DAY
    UNION ALL
    
    SELECT '회수기한초과', 8, CAST(C.RETURN_DUE_DATE AS DATE) FROM CLAIM C, N
     WHERE C.CLAIM_STATUS IN ('승인', '회수중') AND C.RETURN_DUE_DATE < N.TODAY AND C.RECEIVED_AT IS NULL
    UNION ALL
    
    SELECT '계좌인증실패', 9, V.UPDATED_AT FROM ACCOUNT_VERIFICATION V, N WHERE V.VERIFY_STATUS IN ('실패', '만료') AND V.UPDATED_AT >= N.NOW_AT - INTERVAL 1 DAY
    UNION ALL
    
    SELECT '알림결과미확정', 11, N2.REQUESTED_AT FROM NOTIFICATION N2, N WHERE N2.SEND_STATUS IN ('확인필요', '접수') AND N2.REQUESTED_AT < N.NOW_AT - INTERVAL 30 MINUTE
    UNION ALL
    
    SELECT '알림최종실패', 12, N2.COMPLETED_AT FROM NOTIFICATION N2, N
     WHERE N2.SEND_STATUS = '실패' AND N2.COMPLETED_AT >= N.NOW_AT - INTERVAL 7 DAY
       AND (N2.FAIL_KIND = '영구' OR N2.RETRY_NO >= 3 OR N2.REQUESTED_AT < N.NOW_AT - INTERVAL 1 DAY)
       AND NOT EXISTS (SELECT 1 FROM NOTIFICATION R WHERE R.RETRY_OF_ID = N2.NOTIFICATION_ID)
    UNION ALL
    
    SELECT '통계갱신지연', 10, R.DATA_AS_OF FROM V_STATS_REFRESH_STATUS R WHERE R.DELAYED_YN = 'Y' OR R.SHOWING_OLD_YN = 'Y'
),
T AS (SELECT '결제승인응답없음' ALERT_TYPE, 1 SORT_NO UNION ALL SELECT '결제실패', 2 UNION ALL SELECT 'PG알림처리실패', 3 UNION ALL SELECT '환불지연', 4
      UNION ALL SELECT '배송누락', 5 UNION ALL SELECT '출고지연', 6 UNION ALL SELECT '클레임접수지연', 7 UNION ALL SELECT '회수기한초과', 8
      UNION ALL SELECT '계좌인증실패', 9 UNION ALL SELECT '통계갱신지연', 10 UNION ALL SELECT '알림결과미확정', 11 UNION ALL SELECT '알림최종실패', 12)
SELECT T.ALERT_TYPE, T.SORT_NO, COUNT(A.ALERT_TYPE) ALERT_COUNT, MIN(A.OLDEST_AT) OLDEST_AT
  FROM T LEFT JOIN A ON A.ALERT_TYPE = T.ALERT_TYPE
 GROUP BY T.ALERT_TYPE, T.SORT_NO;

-- 통계 요약 표 13개 새로 고침: 한 트랜잭션에서 지우고 다시 채움 → 보는 사람은 늘 이전 또는 새 결과 전체만 봄
--   통계갱신이력: 시작 행을 먼저 커밋하고 끝나면 성공·실패로 고침
DELIMITER //
DROP PROCEDURE IF EXISTS PR_REFRESH_STATS//
CREATE PROCEDURE PR_REFRESH_STATS(p_job_name VARCHAR(50))
BEGIN
    DECLARE v_id BIGINT; DECLARE v_start DATETIME DEFAULT NOW(); DECLARE v_rows, v_n BIGINT DEFAULT 0;
    DECLARE v_code VARCHAR(100); DECLARE v_msg VARCHAR(2000);
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_code = RETURNED_SQLSTATE, v_msg = MESSAGE_TEXT;
        ROLLBACK;
        UPDATE STATS_REFRESH_LOG SET ENDED_AT = NOW(), RUN_STATUS = '실패', ERROR_CODE = v_code, ERROR_MESSAGE = SUBSTRING(v_msg, 1, 2000) WHERE REFRESH_LOG_ID = v_id;
        COMMIT;
        SET v_msg = SUBSTRING(v_msg, 1, 128); RESIGNAL SET MESSAGE_TEXT = v_msg;
    END;
    SET v_id = NEXTVAL('SEQ_STATS_REFRESH_LOG');
    INSERT INTO STATS_REFRESH_LOG (REFRESH_LOG_ID, JOB_NAME, MVIEW_NAME, STARTED_AT, RUN_STATUS, CREATED_AT) VALUES (v_id, p_job_name, '전체 (구체화 뷰 13개)', v_start, '실행중', NOW());
    COMMIT;
    START TRANSACTION;
    DELETE FROM MV_DAILY_SALES; INSERT INTO MV_DAILY_SALES SELECT * FROM MV_DAILY_SALES__SRC; SET v_rows = v_rows + ROW_COUNT();
    DELETE FROM MV_DAILY_SALES_METHOD; INSERT INTO MV_DAILY_SALES_METHOD SELECT * FROM MV_DAILY_SALES_METHOD__SRC; SET v_rows = v_rows + ROW_COUNT();
    DELETE FROM MV_DAILY_PRODUCT_SALES; INSERT INTO MV_DAILY_PRODUCT_SALES SELECT * FROM MV_DAILY_PRODUCT_SALES__SRC; SET v_rows = v_rows + ROW_COUNT();
    DELETE FROM MV_DAILY_CART_ADD; INSERT INTO MV_DAILY_CART_ADD SELECT * FROM MV_DAILY_CART_ADD__SRC; SET v_rows = v_rows + ROW_COUNT();
    DELETE FROM MV_DAILY_MEMBER_ACTIVITY; INSERT INTO MV_DAILY_MEMBER_ACTIVITY SELECT * FROM MV_DAILY_MEMBER_ACTIVITY__SRC; SET v_rows = v_rows + ROW_COUNT();
    DELETE FROM MV_DAILY_DELIVERY; INSERT INTO MV_DAILY_DELIVERY SELECT * FROM MV_DAILY_DELIVERY__SRC; SET v_rows = v_rows + ROW_COUNT();
    DELETE FROM MV_DAILY_DELIVERY_PROBLEM; INSERT INTO MV_DAILY_DELIVERY_PROBLEM SELECT * FROM MV_DAILY_DELIVERY_PROBLEM__SRC; SET v_rows = v_rows + ROW_COUNT();
    DELETE FROM MV_DAILY_COST; INSERT INTO MV_DAILY_COST SELECT * FROM MV_DAILY_COST__SRC; SET v_rows = v_rows + ROW_COUNT();
    DELETE FROM MV_HOURLY_SALES; INSERT INTO MV_HOURLY_SALES SELECT * FROM MV_HOURLY_SALES__SRC; SET v_rows = v_rows + ROW_COUNT();
    DELETE FROM MV_DAILY_MEMBER_SALES; INSERT INTO MV_DAILY_MEMBER_SALES SELECT * FROM MV_DAILY_MEMBER_SALES__SRC; SET v_rows = v_rows + ROW_COUNT();
    DELETE FROM MV_DAILY_GUEST_ORDERS; INSERT INTO MV_DAILY_GUEST_ORDERS SELECT * FROM MV_DAILY_GUEST_ORDERS__SRC; SET v_rows = v_rows + ROW_COUNT();
    DELETE FROM MV_DAILY_CART_CONVERSION; INSERT INTO MV_DAILY_CART_CONVERSION SELECT * FROM MV_DAILY_CART_CONVERSION__SRC; SET v_rows = v_rows + ROW_COUNT();
    DELETE FROM MV_DAILY_STOCK; INSERT INTO MV_DAILY_STOCK SELECT * FROM MV_DAILY_STOCK__SRC; SET v_rows = v_rows + ROW_COUNT();
    COMMIT;
    UPDATE STATS_REFRESH_LOG SET ENDED_AT = NOW(), RUN_STATUS = '성공', ROW_COUNT = v_rows, DATA_AS_OF = v_start WHERE REFRESH_LOG_ID = v_id;
    COMMIT;
END//
DELIMITER ;

-- 1시간마다 정각에 새로 고침 (EVENT EV_REFRESH_STATS)
DROP EVENT IF EXISTS EV_REFRESH_STATS;
CREATE EVENT EV_REFRESH_STATS ON SCHEDULE EVERY 1 HOUR STARTS (DATE_FORMAT(NOW() + INTERVAL 1 HOUR, '%Y-%m-%d %H:00:00'))
  COMMENT '통계 요약 표 1시간마다 새로 고침 (통계갱신이력에 성공·실패 기록)'
  DO CALL PR_REFRESH_STATS('EV_REFRESH_STATS');

-- ── sql/mysql/06_ref_data.sql
-- MySQL 원본 (직접 고치는 파일)
SET SESSION sql_mode = CONCAT(@@SESSION.sql_mode, ',PIPES_AS_CONCAT');
-- 기준 데이터: 금융기관 (은행·카드사 코드, 결제·환불·계좌 인증이 가리킴)
INSERT INTO FINANCIAL_INSTITUTION (INSTITUTION_CODE, INSTITUTION_NAME, INSTITUTION_TYPE, DISPLAY_ORDER) VALUES ('004', '국민은행', '은행', 1);
INSERT INTO FINANCIAL_INSTITUTION (INSTITUTION_CODE, INSTITUTION_NAME, INSTITUTION_TYPE, DISPLAY_ORDER) VALUES ('011', '농협은행', '은행', 2);
INSERT INTO FINANCIAL_INSTITUTION (INSTITUTION_CODE, INSTITUTION_NAME, INSTITUTION_TYPE, DISPLAY_ORDER) VALUES ('020', '우리은행', '은행', 3);
INSERT INTO FINANCIAL_INSTITUTION (INSTITUTION_CODE, INSTITUTION_NAME, INSTITUTION_TYPE, DISPLAY_ORDER) VALUES ('081', '하나은행', '은행', 4);
INSERT INTO FINANCIAL_INSTITUTION (INSTITUTION_CODE, INSTITUTION_NAME, INSTITUTION_TYPE, DISPLAY_ORDER) VALUES ('088', '신한은행', '은행', 5);
INSERT INTO FINANCIAL_INSTITUTION (INSTITUTION_CODE, INSTITUTION_NAME, INSTITUTION_TYPE, DISPLAY_ORDER) VALUES ('C01', '신한카드', '카드사', 1);
INSERT INTO FINANCIAL_INSTITUTION (INSTITUTION_CODE, INSTITUTION_NAME, INSTITUTION_TYPE, DISPLAY_ORDER) VALUES ('C02', 'KB국민카드', '카드사', 2);
INSERT INTO FINANCIAL_INSTITUTION (INSTITUTION_CODE, INSTITUTION_NAME, INSTITUTION_TYPE, DISPLAY_ORDER) VALUES ('C03', '현대카드', '카드사', 3);
INSERT INTO FINANCIAL_INSTITUTION (INSTITUTION_CODE, INSTITUTION_NAME, INSTITUTION_TYPE, DISPLAY_ORDER) VALUES ('C04', '삼성카드', '카드사', 4);
INSERT INTO FINANCIAL_INSTITUTION (INSTITUTION_CODE, INSTITUTION_NAME, INSTITUTION_TYPE, DISPLAY_ORDER) VALUES ('C05', '롯데카드', '카드사', 5);
INSERT INTO FINANCIAL_INSTITUTION (INSTITUTION_CODE, INSTITUTION_NAME, INSTITUTION_TYPE, DISPLAY_ORDER) VALUES ('C06', '하나카드', '카드사', 6);
INSERT INTO FINANCIAL_INSTITUTION (INSTITUTION_CODE, INSTITUTION_NAME, INSTITUTION_TYPE, DISPLAY_ORDER) VALUES ('C07', '우리카드', '카드사', 7);
INSERT INTO FINANCIAL_INSTITUTION (INSTITUTION_CODE, INSTITUTION_NAME, INSTITUTION_TYPE, DISPLAY_ORDER) VALUES ('C08', 'BC카드', '카드사', 8);

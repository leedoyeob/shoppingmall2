-- 시연용 매출 데이터 (2026-12-09): 관리자 대시보드가 비어 보이지 않게 지난 며칠치 주문을 넣음
--   지금 있는 회원·상품을 그대로 쓰고, bulk.sql과 같은 업무 순서로 넣어 트리거·제약을 모두 거침
--   주문 → 결제 승인 → 결제완료 + 재고 차감 + 배송 생성 (한 트랜잭션), 날짜만 과거
--   번호: 주문 'YYYYMMDD-8xxxxx', 요청키 'DEMO-n', 결제·배송·재고이력 번호는 DB 자동 번호 (앱이 만드는 번호와 안 겹침)
--   다시 돌려도 이미 넣은 번호는 건너뜀 (DEMO-n이 있으면 그 다음부터)
-- 사용법: docker exec -i mysql84 mysql -uroot -proot --default-character-set=utf8mb4 shop < tests/mysql/demo_sales.sql
--         그다음 CALL DEMO_SALES(30, 12);  (지난 30일, 하루 평균 12건) → CALL PR_REFRESH_STATS('시연');
SET SESSION sql_mode = CONCAT(@@SESSION.sql_mode, ',PIPES_AS_CONCAT');
DROP TABLE IF EXISTS DEMO_ERR;
CREATE TABLE DEMO_ERR (MSG VARCHAR(300) PRIMARY KEY, CNT INT);
DELIMITER //
DROP PROCEDURE IF EXISTS DEMO_SALES//
CREATE PROCEDURE DEMO_SALES(p_days INT, p_per_day INT)
BEGIN
    DECLARE d, n, i, j, v_lines, v_qty, v_price, v_opt, v_prod, v_mem, v_members, v_options, v_point_rate INT;
    DECLARE v_amt, v_fee, v_stock, v_pay, v_shp, v_dsp BIGINT; DECLARE v_at, v_paid, v_ship DATETIME; DECLARE v_day, v_today DATE;
    DECLARE v_no VARCHAR(20); DECLARE v_err VARCHAR(1000); DECLARE v_grade VARCHAR(30); DECLARE v_name VARCHAR(100);
    DECLARE v_method VARCHAR(20); DECLARE v_easy VARCHAR(20);
    SET @admin_id = 'admin02', @access_ip = '10.0.0.9', @load_mode = 0, @delivery_load = 0;

    DROP TEMPORARY TABLE IF EXISTS DEMO_MEM;
    CREATE TEMPORARY TABLE DEMO_MEM AS
      SELECT ROW_NUMBER() OVER (ORDER BY M.MEMBER_ID) RN, M.MEMBER_ID, M.MEMBER_NAME, G.GRADE_NAME, G.POINT_RATE
        FROM MEMBER M JOIN MEMBER_GRADE G ON G.GRADE_ID = M.GRADE_ID WHERE M.MEMBER_STATUS = '정상';
    DROP TEMPORARY TABLE IF EXISTS DEMO_OPT;
    -- 인기 차이가 보이게: 앞쪽 RN이 더 자주 뽑히도록 제곱 분포로 뽑음 (순서는 CRC32로 섞어 대분류가 고루 섞이게)
    CREATE TEMPORARY TABLE DEMO_OPT AS
      SELECT ROW_NUMBER() OVER (ORDER BY CRC32(P.PRODUCT_ID), O.OPTION_SEQ) RN, P.PRODUCT_ID, O.OPTION_SEQ
        FROM PRODUCT P JOIN PRODUCT_OPTION O ON O.PRODUCT_ID = P.PRODUCT_ID
       WHERE P.PRODUCT_STATUS = '판매중' AND O.OPTION_STATUS = '판매중' AND O.STOCK_QTY >= 30;
    SET v_today = CURDATE();
    SELECT COUNT(*) INTO v_members FROM DEMO_MEM;
    SELECT COUNT(*) INTO v_options FROM DEMO_OPT;
    SELECT IFNULL(MAX(CAST(SUBSTRING(ORDER_REQUEST_KEY, 6) AS UNSIGNED)), 0) INTO i FROM ORDERS WHERE ORDER_REQUEST_KEY LIKE 'DEMO-%';
    SET @seed = RAND(20261209 + i);

    SET d = p_days;
    WHILE d >= 1 DO
        SET v_day = v_today - INTERVAL d DAY;
        -- 주말·최근일수록 조금 더 많이 (주 단위 오르내림 + 완만한 증가)
        SET n = GREATEST(1, ROUND(p_per_day * (IF(DAYOFWEEK(v_day) IN (1, 7), 1.35, 1.0)) * (0.75 + 0.5 * (p_days - d) / p_days) * (0.8 + RAND() * 0.4)));
        WHILE n > 0 DO SET n = n - 1; SET i = i + 1;
            SET v_no = DATE_FORMAT(v_day, '%Y%m%d') || '-' || (800000 + i);
            -- 시간대: 점심(12~13)·저녁(20~23)에 몰리게
            SET v_at = TIMESTAMP(v_day) + INTERVAL ELT(1 + FLOOR(RAND() * 12), 9, 10, 11, 12, 12, 13, 15, 18, 20, 21, 21, 22) HOUR + INTERVAL FLOOR(RAND() * 60) MINUTE + INTERVAL FLOOR(RAND() * 60) SECOND;
            SET v_paid = v_at + INTERVAL (1 + FLOOR(RAND() * 4)) MINUTE;
            SET @r = 1 + FLOOR(RAND() * v_members);   -- RAND()를 WHERE에 바로 쓰면 줄마다 다시 뽑혀 여러 줄이 걸림
            SELECT MEMBER_ID, MEMBER_NAME, GRADE_NAME, POINT_RATE INTO v_mem, v_name, v_grade, v_point_rate FROM DEMO_MEM WHERE RN = @r;
            SET v_lines = IF(RAND() < 0.7, 1, 2);
            SET v_method = ELT(1 + FLOOR(RAND() * 10), '카드', '카드', '카드', '카드', '카드', '간편결제', '간편결제', '간편결제', '카드', '간편결제');
            SET v_easy = IF(v_method = '간편결제', ELT(1 + FLOOR(RAND() * 3), '카카오페이', '네이버페이', '토스페이'), NULL);
            SET TIMESTAMP = UNIX_TIMESTAMP(v_at);   -- 이 세션의 NOW()를 주문 시각으로 (결제기한·승인일시 규칙이 NOW() 기준)
            START TRANSACTION;
            BEGIN
                DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN GET DIAGNOSTICS CONDITION 1 v_err = MESSAGE_TEXT; ROLLBACK; SET TIMESTAMP = DEFAULT;
                    INSERT INTO DEMO_ERR VALUES (SUBSTRING(REGEXP_REPLACE(v_err, '[0-9]{3,}', '#'), 1, 300), 1) ON DUPLICATE KEY UPDATE CNT = CNT + 1; END;
                DROP TEMPORARY TABLE IF EXISTS DEMO_LINE;
                CREATE TEMPORARY TABLE DEMO_LINE (LINE_NO INT, PRODUCT_ID BIGINT, OPTION_SEQ INT, QTY INT);
                SET j = 0;
                WHILE j < v_lines DO SET j = j + 1;
                    SET @r = 1 + FLOOR(POW(RAND(), 1.8) * v_options), @q = IF(RAND() < 0.8, 1, 2);
                    INSERT INTO DEMO_LINE SELECT j, PRODUCT_ID, OPTION_SEQ, @q FROM DEMO_OPT WHERE RN = @r;
                END WHILE;
                SELECT SUM((P.SALE_PRICE + O.ADD_PRICE) * L.QTY) INTO v_amt FROM DEMO_LINE L JOIN PRODUCT P ON P.PRODUCT_ID = L.PRODUCT_ID
                  JOIN PRODUCT_OPTION O ON O.PRODUCT_ID = L.PRODUCT_ID AND O.OPTION_SEQ = L.OPTION_SEQ;
                SET v_fee = IF(v_amt >= 50000 OR v_grade = '골드', 0, 3000);
                INSERT INTO ORDERS (ORDER_NO, ORDER_REQUEST_KEY, ENTRY_PATH, ORDER_CHANNEL, ORDER_IP, MEMBER_ID, GUEST_ID, ORDERER_NAME, ORDERER_PHONE_ENC, ORDERER_PHONE_HASH,
                                    RECEIVER_NAME, RECEIVER_PHONE, ZIPCODE, ROAD_ADDRESS, ADDRESS_DETAIL, GRADE_NAME, GRADE_DISCOUNT_RATE, POINT_RATE, PRODUCT_AMOUNT, COUPON_DISCOUNT,
                                    GRADE_DISCOUNT, USED_POINT, DELIVERY_FEE, FREE_SHIPPING_REASON, REMOTE_AREA_FEE, FINAL_AMOUNT, EXPECTED_POINT, ORDER_STATUS, PAYMENT_DUE_AT,
                                    STATUS_CHANGED_AT, ORDERED_AT, ORDER_CONFIRM_AGREED_AT, TERMS_ID, MINOR_YN)
                VALUES (v_no, 'DEMO-' || i, IF(RAND() < 0.55, '장바구니', '바로구매'), ELT(1 + FLOOR(RAND() * 10), 'PC웹', 'PC웹', 'PC웹', '모바일웹', '모바일웹', '모바일웹', '모바일웹', '앱', '앱', '앱'),
                        '10.2.0.1', v_mem, NULL, v_name, 'enc:v1:' || TO_BASE64('010-demo-' || v_mem), SHA2('010demo' || v_mem, 256), v_name, '010-1234-5678', '06236', '서울 강남구 테헤란로 1', '101호',
                        v_grade, 0, v_point_rate, v_amt, 0, 0, 0, v_fee, IF(v_fee = 0, IF(v_grade = '골드', '회원등급', '기준금액충족'), NULL), 0, v_amt + v_fee,
                        FLOOR(v_amt * v_point_rate / 100), '주문접수', v_at + INTERVAL 1 DAY, v_at, v_at, v_at, 1, 'N');
                INSERT INTO ORDER_DETAIL (ORDER_NO, ORDER_CODE, PRODUCT_ID, OPTION_SEQ, PRODUCT_NAME, OPTION_NAME, OPTION_CODE, IMAGE_URL, ORIGINAL_PRICE, OPTION_ADD_PRICE, SALE_PRICE, QUANTITY, ITEM_AMOUNT,
                                          ITEM_COUPON_DISCOUNT, ITEM_GRADE_DISCOUNT, ITEM_USED_POINT, ITEM_PAY_AMOUNT, BONUS_YN, CANCELED_QTY, RETURNED_QTY, EXCHANGED_QTY, ITEM_STATUS, UNIT_COST)
                SELECT v_no, L.LINE_NO, P.PRODUCT_ID, O.OPTION_SEQ, P.PRODUCT_NAME, CONCAT_WS(' / ', O.COLOR_NAME, O.SIZE_NAME), O.OPTION_CODE,
                       (SELECT I.IMAGE_URL FROM PRODUCT_IMAGE I WHERE I.PRODUCT_ID = P.PRODUCT_ID AND I.IMAGE_TYPE = '대표' ORDER BY I.SORT_ORDER LIMIT 1),
                       P.ORIGINAL_PRICE + O.ADD_PRICE, O.ADD_PRICE, P.SALE_PRICE + O.ADD_PRICE, L.QTY,
                       (P.SALE_PRICE + O.ADD_PRICE) * L.QTY, 0, 0, 0, (P.SALE_PRICE + O.ADD_PRICE) * L.QTY, 'N', 0, 0, 0, '정상', O.PURCHASE_COST
                  FROM DEMO_LINE L JOIN PRODUCT P ON P.PRODUCT_ID = L.PRODUCT_ID JOIN PRODUCT_OPTION O ON O.PRODUCT_ID = L.PRODUCT_ID AND O.OPTION_SEQ = L.OPTION_SEQ;
                SET TIMESTAMP = UNIX_TIMESTAMP(v_paid);
                INSERT INTO PAYMENT (ORDER_NO, PAY_STATUS) VALUES (v_no, '미결제'); SET v_pay = LAST_INSERT_ID();
                INSERT INTO PAYMENT_DETAIL (IDEMPOTENCY_KEY, CREATED_AT, PAYMENT_ID, PAY_METHOD, PG_PROVIDER, PAY_AMOUNT, APPROVAL_STATUS, CARD_COMPANY_CODE, CARD_TYPE,
                                            MASKED_CARD_NO, APPROVAL_NO, INSTALLMENT_MONTHS, PG_TID, APPROVED_AT, EASY_PAY_PROVIDER)
                VALUES ('DEMO-' || i, v_paid, v_pay, v_method, '토스페이먼츠', v_amt + v_fee, '승인',
                        IF(v_method = '카드', ELT(1 + FLOOR(RAND() * 4), 'C01', 'C02', 'C03', 'C04'), NULL), IF(v_method = '카드', '신용', NULL),
                        IF(v_method = '카드', '451842******1234', NULL), 'DA' || i, IF(v_method = '카드', 0, NULL), 'DEMO-TID-' || i, v_paid, v_easy);
                UPDATE PAYMENT SET PAY_STATUS = '결제완료', PAID_AT = v_paid WHERE PAYMENT_ID = v_pay;
                UPDATE ORDERS SET ORDER_STATUS = '상품준비중', STATUS_CHANGED_AT = v_paid WHERE ORDER_NO = v_no;
                SET j = 0;
                WHILE j < v_lines DO SET j = j + 1;
                    SELECT PRODUCT_ID, OPTION_SEQ, QUANTITY INTO v_prod, v_opt, v_qty FROM ORDER_DETAIL WHERE ORDER_NO = v_no AND ORDER_CODE = j;
                    SELECT STOCK_QTY - v_qty INTO v_stock FROM PRODUCT_OPTION WHERE PRODUCT_ID = v_prod AND OPTION_SEQ = v_opt FOR UPDATE;
                    INSERT INTO PRODUCT_HISTORY (PRODUCT_ID, OPTION_SEQ, HISTORY_TYPE, CHANGE_TYPE, CHANGE_QTY, STOCK_AFTER, ORDER_NO, ORDER_CODE, ACTOR, OCCURRED_AT)
                    VALUES (v_prod, v_opt, '재고', '주문차감', -v_qty, v_stock, v_no, j, '시스템', v_paid);
                END WHILE;
                INSERT INTO SHIPMENT (ORDER_NO, RECEIVER_NAME, RECEIVER_PHONE, RECEIPT_METHOD, ZIPCODE, ROAD_ADDRESS, ADDRESS_DETAIL, PROMISED_SHIP_DATE)
                VALUES (v_no, v_name, '010-1234-5678', '택배', '06236', '서울 강남구 테헤란로 1', '101호', DATE(v_paid) + INTERVAL 2 DAY); SET v_shp = LAST_INSERT_ID();
                -- 배송: 관리자 화면과 같은 순서 (상자 담기 → 운송장 → 보냄 → 받음 → 구매확정), 주문 상태는 DB 트리거가 따라 바꿈
                --   2일 넘은 주문은 다음 날 보냄, 4일 넘은 주문은 보낸 다음 날 받음, 10일 넘은 주문은 받은 지 7일 뒤 구매확정
                IF d >= 2 THEN
                    SET v_ship = TIMESTAMP(DATE(v_paid) + INTERVAL 1 DAY) + INTERVAL 14 HOUR + INTERVAL FLOOR(RAND() * 180) MINUTE;
                    SET TIMESTAMP = UNIX_TIMESTAMP(v_ship - INTERVAL 2 HOUR);
                    INSERT INTO DISPATCH (SHIPMENT_ID, SHIPMENT_TYPE, DELIVERY_METHOD, SHIPMENT_STATUS, CREATED_BY, UPDATED_BY)
                    VALUES (v_shp, '출고', '계약택배', '배송준비중', 'admin02', 'admin02'); SET v_dsp = LAST_INSERT_ID();
                    -- 상자 줄 트리거가 ORDER_DETAIL을 고치므로 INSERT ... SELECT FROM ORDER_DETAIL은 안 됨 (MySQL 1442) → 줄마다 VALUES
                    SET j = 0;
                    WHILE j < v_lines DO SET j = j + 1;
                        SELECT QUANTITY INTO v_qty FROM ORDER_DETAIL WHERE ORDER_NO = v_no AND ORDER_CODE = j;
                        INSERT INTO DISPATCH_ITEM (DISPATCH_ID, ORDER_NO, ORDER_CODE, QUANTITY, CREATED_BY, UPDATED_BY) VALUES (v_dsp, v_no, j, v_qty, 'admin02', 'admin02');
                    END WHILE;
                    UPDATE DISPATCH SET CARRIER_CODE = ELT(1 + FLOOR(RAND() * 2), '04', '05'), TRACKING_NO = '9' || LPAD(v_dsp, 11, '0'), ADMIN_ID = 'admin02',
                                        SHIPMENT_STATUS = '배송대기', UPDATED_BY = 'admin02' WHERE DISPATCH_ID = v_dsp;
                    SET TIMESTAMP = UNIX_TIMESTAMP(v_ship);
                    UPDATE DISPATCH SET SHIPMENT_STATUS = '배송중', SHIPPED_AT = NOW(), UPDATED_BY = 'admin02' WHERE DISPATCH_ID = v_dsp;
                    IF d >= 4 THEN
                        SET TIMESTAMP = UNIX_TIMESTAMP(v_ship + INTERVAL 1 DAY + INTERVAL FLOOR(RAND() * 300) MINUTE);
                        UPDATE DISPATCH SET SHIPMENT_STATUS = '배송완료', DELIVERED_AT = NOW(), UPDATED_BY = 'admin02' WHERE DISPATCH_ID = v_dsp;
                        IF d >= 10 THEN
                            SET TIMESTAMP = UNIX_TIMESTAMP(v_ship + INTERVAL 8 DAY);
                            UPDATE ORDER_DETAIL SET ITEM_CONFIRMED_AT = NOW(), UPDATED_BY = 'SYSTEM' WHERE ORDER_NO = v_no;
                            UPDATE ORDERS SET ORDER_STATUS = '구매확정', CONFIRMED_AT = NOW(), STATUS_CHANGED_AT = NOW(), UPDATED_BY = 'SYSTEM' WHERE ORDER_NO = v_no AND ORDER_STATUS = '배송완료';
                        END IF;
                    END IF;
                END IF;
                COMMIT;
                SET TIMESTAMP = DEFAULT;
            END;
        END WHILE;
        SET d = d - 1;
    END WHILE;
    SET TIMESTAMP = DEFAULT; SET @admin_id = NULL;
END//
DELIMITER ;

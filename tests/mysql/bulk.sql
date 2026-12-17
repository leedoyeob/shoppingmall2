-- 대량 데이터 (2026-12-02 MySQL 전환 6단계): 실제 업무 순서대로 넣어 트리거·제약을 모두 거치게 함
--   회원 가입 → 상품·옵션 → 입고(입고 줄 → 재고 이력 → 재고) → 주문 → 결제 승인 → 결제완료 + 재고 차감 + 배송 생성 (한 트랜잭션)
--   막히면 멈추지 않고 BULK_ERR에 (단계, 오류 메시지) 별로 개수를 셈 → 그 목록이 "문제 목록"
--   번호는 샘플과 겹치지 않게: 회원 10001~, 상품 1001~, 주문 '20261201-1xxxxx', 결제 10001~
SET SESSION sql_mode = CONCAT(@@SESSION.sql_mode, ',PIPES_AS_CONCAT');
DROP TABLE IF EXISTS BULK_ERR;
CREATE TABLE BULK_ERR (STEP VARCHAR(30), MSG VARCHAR(300), CNT INT, PRIMARY KEY (STEP, MSG));
DELIMITER //
DROP PROCEDURE IF EXISTS BULK_ERR_ADD//
CREATE PROCEDURE BULK_ERR_ADD(p_step VARCHAR(30), p_msg VARCHAR(1000))
BEGIN INSERT INTO BULK_ERR VALUES (p_step, SUBSTRING(REGEXP_REPLACE(p_msg, '[0-9]{3,}', '#'), 1, 300), 1) ON DUPLICATE KEY UPDATE CNT = CNT + 1; END//

DROP PROCEDURE IF EXISTS BULK_LOAD//
CREATE PROCEDURE BULK_LOAD(p_members INT, p_products INT, p_orders INT)
BEGIN
    DECLARE i, j, k, v_lines, v_qty, v_price, v_opt, v_prod, v_mem INT; DECLARE v_amt, v_fee, v_stock BIGINT; DECLARE v_at, v_paid DATETIME;
    DECLARE v_no VARCHAR(20); DECLARE v_err VARCHAR(1000); DECLARE v_ok INT;
    SET @admin_id = 'admin02', @access_ip = '10.0.0.9', @load_mode = 0, @delivery_load = 0;

    -- 1) 회원
    SET i = 0;
    WHILE i < p_members DO SET i = i + 1;
        BEGIN
            DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN GET DIAGNOSTICS CONDITION 1 v_err = MESSAGE_TEXT; CALL BULK_ERR_ADD('1 회원', v_err); END;
            SET v_at = TIMESTAMP('2026-10-01 09:00:00') + INTERVAL MOD(i * 37, 60) DAY + INTERVAL MOD(i, 600) MINUTE;
            INSERT INTO MEMBER (MEMBER_ID, MEMBER_NAME, MEMBER_PHONE, MEMBER_EMAIL, BIRTH_DATE, GENDER, PHONE_VERIFIED_YN, PHONE_VERIFIED_AT, EMAIL_VERIFIED_YN,
                                LOGIN_ID, PASSWORD_HASH, LOGIN_FAIL_COUNT, GRADE_ID, MEMBER_STATUS, JOIN_PATH, TOTAL_POINT, JOINED_AT, LAST_LOGIN_AT)
            VALUES (10000 + i, '회원' || i, '010-' || LPAD(MOD(i, 9000) + 1000, 4, '0') || '-' || LPAD(i, 4, '0'), 'bulk' || i || '@example.com', DATE '1990-01-01' + INTERVAL MOD(i, 9000) DAY,
                    IF(MOD(i, 2) = 0, '남', '여'), 'Y', v_at, 'N', 'bulk' || i, '$2b$bulk', 0, 1, '정상', '자체가입', 0, v_at, v_at);
            INSERT INTO TERMS_AGREEMENT (TERMS_AGREE_ID, MEMBER_ID, TERMS_ID, AGREE_STATUS, AGREED_AT, AGREE_IP, AGREE_PATH) VALUES (100000 + i, 10000 + i, 2, '동의', v_at, '10.1.0.1', '가입');
        END;
    END WHILE;

    -- 2) 상품·옵션 (옵션마다 3개: 색상), 3) 입고: 입고 1건에 줄 여러 개 → 입고완료 → 재고 이력(입고) → 재고
    INSERT INTO STOCK_RECEIPT (RECEIPT_ID, RECEIPT_NO, SUPPLIER_NAME, RECEIPT_STATUS, ADMIN_ID) VALUES (9001, 'R-BULK-1', '대량 공급처', '입고예정', 'admin02');
    SET i = 0; SET k = 0;
    WHILE i < p_products DO SET i = i + 1;
        BEGIN
            DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN GET DIAGNOSTICS CONDITION 1 v_err = MESSAGE_TEXT; CALL BULK_ERR_ADD('2 상품', v_err); END;
            SET v_price = 10000 + MOD(i * 7, 40) * 1000;
            INSERT INTO PRODUCT (PRODUCT_ID, PRODUCT_CODE, CATEGORY_ID, PRODUCT_NAME, SALE_TYPE, GENDER, SEASON_CODE, ORIGINAL_PRICE, SALE_PRICE, PRODUCT_STATUS, FREE_SHIPPING_YN,
                                 MATERIAL, MADE_IN, MANUFACTURER, MADE_YM, CARE_INSTRUCTION, QUALITY_GUARANTEE, AS_PHONE)
            VALUES (1000 + i, 'BK' || LPAD(i, 4, '0'), ELT(MOD(i, 4) + 1, 11, 12, 21, 31), '대량상품 ' || i, '판매', '공용', '26FW', v_price, v_price, '판매중지', 'N',
                    '면 100%', '대한민국', '아워브랜드', '2026-09', '찬물 손세탁', '소비자분쟁해결기준에 따름', '아워브랜드 1588-0000');
            INSERT INTO PRODUCT_IMAGE (PRODUCT_ID, IMAGE_SEQ, IMAGE_TYPE, IMAGE_URL, ALT_TEXT, SORT_ORDER, DISPLAY_YN)
            VALUES (1000 + i, 1, '대표', '/img/BK' || LPAD(i, 4, '0') || '.jpg', '대량상품 ' || i, 1, 'Y');
            UPDATE PRODUCT SET PRODUCT_STATUS = '판매중' WHERE PRODUCT_ID = 1000 + i;   -- 대표 이미지 뒤에 판매 시작 (-20420)
            SET j = 0;
            WHILE j < 3 DO SET j = j + 1; SET k = k + 1;
                INSERT INTO PRODUCT_OPTION (PRODUCT_ID, OPTION_SEQ, OPTION_CODE, COLOR_NAME, SIZE_NAME, ADD_PRICE, PURCHASE_COST, STOCK_QTY, SAFETY_STOCK, OPTION_STATUS, SORT_ORDER)
                VALUES (1000 + i, j, 'BK' || LPAD(i, 4, '0') || '-' || ELT(j, 'BK', 'WH', 'NV') || '-F', ELT(j, '블랙', '화이트', '네이비'), 'FREE', 0, ROUND(v_price * 0.4), 0, 5, '판매중', j);
                INSERT INTO STOCK_RECEIPT_LINE (RECEIPT_ID, RECEIPT_LINE_NO, PRODUCT_ID, OPTION_SEQ, EXPECTED_QTY, ARRIVED_QTY, DEFECTIVE_QTY, LINE_STATUS)
                VALUES (9001, k, 1000 + i, j, 200, 200, 0, '입고완료');
                SELECT STOCK_QTY + 200 INTO v_stock FROM PRODUCT_OPTION WHERE PRODUCT_ID = 1000 + i AND OPTION_SEQ = j FOR UPDATE;
                INSERT INTO PRODUCT_HISTORY (PRODUCT_HISTORY_ID, PRODUCT_ID, OPTION_SEQ, HISTORY_TYPE, CHANGE_TYPE, CHANGE_QTY, STOCK_AFTER, RECEIPT_ID, RECEIPT_LINE_NO, ACTOR, OCCURRED_AT)
                VALUES (500000 + k, 1000 + i, j, '재고', '입고', 200, v_stock, 9001, k, '시스템', '2026-11-01 09:00');
            END WHILE;
        END;
    END WHILE;
    BEGIN
        DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN GET DIAGNOSTICS CONDITION 1 v_err = MESSAGE_TEXT; CALL BULK_ERR_ADD('3 입고완료', v_err); END;
        UPDATE STOCK_RECEIPT SET RECEIPT_STATUS = '입고완료', COMPLETED_AT = '2026-11-01 09:00' WHERE RECEIPT_ID = 9001;
    END;

    -- 4) 주문 (1~2줄) → 결제 승인 → 5) 결제완료 + 재고 차감 + 배송 생성 (한 트랜잭션)
    SET i = 0;
    WHILE i < p_orders DO SET i = i + 1;
        SET v_no = '20261201-' || (100000 + i); SET v_mem = 10000 + MOD(i * 13, p_members) + 1;
        SET v_at = NOW() - INTERVAL 12 HOUR + INTERVAL MOD(i * 7, 600) MINUTE;   -- 결제기한(주문 + 1일) 안이어야 결제를 만들 수 있음
        SET v_lines = MOD(i, 2) + 1; SET v_ok = 1;
        START TRANSACTION;
        BEGIN
            DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN GET DIAGNOSTICS CONDITION 1 v_err = MESSAGE_TEXT; ROLLBACK; SET v_ok = 0; CALL BULK_ERR_ADD('4 주문', v_err); END;
            -- 금액 먼저 계산 (상품 줄 합계)
            SET v_amt = 0; SET j = 0;
            WHILE j < v_lines DO SET j = j + 1;
                SET v_prod = 1000 + MOD(i * 17 + j * 31, p_products) + 1; SELECT SALE_PRICE INTO v_price FROM PRODUCT WHERE PRODUCT_ID = v_prod;
                SET v_amt = v_amt + v_price * (MOD(i + j, 2) + 1);
            END WHILE;
            SET v_fee = IF(v_amt >= 50000, 0, 3000);
            INSERT INTO ORDERS (ORDER_NO, ORDER_REQUEST_KEY, ENTRY_PATH, ORDER_CHANNEL, ORDER_IP, MEMBER_ID, GUEST_ID, ORDERER_NAME, ORDERER_PHONE_ENC, ORDERER_PHONE_HASH,
                                RECEIVER_NAME, RECEIVER_PHONE, ZIPCODE, ROAD_ADDRESS, ADDRESS_DETAIL, GRADE_NAME, GRADE_DISCOUNT_RATE, POINT_RATE, PRODUCT_AMOUNT, COUPON_DISCOUNT,
                                GRADE_DISCOUNT, USED_POINT, DELIVERY_FEE, FREE_SHIPPING_REASON, REMOTE_AREA_FEE, FINAL_AMOUNT, EXPECTED_POINT, ORDER_STATUS, PAYMENT_DUE_AT,
                                STATUS_CHANGED_AT, ORDERED_AT, ORDER_CONFIRM_AGREED_AT, TERMS_ID, MINOR_YN)
            VALUES (v_no, 'BULK-' || i, '장바구니', ELT(MOD(i, 3) + 1, 'PC웹', '모바일웹', '앱'), '10.2.0.1', v_mem, NULL, '회원' || (v_mem - 10000),
                    'enc:v1:' || TO_BASE64('010-' || v_mem), SHA2('010' || v_mem, 256), '회원' || (v_mem - 10000), '010-1234-5678', '06236', '서울 강남구 테헤란로 1', '101호',
                    '브론즈', 0, 1, v_amt, 0, 0, 0, v_fee, IF(v_fee = 0, '기준금액충족', NULL), 0, v_amt + v_fee, ROUND(v_amt * 0.01), '주문접수', v_at + INTERVAL 1 DAY,
                    v_at, v_at, v_at, 1, 'N');
            SET j = 0;
            WHILE j < v_lines DO SET j = j + 1;
                SET v_prod = 1000 + MOD(i * 17 + j * 31, p_products) + 1; SET v_opt = MOD(i + j, 3) + 1; SET v_qty = MOD(i + j, 2) + 1;
                SELECT SALE_PRICE INTO v_price FROM PRODUCT WHERE PRODUCT_ID = v_prod;
                INSERT INTO ORDER_DETAIL (ORDER_NO, ORDER_CODE, PRODUCT_ID, OPTION_SEQ, PRODUCT_NAME, OPTION_NAME, OPTION_CODE, ORIGINAL_PRICE, SALE_PRICE, QUANTITY, ITEM_AMOUNT,
                                          ITEM_COUPON_DISCOUNT, ITEM_GRADE_DISCOUNT, ITEM_USED_POINT, ITEM_PAY_AMOUNT, BONUS_YN, CANCELED_QTY, RETURNED_QTY, EXCHANGED_QTY, ITEM_STATUS, UNIT_COST)
                SELECT v_no, j, v_prod, v_opt, '대량상품 ' || (v_prod - 1000), COLOR_NAME || ' / FREE', OPTION_CODE, v_price, v_price, v_qty, v_price * v_qty, 0, 0, 0, v_price * v_qty, 'N', 0, 0, 0, '정상', PURCHASE_COST
                  FROM PRODUCT_OPTION WHERE PRODUCT_ID = v_prod AND OPTION_SEQ = v_opt;
            END WHILE;
            INSERT INTO PAYMENT (PAYMENT_ID, ORDER_NO, PAY_STATUS) VALUES (10000 + i, v_no, '미결제');
            SET v_paid = NOW();   -- 승인일시는 결제를 만든 뒤 (규칙 -20xxx)
            INSERT INTO PAYMENT_DETAIL (PAYMENT_DETAIL_ID, IDEMPOTENCY_KEY, CREATED_AT, PAYMENT_ID, PAY_METHOD, PG_PROVIDER, PAY_AMOUNT, APPROVAL_STATUS, CARD_COMPANY_CODE, CARD_TYPE,
                                        MASKED_CARD_NO, APPROVAL_NO, INSTALLMENT_MONTHS, PG_TID, APPROVED_AT)
            VALUES (10000 + i, 'BK-' || i, v_paid, 10000 + i, '카드', '토스페이먼츠', v_amt + v_fee, '승인', 'C01', '신용', '451842******1234', 'BA' || i, 0, 'BULK-TID-' || i, v_paid);
            -- 결제완료 + 재고 차감 + 배송 생성 (같은 트랜잭션, docs/결제완료_배송생성_트랜잭션.md)
            UPDATE PAYMENT SET PAY_STATUS = '결제완료', PAID_AT = v_paid WHERE PAYMENT_ID = 10000 + i;
            UPDATE ORDERS SET ORDER_STATUS = '상품준비중', STATUS_CHANGED_AT = v_paid WHERE ORDER_NO = v_no;
            -- 주문이력(주문접수 → 상품준비중)은 DB가 자동으로 남김 (TRG_ORDERS_PAID_HISTORY, 2026-12-03 A1)
            SET j = 0;
            WHILE j < v_lines DO SET j = j + 1;
                SELECT PRODUCT_ID, OPTION_SEQ, QUANTITY INTO v_prod, v_opt, v_qty FROM ORDER_DETAIL WHERE ORDER_NO = v_no AND ORDER_CODE = j;
                SELECT STOCK_QTY - v_qty INTO v_stock FROM PRODUCT_OPTION WHERE PRODUCT_ID = v_prod AND OPTION_SEQ = v_opt FOR UPDATE;
                INSERT INTO PRODUCT_HISTORY (PRODUCT_HISTORY_ID, PRODUCT_ID, OPTION_SEQ, HISTORY_TYPE, CHANGE_TYPE, CHANGE_QTY, STOCK_AFTER, ORDER_NO, ORDER_CODE, ACTOR, OCCURRED_AT)
                VALUES (600000 + i * 10 + j, v_prod, v_opt, '재고', '주문차감', -v_qty, v_stock, v_no, j, '시스템', v_paid);
            END WHILE;
            INSERT INTO SHIPMENT (SHIPMENT_ID, ORDER_NO, RECEIVER_NAME, RECEIVER_PHONE, RECEIPT_METHOD, ZIPCODE, ROAD_ADDRESS, ADDRESS_DETAIL, PROMISED_SHIP_DATE)
            VALUES (10000 + i, v_no, '회원' || (v_mem - 10000), '010-1234-5678', '택배', '06236', '서울 강남구 테헤란로 1', '101호', DATE(v_paid) + INTERVAL 2 DAY);
            COMMIT;
        END;
    END WHILE;
    SET @admin_id = NULL;
END//
DELIMITER ;

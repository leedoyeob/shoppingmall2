-- 웹 쇼핑몰 PORTFOLIO 상품 카탈로그 (web/db/setup.sh가 seed.sql 뒤에 넣음)
--   DB 규칙 순서 그대로: 상품(판매중지) → 대표 이미지 → 판매중 → 옵션(색상 × 사이즈) → 입고 1건(줄마다 입고완료 + 재고 이력) → 입고완료
--   사진: web/src/main/resources/static/img/photo/<상품번호>-1·2.jpg (Unsplash License, 출처 img/CREDITS.md)
SET @admin_id = 'admin02', @access_ip = '10.0.0.2', @load_mode = 0, @delivery_load = 0;

-- 카테고리 추가 (기존: 1 상의 > 11 티셔츠·12 셔츠, 2 하의 > 21 팬츠, 3 잡화 > 31 양말·모자)
INSERT INTO CATEGORY (CATEGORY_ID, CATEGORY_CODE, PARENT_CATEGORY_ID, CATEGORY_NAME, DEPTH, SORT_ORDER, USE_YN) VALUES
 (4, 'OUTER', NULL, '아우터', 1, 4, 'Y'), (41, 'OUTER-JK', 4, '자켓·코트', 2, 1, 'Y'),
 (5, 'KNIT', NULL, '니트', 1, 5, 'Y'),   (51, 'KNIT-KN', 5, '니트·가디건', 2, 1, 'Y'),
 (6, 'SHOES', NULL, '신발', 1, 6, 'Y'),  (61, 'SHOES-SN', 6, '스니커즈·구두', 2, 1, 'Y'),
 (32, 'ACC-BG', 3, '가방', 2, 2, 'Y');

DROP TEMPORARY TABLE IF EXISTS PF_ITEM;
CREATE TEMPORARY TABLE PF_ITEM (ID INT, CAT INT, NAME VARCHAR(100), ORIG INT, SALE INT, SUMMARY VARCHAR(200), COLORS VARCHAR(200), SIZES VARCHAR(100), MATERIAL VARCHAR(100), SOLDOUT VARCHAR(100));
INSERT INTO PF_ITEM VALUES
 (201, 41, '[자체제작] 울 블렌드 싱글 코트',     189000, 159000, '울 70% · 가볍고 따뜻한 데일리 코트',      '블랙,차콜,베이지',          'M,L,XL',          '울 70% 폴리 30%', ''),
 (202, 41, '오버핏 MA-1 항공 점퍼',             98000,  79000,  '빈티지 워싱 나일론, 안감 퀼팅',            '블랙,카키,네이비',          'M,L,XL',          '나일론 100%', ''),
 (203, 41, '[강력추천] 라이트 패딩 베스트',      69000,  49000,  '겹쳐 입기 좋은 초경량 덕다운',             '블랙,아이보리',             'M,L,XL',          '나일론 100% (충전재 덕다운)', ''),
 (204, 41, '코듀로이 트러커 자켓',              89000,  72000,  '8웨일 코듀로이 · 셔츠처럼 걸치는 자켓',    '브라운,베이지',             'M,L,XL',          '면 100%', ''),
 (205, 12, '[당일발송] 옥스퍼드 버튼다운 셔츠',  45000,  36000,  '구김 적은 옥스퍼드 · 사계절 기본 셔츠',     '화이트,라이트블루,그레이',  'M,L,XL',          '면 100%', ''),
 (206, 12, '오버핏 스트라이프 셔츠',            49000,  39000,  '단독 · 레이어드 모두 좋은 루즈핏',         '블루,블랙',                 'M,L,XL',          '면 100%', ''),
 (207, 12, '[프리미엄] 린넨 블렌드 밴드카라 셔츠', 59000, 49000,  '린넨 블렌드 · 자연스러운 텍스처',          '아이보리,네이비',           'M,L,XL',          '린넨 55% 면 45%', ''),
 (208, 51, '[자체제작] 램스울 라운드 니트',      69000,  55000,  '부드러운 램스울 · 4가지 컬러',             '그레이,네이비,크림,버건디', 'M,L,XL',          '램스울 100%', ''),
 (209, 51, '케이블 꽈배기 니트',                79000,  64000,  '도톰한 꽈배기 조직 · 겨울 필수템',         '아이보리,카키',             'M,L,XL',          '아크릴 60% 울 40%', ''),
 (210, 51, '하프 집업 니트',                    72000,  58000,  '하이넥 집업 · 셔츠와 레이어드',            '차콜,베이지',               'M,L,XL',          '울 50% 아크릴 50%', '차콜,베이지'),
 (211, 11, '[1+1] 헤비코튼 무지 반팔티',         29000,  19900,  '20수 헤비코튼 · 목늘어남 없는 기본티',     '화이트,블랙,그레이,네이비', 'M,L,XL',          '면 100%', ''),
 (212, 11, '피그먼트 워싱 맨투맨',              49000,  39000,  '빈티지한 피그먼트 다잉 · 기모 없음',       '차콜,베이지,카키',          'M,L,XL',          '면 100%', ''),
 (213, 11, '루즈핏 후드 티셔츠',                59000,  45000,  '쭈리 원단 · 넉넉한 후드',                  '그레이,블랙',               'M,L,XL',          '면 80% 폴리 20%', ''),
 (214, 21, '[강력추천] 세미와이드 원턱 슬랙스',  49000,  39000,  '수많은 리뷰로 검증된 슬랙스',              '블랙,그레이,베이지',        '28,30,32,34',     '폴리 75% 레이온 25%', ''),
 (215, 21, '[당일발송] 와이드 데님 팬츠',        59000,  46000,  '논스판 12oz 데님 · 연청/흑청',             '블루,블랙',                 '28,30,32,34',     '면 100%', ''),
 (216, 21, '나일론 카고 조거 팬츠',             55000,  42000,  '밑단 스트링 · 수납 많은 카고 포켓',        '블랙,카키',                 'M,L,XL',          '나일론 100%', ''),
 (217, 21, '코튼 치노 팬츠',                    45000,  35000,  '스트레이트핏 · 어디에나 어울리는 치노',     '베이지,네이비',             '28,30,32,34',     '면 98% 스판 2%', ''),
 (218, 61, '미니멀 레더 스니커즈',              89000,  69000,  '소가죽 · 로고 없는 미니멀 디자인',         '화이트,블랙',               '250,260,270,280', '소가죽 (밑창 고무)', ''),
 (219, 61, '스웨이드 더비 슈즈',                119000, 95000,  '스웨이드 · 슬랙스·데님 모두 어울림',       '브라운,블랙',               '250,260,270,280', '소가죽 스웨이드', '브라운'),
 (220, 31, '울 비니',                           25000,  19000,  '울 블렌드 · 접어 쓰는 숏 비니',            '블랙,그레이,버건디',        'FREE',            '아크릴 70% 울 30%', ''),
 (221, 31, '6패널 볼캡',                        32000,  25000,  '워싱 코튼 · 조절 스트랩',                  '네이비,베이지',             'FREE',            '면 100%', ''),
 (222, 32, '캔버스 토트백',                     39000,  29000,  '노트북 수납 · 두꺼운 캔버스',              '아이보리,블랙',             'FREE',            '면 캔버스 100%', ''),
 (223, 31, '데일리 크루 삭스 3팩',              12000,   9900,  '도톰한 면 양말 3켤레',                     '화이트,블랙',               'FREE',            '면 80% 나일론 20%', '');

DELIMITER //
DROP PROCEDURE IF EXISTS PF_LOAD//
CREATE PROCEDURE PF_LOAD()
BEGIN
    DECLARE v_done INT DEFAULT 0; DECLARE v_id, v_cat, v_orig, v_sale, ci, si, nc, ns, seq, k, v_qty INT;
    DECLARE v_name, v_sum, v_colors, v_sizes, v_mat, v_sold VARCHAR(200); DECLARE v_color, v_size VARCHAR(50); DECLARE v_stock BIGINT;
    DECLARE cur CURSOR FOR SELECT ID, CAT, NAME, ORIG, SALE, SUMMARY, COLORS, SIZES, MATERIAL, SOLDOUT FROM PF_ITEM ORDER BY ID;
    DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_done = 1;
    INSERT INTO STOCK_RECEIPT (RECEIPT_ID, RECEIPT_NO, SUPPLIER_NAME, RECEIPT_STATUS, ADMIN_ID) VALUES (9101, 'R-PF-1', '포트폴리오 생산처', '입고예정', 'admin02');
    SET k = 0;
    OPEN cur;
    items: LOOP
        FETCH cur INTO v_id, v_cat, v_name, v_orig, v_sale, v_sum, v_colors, v_sizes, v_mat, v_sold;
        IF v_done = 1 THEN LEAVE items; END IF;
        INSERT INTO PRODUCT (PRODUCT_ID, PRODUCT_CODE, CATEGORY_ID, PRODUCT_NAME, SUMMARY, SALE_TYPE, GENDER, SEASON_CODE, ORIGINAL_PRICE, SALE_PRICE, PRODUCT_STATUS, FREE_SHIPPING_YN,
                             MATERIAL, MADE_IN, MANUFACTURER, MADE_YM, CARE_INSTRUCTION, QUALITY_GUARANTEE, AS_PHONE, MODEL_HEIGHT, MODEL_WEIGHT, MODEL_WEAR_SIZE)
        VALUES (v_id, CONCAT('PF', v_id), v_cat, v_name, v_sum, '판매', '남성', '26FW', v_orig, v_sale, '판매중지', 'N',
                v_mat, '대한민국', '포트폴리오', '2026-09', '찬물 단독 손세탁 · 건조기 사용 금지', '소비자분쟁해결기준에 따름', '포트폴리오 고객센터 1588-0000', 181, 68, 'L');
        INSERT INTO PRODUCT_IMAGE (PRODUCT_ID, IMAGE_SEQ, IMAGE_TYPE, IMAGE_URL, ALT_TEXT, SORT_ORDER, DISPLAY_YN)
        VALUES (v_id, 1, '대표', CONCAT('/img/photo/', v_id, '-1.jpg'), v_name, 1, 'Y'),
               (v_id, 2, '추가', CONCAT('/img/photo/', v_id, '-2.jpg'), v_name, 2, 'Y');
        UPDATE PRODUCT SET PRODUCT_STATUS = '판매중' WHERE PRODUCT_ID = v_id;      -- 대표 이미지 뒤에 판매 시작 (-20420)
        SET nc = 1 + LENGTH(v_colors) - LENGTH(REPLACE(v_colors, ',', '')), ns = 1 + LENGTH(v_sizes) - LENGTH(REPLACE(v_sizes, ',', '')), seq = 0, ci = 0;
        WHILE ci < nc DO SET ci = ci + 1;
            SET v_color = SUBSTRING_INDEX(SUBSTRING_INDEX(v_colors, ',', ci), ',', -1), si = 0;
            WHILE si < ns DO SET si = si + 1, seq = seq + 1;
                SET v_size = SUBSTRING_INDEX(SUBSTRING_INDEX(v_sizes, ',', si), ',', -1);
                SET v_qty = IF(FIND_IN_SET(v_color, v_sold) > 0, 0, 20 + MOD(v_id * 7 + seq * 13, 60));
                INSERT INTO PRODUCT_OPTION (PRODUCT_ID, OPTION_SEQ, OPTION_CODE, COLOR_NAME, SIZE_NAME, ADD_PRICE, PURCHASE_COST, STOCK_QTY, SAFETY_STOCK, OPTION_STATUS, SORT_ORDER)
                VALUES (v_id, seq, CONCAT('PF', v_id, '-', LPAD(seq, 2, '0')), v_color, v_size, IF(v_size IN ('XL', '34', '280'), 2000, 0), ROUND(v_sale * 0.4), 0, 5,
                        IF(v_qty = 0, '품절', '판매중'), seq);
                IF v_qty > 0 THEN
                    SET k = k + 1;
                    INSERT INTO STOCK_RECEIPT_LINE (RECEIPT_ID, RECEIPT_LINE_NO, PRODUCT_ID, OPTION_SEQ, EXPECTED_QTY, ARRIVED_QTY, DEFECTIVE_QTY, LINE_STATUS)
                    VALUES (9101, k, v_id, seq, v_qty, v_qty, 0, '입고완료');
                    SELECT STOCK_QTY + v_qty INTO v_stock FROM PRODUCT_OPTION WHERE PRODUCT_ID = v_id AND OPTION_SEQ = seq FOR UPDATE;
                    INSERT INTO PRODUCT_HISTORY (PRODUCT_HISTORY_ID, PRODUCT_ID, OPTION_SEQ, HISTORY_TYPE, CHANGE_TYPE, CHANGE_QTY, STOCK_AFTER, RECEIPT_ID, RECEIPT_LINE_NO, ACTOR, OCCURRED_AT)
                    VALUES (NEXTVAL('SEQ_WEB_PRODUCT_HISTORY'), v_id, seq, '재고', '입고', v_qty, v_stock, 9101, k, '시스템', NOW());
                END IF;
            END WHILE;
        END WHILE;
        IF v_sold <> '' AND (SELECT COUNT(*) FROM PRODUCT_OPTION WHERE PRODUCT_ID = v_id AND OPTION_STATUS = '판매중') = 0 THEN
            UPDATE PRODUCT SET PRODUCT_STATUS = '품절' WHERE PRODUCT_ID = v_id;
        END IF;
    END LOOP;
    CLOSE cur;
    UPDATE STOCK_RECEIPT SET RECEIPT_STATUS = '입고완료', COMPLETED_AT = NOW() WHERE RECEIPT_ID = 9101;
END//
DELIMITER ;
CALL PF_LOAD();
DROP PROCEDURE PF_LOAD;

-- 통합 시험용 옛 샘플 상품(101~107)은 진열하지 않음 (주문 기록은 그대로)
UPDATE PRODUCT SET PRODUCT_STATUS = '판매중지' WHERE PRODUCT_ID BETWEEN 101 AND 107;
SET @admin_id = NULL;

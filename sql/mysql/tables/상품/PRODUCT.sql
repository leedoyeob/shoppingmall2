-- ============================================================================
-- 상품 (PRODUCT) · 상품 영역
--   상품(스타일) 하나
-- 가리키는 표 (FK):
--   CATEGORY_ID → 카테고리(CATEGORY).CATEGORY_ID   [FKP_PRODUCT_CAT]
-- 이 표를 가리키는 표:
--   상담(CONSULTATION).PRODUCT_ID → PRODUCT_ID   [FKX_CONSULT_PRODUCT]
--   쿠폰(COUPON).TARGET_PRODUCT_ID → PRODUCT_ID   [FKX_COUPON_PRODUCT]
--   관심상품(INTEREST).PRODUCT_ID → PRODUCT_ID   [FKP_INTEREST_PRODUCT]
--   주문상세(ORDER_DETAIL).PRODUCT_ID → PRODUCT_ID   [FKX_ODETAIL_PRODUCT]
--   상품이력(PRODUCT_HISTORY).PRODUCT_ID → PRODUCT_ID   [FKP_PHIST_PRODUCT]
--   상품이미지(PRODUCT_IMAGE).PRODUCT_ID → PRODUCT_ID   [FKP_IMAGE_PRODUCT]
--   상품옵션(PRODUCT_OPTION).PRODUCT_ID → PRODUCT_ID   [FKP_OPTION_PRODUCT]
--   프로모션(PROMOTION).TARGET_PRODUCT_ID → PRODUCT_ID   [FKP_PROMO_TARGET]
--   연관상품(RELATED_PRODUCT).PRODUCT_ID → PRODUCT_ID   [FKP_REL_BASE]
--   연관상품(RELATED_PRODUCT).RELATED_PRODUCT_ID → PRODUCT_ID   [FKP_REL_TARGET]
--   상품후기(REVIEW).PRODUCT_ID → PRODUCT_ID   [FKX_REVIEW_PRODUCT]
--   사이즈실측(SIZE_SPEC).PRODUCT_ID → PRODUCT_ID   [FKP_SIZE_PRODUCT]
-- 칸 설명은 각 칸 COMMENT (이름 · 왜 있는지), 규칙은 CHECK·UNIQUE·FK와 아래 트리거. 원본: mmd/상품.mmd
-- ============================================================================
SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs;
SET FOREIGN_KEY_CHECKS = 0;
SET SESSION sql_mode = CONCAT(@@SESSION.sql_mode, ',PIPES_AS_CONCAT');

DROP TABLE IF EXISTS `PRODUCT`;
CREATE TABLE `PRODUCT` (
  `PRODUCT_ID` bigint NOT NULL AUTO_INCREMENT COMMENT '상품ID · 상품(스타일) 하나',
  `PRODUCT_CODE` varchar(20) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '상품코드 · 관리자가 부르는 상품 번호 (예 TS001)',
  `CATEGORY_ID` bigint NOT NULL COMMENT '카테고리ID · 이 상품이 들어갈 소분류 (메뉴·검색 분류)',
  `PRODUCT_STATUS` varchar(30) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '판매상태 · 지금 살 수 있는지 (판매중·품절·판매중지)',
  `SALE_TYPE` varchar(30) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '판매구분 · 파는 상품인지 사은품 전용(비매품)인지',
  `FREE_SHIPPING_YN` char(1) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '무료배송여부 · 이 상품이 들어간 주문은 기본 배송비를 받지 않으려고',
  `PRODUCT_NAME` varchar(200) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '상품명 · 화면에 보이는 이름',
  `SUMMARY` varchar(200) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '한줄설명 · 목록 카드에 보이는 짧은 소개',
  `GENDER` varchar(30) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '성별 · 남성·여성·공용 필터용',
  `SEASON_CODE` varchar(10) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '시즌 · 어느 시즌 상품인지 (예 26FW)',
  `PRODUCT_DESC` varchar(4000) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '상세설명 · 상세 페이지 설명 글',
  `ORIGINAL_PRICE` bigint NOT NULL COMMENT '정가 · 할인 전 가격',
  `SALE_PRICE` bigint NOT NULL COMMENT '판매가 · 실제로 파는 가격 (정가 이하)',
  `MATERIAL` varchar(200) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '소재 · 면 100% 같은 소재',
  `MADE_IN` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '제조국 · 만든 나라',
  `MANUFACTURER` varchar(100) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '제조사 · 만든 회사나 수입한 회사',
  `MADE_YM` varchar(7) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '제조연월 · 만든 연월',
  `CARE_INSTRUCTION` varchar(1000) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '세탁방법 · 세탁·취급 주의 사항',
  `QUALITY_GUARANTEE` varchar(500) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '품질보증기준 · 불량일 때 어떻게 보상하는지',
  `AS_PHONE` varchar(20) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT 'AS연락처 · A/S 책임자와 전화번호',
  `MODEL_HEIGHT` int DEFAULT NULL COMMENT '모델키 · 사진 속 모델 키',
  `MODEL_WEIGHT` int DEFAULT NULL COMMENT '모델몸무게 · 사진 속 모델 몸무게',
  `MODEL_TOP_SIZE` varchar(10) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '모델평소상의 · 모델이 평소 입는 상의 사이즈',
  `MODEL_BOTTOM_SIZE` varchar(10) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '모델평소하의 · 모델이 평소 입는 하의 사이즈',
  `MODEL_SHOE_SIZE` int DEFAULT NULL COMMENT '모델신발 · 모델 신발 사이즈',
  `MODEL_WEAR_SIZE` varchar(30) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '모델착용사이즈 · 이 상품에서 모델이 입은 사이즈',
  `CREATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '만든사람 · 이 행을 누가 만들었는지 (문제가 생기면 따라가 보려고)',
  `CREATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '만든일시 · 이 행을 언제 만들었는지',
  `UPDATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '고친사람 · 이 행을 마지막으로 누가 고쳤는지',
  `UPDATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '고친일시 · 이 행을 마지막으로 언제 고쳤는지',
  PRIMARY KEY (`PRODUCT_ID`),
  UNIQUE KEY `UQ_PRODUCT_CODE` (`PRODUCT_CODE`),
  KEY `FKP_PRODUCT_CAT` (`CATEGORY_ID`),
  CONSTRAINT `FKP_PRODUCT_CAT` FOREIGN KEY (`CATEGORY_ID`) REFERENCES `CATEGORY` (`CATEGORY_ID`),
  CONSTRAINT `CK_PRODUCT_GIFT` CHECK (((`SALE_TYPE` <> _utf8mb4'비매품') or (`SALE_PRICE` = 0))),
  CONSTRAINT `CK_PRODUCT_MADEYM` CHECK (regexp_like(`MADE_YM`,_utf8mb4'^[0-9]{4}-(0[1-9]|1[0-2])$')),
  CONSTRAINT `CK_PRODUCT_MODEL` CHECK (((ifnull(`MODEL_HEIGHT`,1) > 0) and (ifnull(`MODEL_WEIGHT`,1) > 0) and (ifnull(`MODEL_SHOE_SIZE`,1) > 0))),
  CONSTRAINT `CK_PRODUCT_PRICE` CHECK (((`SALE_PRICE` >= 0) and (`SALE_PRICE` <= `ORIGINAL_PRICE`))),
  CONSTRAINT `CK_PRODUCT_SEASON` CHECK (((`SEASON_CODE` is null) or regexp_like(`SEASON_CODE`,_utf8mb4'^[0-9]{2}(SS|FW)$'))),
  CONSTRAINT `CK_PRODUCT_VALUES` CHECK (((`SALE_TYPE` in (_utf8mb4'판매',_utf8mb4'비매품')) and (`GENDER` in (_utf8mb4'남성',_utf8mb4'여성',_utf8mb4'공용')) and (`PRODUCT_STATUS` in (_utf8mb4'판매중',_utf8mb4'품절',_utf8mb4'판매중지')) and (`FREE_SHIPPING_YN` in (_utf8mb4'Y',_utf8mb4'N'))))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_as_cs COMMENT='상품';

-- 트리거 4개
DELIMITER //
DROP TRIGGER IF EXISTS `TRG_PRODUCT_RULES_I`//
CREATE TRIGGER `TRG_PRODUCT_RULES_I` BEFORE INSERT ON `PRODUCT` FOR EACH ROW main: BEGIN
    DECLARE v_depth DECIMAL(20,4);
    DECLARE v_cnt DECIMAL(20,4);
    
    SELECT DEPTH INTO v_depth FROM CATEGORY WHERE CATEGORY_ID = NEW.CATEGORY_ID;
    IF v_depth <> 2 THEN SET @err_msg = IFNULL(SUBSTRING('-20401 ' || ('TRG_PRODUCT_RULES 상품은 소분류(2단계) 카테고리에만 넣음'), 1, 128), '-20401 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg; END IF;
    IF 0 AND NEW.SALE_TYPE = '판매' AND NULL = '비매품' THEN
        SELECT COUNT(*) INTO v_cnt FROM PROMOTION WHERE GIFT_PRODUCT_ID = NEW.PRODUCT_ID AND USE_YN = 'Y' AND END_AT > NOW();
        IF v_cnt > 0 THEN SET @err_msg = IFNULL(SUBSTRING('-20402 ' || ('TRG_PRODUCT_RULES 진행 중인 사은품 행사의 사은품은 판매 상품으로 못 바꿈'), 1, 128), '-20402 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg; END IF;
    END IF;
    IF 0 AND NEW.SALE_PRICE <> NULL THEN
        SELECT COUNT(*) INTO v_cnt FROM PROMOTION WHERE TARGET_PRODUCT_ID = NEW.PRODUCT_ID AND PROMOTION_TYPE = '특가' AND USE_YN = 'Y'
           AND END_AT > NOW() AND SPECIAL_PRICE >= NEW.SALE_PRICE;
        IF v_cnt > 0 THEN SET @err_msg = IFNULL(SUBSTRING('-20403 ' || ('TRG_PRODUCT_RULES 진행 중인 특가보다 판매가를 낮출 수 없음 (특가 먼저 조정)'), 1, 128), '-20403 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg; END IF;
    END IF;

END//

DROP TRIGGER IF EXISTS `TRG_PRODUCT_MAIN_IMAGE_I`//
CREATE TRIGGER `TRG_PRODUCT_MAIN_IMAGE_I` BEFORE INSERT ON `PRODUCT` FOR EACH ROW main: BEGIN
    DECLARE v_cnt DECIMAL(20,4);
    IF (NEW.PRODUCT_STATUS = '판매중') THEN

    IF IFNULL(@load_mode, 0) = 1 THEN LEAVE main; END IF;
    IF 0 AND NULL = '판매중' THEN LEAVE main; END IF;
    SELECT COUNT(*) INTO v_cnt FROM PRODUCT_IMAGE WHERE PRODUCT_ID = NEW.PRODUCT_ID AND IMAGE_TYPE = '대표';
    IF v_cnt = 0 THEN SET @err_msg = IFNULL(SUBSTRING('-20420 ' || ('TRG_PRODUCT_MAIN_IMAGE 대표 이미지가 없는 상품은 판매중으로 못 둠 (판매중지로 등록 → 대표 이미지 → 판매중)'), 1, 128), '-20420 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg; END IF;

    END IF;
END//

DROP TRIGGER IF EXISTS `TRG_PRODUCT_RULES_U`//
CREATE TRIGGER `TRG_PRODUCT_RULES_U` BEFORE UPDATE ON `PRODUCT` FOR EACH ROW main: BEGIN
    DECLARE v_depth DECIMAL(20,4);
    DECLARE v_cnt DECIMAL(20,4);
    IF (NOT (NEW.CATEGORY_ID <=> OLD.CATEGORY_ID) OR NOT (NEW.SALE_TYPE <=> OLD.SALE_TYPE) OR NOT (NEW.SALE_PRICE <=> OLD.SALE_PRICE)) THEN

    SELECT DEPTH INTO v_depth FROM CATEGORY WHERE CATEGORY_ID = NEW.CATEGORY_ID;
    IF v_depth <> 2 THEN SET @err_msg = IFNULL(SUBSTRING('-20401 ' || ('TRG_PRODUCT_RULES 상품은 소분류(2단계) 카테고리에만 넣음'), 1, 128), '-20401 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg; END IF;
    IF 1 AND NEW.SALE_TYPE = '판매' AND OLD.SALE_TYPE = '비매품' THEN
        SELECT COUNT(*) INTO v_cnt FROM PROMOTION WHERE GIFT_PRODUCT_ID = NEW.PRODUCT_ID AND USE_YN = 'Y' AND END_AT > NOW();
        IF v_cnt > 0 THEN SET @err_msg = IFNULL(SUBSTRING('-20402 ' || ('TRG_PRODUCT_RULES 진행 중인 사은품 행사의 사은품은 판매 상품으로 못 바꿈'), 1, 128), '-20402 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg; END IF;
    END IF;
    IF 1 AND NEW.SALE_PRICE <> OLD.SALE_PRICE THEN
        SELECT COUNT(*) INTO v_cnt FROM PROMOTION WHERE TARGET_PRODUCT_ID = NEW.PRODUCT_ID AND PROMOTION_TYPE = '특가' AND USE_YN = 'Y'
           AND END_AT > NOW() AND SPECIAL_PRICE >= NEW.SALE_PRICE;
        IF v_cnt > 0 THEN SET @err_msg = IFNULL(SUBSTRING('-20403 ' || ('TRG_PRODUCT_RULES 진행 중인 특가보다 판매가를 낮출 수 없음 (특가 먼저 조정)'), 1, 128), '-20403 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg; END IF;
    END IF;

    END IF;
END//

DROP TRIGGER IF EXISTS `TRG_PRODUCT_MAIN_IMAGE_U`//
CREATE TRIGGER `TRG_PRODUCT_MAIN_IMAGE_U` BEFORE UPDATE ON `PRODUCT` FOR EACH ROW main: BEGIN
    DECLARE v_cnt DECIMAL(20,4);
    IF (NOT (NEW.PRODUCT_STATUS <=> OLD.PRODUCT_STATUS)) AND (NEW.PRODUCT_STATUS = '판매중') THEN

    IF IFNULL(@load_mode, 0) = 1 THEN LEAVE main; END IF;
    IF 1 AND OLD.PRODUCT_STATUS = '판매중' THEN LEAVE main; END IF;
    SELECT COUNT(*) INTO v_cnt FROM PRODUCT_IMAGE WHERE PRODUCT_ID = NEW.PRODUCT_ID AND IMAGE_TYPE = '대표';
    IF v_cnt = 0 THEN SET @err_msg = IFNULL(SUBSTRING('-20420 ' || ('TRG_PRODUCT_MAIN_IMAGE 대표 이미지가 없는 상품은 판매중으로 못 둠 (판매중지로 등록 → 대표 이미지 → 판매중)'), 1, 128), '-20420 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg; END IF;

    END IF;
END//

DELIMITER ;
SET FOREIGN_KEY_CHECKS = 1;

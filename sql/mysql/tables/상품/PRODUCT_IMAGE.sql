-- ============================================================================
-- 상품이미지 (PRODUCT_IMAGE) · 상품 영역
--   어느 상품의 사진인지
-- 가리키는 표 (FK):
--   PRODUCT_ID → 상품(PRODUCT).PRODUCT_ID   [FKP_IMAGE_PRODUCT]
-- 칸 설명은 각 칸 COMMENT (이름 · 왜 있는지), 규칙은 CHECK·UNIQUE·FK와 아래 트리거. 원본: mmd/상품.mmd
-- ============================================================================
SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs;
SET FOREIGN_KEY_CHECKS = 0;
SET SESSION sql_mode = CONCAT(@@SESSION.sql_mode, ',PIPES_AS_CONCAT');

DROP TABLE IF EXISTS `PRODUCT_IMAGE`;
CREATE TABLE `PRODUCT_IMAGE` (
  `PRODUCT_ID` bigint NOT NULL COMMENT '상품ID · 어느 상품의 사진인지',
  `IMAGE_SEQ` int NOT NULL COMMENT '사진번호 · 한 상품 안에서 사진을 구분하는 번호',
  `IMAGE_TYPE` varchar(30) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '사진종류 · 대표(목록·주문 썸네일)·추가(상세 슬라이드)·상세 중 어디에 쓰는지',
  `COLOR_NAME` varchar(30) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '색상 · 이 색을 고르면 보여 줄 사진 (모든 색 공통이면 비어 있음)',
  `IMAGE_URL` varchar(300) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '사진경로 · 사진 파일이 있는 곳',
  `ALT_TEXT` varchar(200) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '사진설명 · 눈이 불편한 사람의 화면낭독기가 읽어 줄 설명 (웹 접근성)',
  `SORT_ORDER` int NOT NULL COMMENT '표시순서 · 같은 종류 안에서 보이는 순서',
  `DISPLAY_YN` char(1) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '보임여부 · 지우지 않고 숨기려고',
  `CREATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '만든사람 · 이 행을 누가 만들었는지 (문제가 생기면 따라가 보려고)',
  `CREATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '만든일시 · 이 행을 언제 만들었는지',
  `UPDATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '고친사람 · 이 행을 마지막으로 누가 고쳤는지',
  `UPDATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '고친일시 · 이 행을 마지막으로 언제 고쳤는지',
  PRIMARY KEY (`PRODUCT_ID`,`IMAGE_SEQ`),
  UNIQUE KEY `UX_IMAGE_MAIN` (((case when (`IMAGE_TYPE` = _utf8mb4'대표') then `PRODUCT_ID` end))),
  CONSTRAINT `FKP_IMAGE_PRODUCT` FOREIGN KEY (`PRODUCT_ID`) REFERENCES `PRODUCT` (`PRODUCT_ID`),
  CONSTRAINT `CK_IMAGE_VALUES` CHECK (((`IMAGE_TYPE` in (_utf8mb4'대표',_utf8mb4'추가',_utf8mb4'컬러',_utf8mb4'상세')) and (`DISPLAY_YN` in (_utf8mb4'Y',_utf8mb4'N'))))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_as_cs COMMENT='상품이미지';

-- 트리거 4개
DELIMITER //
DROP TRIGGER IF EXISTS `TRG_IMAGE_COLOR_I`//
CREATE TRIGGER `TRG_IMAGE_COLOR_I` BEFORE INSERT ON `PRODUCT_IMAGE` FOR EACH ROW BEGIN
    IF NEW.COLOR_NAME IS NOT NULL AND IFNULL(@load_mode, 0) = 0
       AND NOT EXISTS (SELECT 1 FROM PRODUCT_OPTION O WHERE O.PRODUCT_ID = NEW.PRODUCT_ID AND O.COLOR_NAME = NEW.COLOR_NAME) THEN
        SET @err_msg = SUBSTRING(CONCAT('-20423 TRG_IMAGE_COLOR 사진 색상(', NEW.COLOR_NAME, ')이 이 상품 옵션에 없음'), 1, 128);
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
END//

DROP TRIGGER IF EXISTS `TRG_IMAGE_MAIN_KEEP_U`//
CREATE TRIGGER `TRG_IMAGE_MAIN_KEEP_U` BEFORE UPDATE ON `PRODUCT_IMAGE` FOR EACH ROW main: BEGIN
    DECLARE v_cnt DECIMAL(20,4);
    IF (NOT (NEW.IMAGE_TYPE <=> OLD.IMAGE_TYPE) OR NOT (NEW.PRODUCT_ID <=> OLD.PRODUCT_ID)) AND (OLD.IMAGE_TYPE = '대표') THEN

    IF IFNULL(@load_mode, 0) = 1 THEN LEAVE main; END IF;
    IF 1 AND NEW.IMAGE_TYPE = '대표' AND NEW.PRODUCT_ID = OLD.PRODUCT_ID THEN LEAVE main; END IF;
    SELECT COUNT(*) INTO v_cnt FROM PRODUCT WHERE PRODUCT_ID = OLD.PRODUCT_ID AND PRODUCT_STATUS = '판매중';
    IF v_cnt > 0 THEN SET @err_msg = IFNULL(SUBSTRING('-20421 ' || ('TRG_IMAGE_MAIN_KEEP 판매중인 상품의 대표 이미지는 지우거나 바꿀 수 없음 (사진 교체는 경로 수정, 내리려면 판매중지 먼저)'), 1, 128), '-20421 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg; END IF;

    END IF;
END//

DROP TRIGGER IF EXISTS `TRG_IMAGE_COLOR_U`//
CREATE TRIGGER `TRG_IMAGE_COLOR_U` BEFORE UPDATE ON `PRODUCT_IMAGE` FOR EACH ROW BEGIN
    IF NEW.COLOR_NAME IS NOT NULL AND IFNULL(@load_mode, 0) = 0
       AND NOT (NEW.COLOR_NAME <=> OLD.COLOR_NAME AND NEW.PRODUCT_ID <=> OLD.PRODUCT_ID)
       AND NOT EXISTS (SELECT 1 FROM PRODUCT_OPTION O WHERE O.PRODUCT_ID = NEW.PRODUCT_ID AND O.COLOR_NAME = NEW.COLOR_NAME) THEN
        SET @err_msg = SUBSTRING(CONCAT('-20423 TRG_IMAGE_COLOR 사진 색상(', NEW.COLOR_NAME, ')이 이 상품 옵션에 없음'), 1, 128);
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
END//

DROP TRIGGER IF EXISTS `TRG_IMAGE_MAIN_KEEP_D`//
CREATE TRIGGER `TRG_IMAGE_MAIN_KEEP_D` BEFORE DELETE ON `PRODUCT_IMAGE` FOR EACH ROW main: BEGIN
    DECLARE v_cnt DECIMAL(20,4);
    IF (OLD.IMAGE_TYPE = '대표') THEN

    IF IFNULL(@load_mode, 0) = 1 THEN LEAVE main; END IF;
    IF 0 AND NULL = '대표' AND NULL = OLD.PRODUCT_ID THEN LEAVE main; END IF;
    SELECT COUNT(*) INTO v_cnt FROM PRODUCT WHERE PRODUCT_ID = OLD.PRODUCT_ID AND PRODUCT_STATUS = '판매중';
    IF v_cnt > 0 THEN SET @err_msg = IFNULL(SUBSTRING('-20421 ' || ('TRG_IMAGE_MAIN_KEEP 판매중인 상품의 대표 이미지는 지우거나 바꿀 수 없음 (사진 교체는 경로 수정, 내리려면 판매중지 먼저)'), 1, 128), '-20421 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg; END IF;

    END IF;
END//

DELIMITER ;
SET FOREIGN_KEY_CHECKS = 1;

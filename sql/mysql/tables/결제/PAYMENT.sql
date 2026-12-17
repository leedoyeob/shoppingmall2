-- ============================================================================
-- 결제 (PAYMENT) · 결제 영역
--   주문 한 건에 대한 돈 받기 전체를 묶는 행 (카드+계좌이체처럼 나눠 내도 하나로 묶음)
-- 가리키는 표 (FK):
--   ORDER_NO → 주문(ORDERS).ORDER_NO   [FK_PAYMENT_ORDER]
-- 이 표를 가리키는 표:
--   결제상세(PAYMENT_DETAIL).PAYMENT_ID → PAYMENT_ID   [FK_PDETAIL_PAYMENT]
-- 칸 설명은 각 칸 COMMENT (이름 · 왜 있는지), 규칙은 CHECK·UNIQUE·FK와 아래 트리거. 원본: mmd/결제.mmd
-- ============================================================================
SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs;
SET FOREIGN_KEY_CHECKS = 0;
SET SESSION sql_mode = CONCAT(@@SESSION.sql_mode, ',PIPES_AS_CONCAT');

DROP TABLE IF EXISTS `PAYMENT`;
CREATE TABLE `PAYMENT` (
  `PAYMENT_ID` bigint NOT NULL AUTO_INCREMENT COMMENT '결제ID · 주문 한 건에 대한 돈 받기 전체를 묶는 행 (카드+계좌이체처럼 나눠 내도 하나로 묶음)',
  `ORDER_NO` varchar(20) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '주문번호 · 어느 주문의 결제인지 (주문 하나에 결제 하나)',
  `PAY_STATUS` varchar(20) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT '미결제' COMMENT '결제상태 · 돈을 다 받았는지, 일부만 받았는지, 취소했는지',
  `PAID_AT` datetime DEFAULT NULL COMMENT '결제완료일시 · 처음으로 돈을 다 받은 때',
  `RECEIPT_TYPE` varchar(20) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '현금영수증종류 · 소득공제용인지 지출증빙용인지 (고객이 고른 대로 발급하려고)',
  `RECEIPT_ID_NO` varchar(20) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '현금영수증번호 · 현금영수증을 발급할 휴대폰번호나 사업자번호',
  `RECEIPT_DELIVERY` varchar(10) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT '이메일' COMMENT '영수증받는방법 · 영수증을 이메일로 받을지 상자에 넣어 받을지',
  `CREATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '만든사람 · 이 행을 누가 만들었는지 (문제가 생기면 따라가 보려고)',
  `CREATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '만든일시 · 이 행을 언제 만들었는지',
  `UPDATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '고친사람 · 이 행을 마지막으로 누가 고쳤는지',
  `UPDATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '고친일시 · 이 행을 마지막으로 언제 고쳤는지',
  PRIMARY KEY (`PAYMENT_ID`),
  UNIQUE KEY `UQ_PAYMENT_ORDER` (`ORDER_NO`),
  CONSTRAINT `FK_PAYMENT_ORDER` FOREIGN KEY (`ORDER_NO`) REFERENCES `ORDERS` (`ORDER_NO`),
  CONSTRAINT `CK_PAY_DELIVERY` CHECK ((`RECEIPT_DELIVERY` in (_utf8mb4'이메일',_utf8mb4'종이동봉'))),
  CONSTRAINT `CK_PAY_PAID_AT` CHECK ((((`PAY_STATUS` = _utf8mb4'미결제') and (`PAID_AT` is null)) or (`PAY_STATUS` <> _utf8mb4'미결제'))),
  CONSTRAINT `CK_PAY_PAID_AT2` CHECK (((`PAY_STATUS` <> _utf8mb4'결제완료') or (`PAID_AT` is not null))),
  CONSTRAINT `CK_PAY_RECEIPT` CHECK ((((`RECEIPT_TYPE` is null) and (`RECEIPT_ID_NO` is null)) or ((`RECEIPT_TYPE` is not null) and (`RECEIPT_TYPE` in (_utf8mb4'현금영수증소득공제',_utf8mb4'현금영수증지출증빙')) and (`RECEIPT_ID_NO` is not null)))),
  CONSTRAINT `CK_PAY_STATUS` CHECK ((`PAY_STATUS` in (_utf8mb4'미결제',_utf8mb4'부분결제',_utf8mb4'결제완료',_utf8mb4'부분취소',_utf8mb4'결제취소')))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_as_cs COMMENT='결제';

-- 트리거 7개
DELIMITER //
DROP TRIGGER IF EXISTS `TRG_PAY_ORDER_SUMS_I`//
CREATE TRIGGER `TRG_PAY_ORDER_SUMS_I` BEFORE INSERT ON `PAYMENT` FOR EACH ROW main: BEGIN
    DECLARE o_pa DECIMAL(20,4);
    DECLARE o_cd DECIMAL(20,4);
    DECLARE o_gd DECIMAL(20,4);
    DECLARE o_up DECIMAL(20,4);
    DECLARE d_pa DECIMAL(20,4);
    DECLARE d_cd DECIMAL(20,4);
    DECLARE d_gd DECIMAL(20,4);
    DECLARE d_up DECIMAL(20,4);
    DECLARE EXIT HANDLER FOR NOT FOUND BEGIN  END;
    IF (NEW.PAID_AT IS NOT NULL) THEN

    IF IFNULL(@load_mode, 0) = 1 OR (0 AND NULL IS NOT NULL) THEN LEAVE main; END IF;
    SELECT PRODUCT_AMOUNT, COUPON_DISCOUNT, GRADE_DISCOUNT, USED_POINT INTO o_pa, o_cd, o_gd, o_up FROM ORDERS WHERE ORDER_NO = NEW.ORDER_NO;
    SELECT IFNULL(SUM(ITEM_AMOUNT), 0), IFNULL(SUM(PRODUCT_COUPON_DISCOUNT + IFNULL(ITEM_COUPON_DISCOUNT, 0)), 0), IFNULL(SUM(IFNULL(ITEM_GRADE_DISCOUNT, 0)), 0), IFNULL(SUM(IFNULL(ITEM_USED_POINT, 0)), 0)
      INTO d_pa, d_cd, d_gd, d_up FROM ORDER_DETAIL WHERE ORDER_NO = NEW.ORDER_NO;
    IF o_pa <> d_pa OR o_cd <> d_cd OR o_gd <> d_gd OR o_up <> d_up THEN
        SET @err_msg = IFNULL(SUBSTRING('-20046 ' || ('TRG_PAY_ORDER_SUMS 주문 금액이 상품 줄 합계와 다름 (상품금액 ' || IFNULL(o_pa, '') || '/' || IFNULL(d_pa, '') || ', 쿠폰 ' || IFNULL(o_cd, '') || '/' || IFNULL(d_cd, '')
            || ', 등급 ' || IFNULL(o_gd, '') || '/' || IFNULL(d_gd, '') || ', 적립금 ' || IFNULL(o_up, '') || '/' || IFNULL(d_up, '') || ')'), 1, 128), '-20046 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    END IF;
END//

DROP TRIGGER IF EXISTS `TRG_PAY_GUARD_I`//
CREATE TRIGGER `TRG_PAY_GUARD_I` BEFORE INSERT ON `PAYMENT` FOR EACH ROW main: BEGIN
    DECLARE V_APPROVED DECIMAL(20,4);
    DECLARE V_CANCELED DECIMAL(20,4);
    DECLARE V_FINAL DECIMAL(20,4);
    
    
    IF 1 THEN
        IF IFNULL(@load_mode, 0) = 0 AND NEW.PAY_STATUS <> '미결제' THEN
            SELECT FINAL_AMOUNT INTO V_FINAL FROM ORDERS WHERE ORDER_NO = NEW.ORDER_NO;
            IF NOT (NEW.PAY_STATUS = '결제완료' AND V_FINAL = 0) THEN
                SET @err_msg = IFNULL(SUBSTRING('-20029 ' || ('새 결제는 미결제로 만들어야 함 (처음부터 결제완료는 0원 주문만)'), 1, 128), '-20029 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
            END IF;
        END IF;
        LEAVE main;
    END IF;
    IF FN_CHANGED(NEW.ORDER_NO, NULL) = 1 THEN
        SET @err_msg = IFNULL(SUBSTRING('-20029 ' || ('결제의 주문번호는 바꿀 수 없음'), 1, 128), '-20029 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    IF NULL IS NOT NULL AND FN_CHANGED(DATE_FORMAT(NEW.PAID_AT, '%Y%m%d%H%i%s'), DATE_FORMAT(NULL, '%Y%m%d%H%i%s')) = 1 THEN
        SET @err_msg = IFNULL(SUBSTRING('-20029 ' || ('결제완료일시(매출 기준)는 한 번 정해지면 바꿀 수 없음'), 1, 128), '-20029 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    IF NEW.PAY_STATUS <> NULL THEN
        IF NOT ((NULL = '미결제'   AND NEW.PAY_STATUS IN ('부분결제', '결제완료'))
             OR (NULL = '부분결제' AND NEW.PAY_STATUS IN ('결제완료', '부분취소', '결제취소'))
             OR (NULL = '결제완료' AND NEW.PAY_STATUS IN ('부분취소', '결제취소'))
             OR (NULL = '부분취소' AND NEW.PAY_STATUS IN ('부분결제', '결제완료', '결제취소'))) THEN
            SET @err_msg = IFNULL(SUBSTRING('-20029 ' || ('결제상태를 ' || NULL || ' → ' || IFNULL(NEW.PAY_STATUS, '') || ' 로 바꿀 수 없음 (상단 전이표)'), 1, 128), '-20029 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
        SELECT IFNULL(SUM(PAY_AMOUNT), 0) INTO V_APPROVED FROM PAYMENT_DETAIL
         WHERE PAYMENT_ID = NEW.PAYMENT_ID AND PAY_PURPOSE = '주문결제' AND APPROVAL_STATUS = '승인';
        SELECT IFNULL(SUM(C.CANCEL_AMOUNT), 0) INTO V_CANCELED FROM PAYMENT_CANCEL C JOIN PAYMENT_DETAIL D ON D.PAYMENT_DETAIL_ID = C.PAYMENT_DETAIL_ID
         WHERE D.PAYMENT_ID = NEW.PAYMENT_ID AND D.PAY_PURPOSE = '주문결제' AND C.CANCEL_TYPE = '주문취소' AND C.CANCEL_STATUS = '완료';
        SELECT FINAL_AMOUNT INTO V_FINAL FROM ORDERS WHERE ORDER_NO = NEW.ORDER_NO;
        IF NEW.PAY_STATUS = '결제완료' AND V_APPROVED - V_CANCELED < V_FINAL THEN
            SET @err_msg = IFNULL(SUBSTRING('-20029 ' || ('승인 합계 − 취소 합계(' || (V_APPROVED - V_CANCELED) || ')가 주문금액(' || IFNULL(V_FINAL, '') || ')보다 적어 결제완료로 바꿀 수 없음'), 1, 128), '-20029 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
        IF NEW.PAY_STATUS = '결제취소' AND V_APPROVED <> V_CANCELED THEN
            SET @err_msg = IFNULL(SUBSTRING('-20029 ' || ('아직 취소 안 된 승인(' || (V_APPROVED - V_CANCELED) || ')이 남아 결제취소로 바꿀 수 없음'), 1, 128), '-20029 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
    END IF;

END//

DROP TRIGGER IF EXISTS `TRG_PAY_SYS_I`//
CREATE TRIGGER `TRG_PAY_SYS_I` BEFORE INSERT ON `PAYMENT` FOR EACH ROW main: BEGIN
    
    
    IF 1 THEN
        IF IFNULL(@load_mode, 0) = 0 THEN SET NEW.CREATED_AT = NOW(); SET NEW.UPDATED_AT = NOW(); END IF;
    ELSEIF IFNULL(@load_mode, 0) = 0 AND FN_CHANGED(NEW.CREATED_BY, NULL) + FN_CHANGED(DATE_FORMAT(NEW.CREATED_AT, '%Y%m%d%H%i%s'), DATE_FORMAT(NULL, '%Y%m%d%H%i%s')) > 0 THEN
        SET @err_msg = IFNULL(SUBSTRING('-20035 ' || ('결제의 데이터최초생성자·생성일시는 바꿀 수 없음'), 1, 128), '-20035 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;

END//

DROP TRIGGER IF EXISTS `TRG_PAY_ORDER_SUMS_U`//
CREATE TRIGGER `TRG_PAY_ORDER_SUMS_U` BEFORE UPDATE ON `PAYMENT` FOR EACH ROW main: BEGIN
    DECLARE o_pa DECIMAL(20,4);
    DECLARE o_cd DECIMAL(20,4);
    DECLARE o_gd DECIMAL(20,4);
    DECLARE o_up DECIMAL(20,4);
    DECLARE d_pa DECIMAL(20,4);
    DECLARE d_cd DECIMAL(20,4);
    DECLARE d_gd DECIMAL(20,4);
    DECLARE d_up DECIMAL(20,4);
    DECLARE EXIT HANDLER FOR NOT FOUND BEGIN  END;
    IF (NOT (NEW.PAID_AT <=> OLD.PAID_AT)) AND (NEW.PAID_AT IS NOT NULL) THEN

    IF IFNULL(@load_mode, 0) = 1 OR (1 AND OLD.PAID_AT IS NOT NULL) THEN LEAVE main; END IF;
    SELECT PRODUCT_AMOUNT, COUPON_DISCOUNT, GRADE_DISCOUNT, USED_POINT INTO o_pa, o_cd, o_gd, o_up FROM ORDERS WHERE ORDER_NO = NEW.ORDER_NO;
    SELECT IFNULL(SUM(ITEM_AMOUNT), 0), IFNULL(SUM(PRODUCT_COUPON_DISCOUNT + IFNULL(ITEM_COUPON_DISCOUNT, 0)), 0), IFNULL(SUM(IFNULL(ITEM_GRADE_DISCOUNT, 0)), 0), IFNULL(SUM(IFNULL(ITEM_USED_POINT, 0)), 0)
      INTO d_pa, d_cd, d_gd, d_up FROM ORDER_DETAIL WHERE ORDER_NO = NEW.ORDER_NO;
    IF o_pa <> d_pa OR o_cd <> d_cd OR o_gd <> d_gd OR o_up <> d_up THEN
        SET @err_msg = IFNULL(SUBSTRING('-20046 ' || ('TRG_PAY_ORDER_SUMS 주문 금액이 상품 줄 합계와 다름 (상품금액 ' || IFNULL(o_pa, '') || '/' || IFNULL(d_pa, '') || ', 쿠폰 ' || IFNULL(o_cd, '') || '/' || IFNULL(d_cd, '')
            || ', 등급 ' || IFNULL(o_gd, '') || '/' || IFNULL(d_gd, '') || ', 적립금 ' || IFNULL(o_up, '') || '/' || IFNULL(d_up, '') || ')'), 1, 128), '-20046 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    END IF;
END//

DROP TRIGGER IF EXISTS `TRG_PAY_GUARD_U`//
CREATE TRIGGER `TRG_PAY_GUARD_U` BEFORE UPDATE ON `PAYMENT` FOR EACH ROW main: BEGIN
    DECLARE V_APPROVED DECIMAL(20,4);
    DECLARE V_CANCELED DECIMAL(20,4);
    DECLARE V_FINAL DECIMAL(20,4);
    
    
    IF 0 THEN
        IF IFNULL(@load_mode, 0) = 0 AND NEW.PAY_STATUS <> '미결제' THEN
            SELECT FINAL_AMOUNT INTO V_FINAL FROM ORDERS WHERE ORDER_NO = NEW.ORDER_NO;
            IF NOT (NEW.PAY_STATUS = '결제완료' AND V_FINAL = 0) THEN
                SET @err_msg = IFNULL(SUBSTRING('-20029 ' || ('새 결제는 미결제로 만들어야 함 (처음부터 결제완료는 0원 주문만)'), 1, 128), '-20029 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
            END IF;
        END IF;
        LEAVE main;
    END IF;
    IF FN_CHANGED(NEW.ORDER_NO, OLD.ORDER_NO) = 1 THEN
        SET @err_msg = IFNULL(SUBSTRING('-20029 ' || ('결제의 주문번호는 바꿀 수 없음'), 1, 128), '-20029 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    IF OLD.PAID_AT IS NOT NULL AND FN_CHANGED(DATE_FORMAT(NEW.PAID_AT, '%Y%m%d%H%i%s'), DATE_FORMAT(OLD.PAID_AT, '%Y%m%d%H%i%s')) = 1 THEN
        SET @err_msg = IFNULL(SUBSTRING('-20029 ' || ('결제완료일시(매출 기준)는 한 번 정해지면 바꿀 수 없음'), 1, 128), '-20029 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    IF NEW.PAY_STATUS <> OLD.PAY_STATUS THEN
        IF NOT ((OLD.PAY_STATUS = '미결제'   AND NEW.PAY_STATUS IN ('부분결제', '결제완료'))
             OR (OLD.PAY_STATUS = '부분결제' AND NEW.PAY_STATUS IN ('결제완료', '부분취소', '결제취소'))
             OR (OLD.PAY_STATUS = '결제완료' AND NEW.PAY_STATUS IN ('부분취소', '결제취소'))
             OR (OLD.PAY_STATUS = '부분취소' AND NEW.PAY_STATUS IN ('부분결제', '결제완료', '결제취소'))) THEN
            SET @err_msg = IFNULL(SUBSTRING('-20029 ' || ('결제상태를 ' || IFNULL(OLD.PAY_STATUS, '') || ' → ' || IFNULL(NEW.PAY_STATUS, '') || ' 로 바꿀 수 없음 (상단 전이표)'), 1, 128), '-20029 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
        SELECT IFNULL(SUM(PAY_AMOUNT), 0) INTO V_APPROVED FROM PAYMENT_DETAIL
         WHERE PAYMENT_ID = NEW.PAYMENT_ID AND PAY_PURPOSE = '주문결제' AND APPROVAL_STATUS = '승인';
        SELECT IFNULL(SUM(C.CANCEL_AMOUNT), 0) INTO V_CANCELED FROM PAYMENT_CANCEL C JOIN PAYMENT_DETAIL D ON D.PAYMENT_DETAIL_ID = C.PAYMENT_DETAIL_ID
         WHERE D.PAYMENT_ID = NEW.PAYMENT_ID AND D.PAY_PURPOSE = '주문결제' AND C.CANCEL_TYPE = '주문취소' AND C.CANCEL_STATUS = '완료';
        SELECT FINAL_AMOUNT INTO V_FINAL FROM ORDERS WHERE ORDER_NO = NEW.ORDER_NO;
        IF NEW.PAY_STATUS = '결제완료' AND V_APPROVED - V_CANCELED < V_FINAL THEN
            SET @err_msg = IFNULL(SUBSTRING('-20029 ' || ('승인 합계 − 취소 합계(' || (V_APPROVED - V_CANCELED) || ')가 주문금액(' || IFNULL(V_FINAL, '') || ')보다 적어 결제완료로 바꿀 수 없음'), 1, 128), '-20029 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
        IF NEW.PAY_STATUS = '결제취소' AND V_APPROVED <> V_CANCELED THEN
            SET @err_msg = IFNULL(SUBSTRING('-20029 ' || ('아직 취소 안 된 승인(' || (V_APPROVED - V_CANCELED) || ')이 남아 결제취소로 바꿀 수 없음'), 1, 128), '-20029 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
    END IF;

END//

DROP TRIGGER IF EXISTS `TRG_PAY_SYS_U`//
CREATE TRIGGER `TRG_PAY_SYS_U` BEFORE UPDATE ON `PAYMENT` FOR EACH ROW main: BEGIN
    
    IF (NOT (NEW.CREATED_BY <=> OLD.CREATED_BY) OR NOT (NEW.CREATED_AT <=> OLD.CREATED_AT)) THEN

    IF 0 THEN
        IF IFNULL(@load_mode, 0) = 0 THEN SET NEW.CREATED_AT = NOW(); SET NEW.UPDATED_AT = NOW(); END IF;
    ELSEIF IFNULL(@load_mode, 0) = 0 AND FN_CHANGED(NEW.CREATED_BY, OLD.CREATED_BY) + FN_CHANGED(DATE_FORMAT(NEW.CREATED_AT, '%Y%m%d%H%i%s'), DATE_FORMAT(OLD.CREATED_AT, '%Y%m%d%H%i%s')) > 0 THEN
        SET @err_msg = IFNULL(SUBSTRING('-20035 ' || ('결제의 데이터최초생성자·생성일시는 바꿀 수 없음'), 1, 128), '-20035 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;

    END IF;
END//

DROP TRIGGER IF EXISTS `TRG_PAY_NO_DELETE`//
CREATE TRIGGER `TRG_PAY_NO_DELETE` BEFORE DELETE ON `PAYMENT` FOR EACH ROW main: BEGIN
    
    
    IF IFNULL(@load_mode, 0) = 0 THEN
        SET @err_msg = IFNULL(SUBSTRING('-20032 ' || ('결제 행은 지울 수 없음 (5년 보존, 개인정보는 ''(파기)''로 덮어씀)'), 1, 128), '-20032 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;

END//

DELIMITER ;
SET FOREIGN_KEY_CHECKS = 1;

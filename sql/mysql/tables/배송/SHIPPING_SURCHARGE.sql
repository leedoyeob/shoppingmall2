-- ============================================================================
-- 배송추가금 (SHIPPING_SURCHARGE) · 배송 영역
--   주문 뒤에 생긴 배송비 차이 한 건 (주문 금액은 고정이라 더 받거나 돌려줄 돈을 따로 남김)
-- 가리키는 표 (FK):
--   ADMIN_ID → 관리자(ADMIN).ADMIN_ID   [FK_SSC_ADMIN]
--   PAYMENT_CANCEL_ID → 결제취소(PAYMENT_CANCEL).PAYMENT_CANCEL_ID   [FK_SSC_CANCEL]
--   PAYMENT_DETAIL_ID → 결제상세(PAYMENT_DETAIL).PAYMENT_DETAIL_ID   [FK_SSC_PAYMENT]
--   SHIPMENT_ID → 배송(SHIPMENT).SHIPMENT_ID   [FK_SSC_SHIPMENT]
-- 칸 설명은 각 칸 COMMENT (이름 · 왜 있는지), 규칙은 CHECK·UNIQUE·FK와 아래 트리거. 원본: mmd/배송.mmd
-- ============================================================================
SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs;
SET FOREIGN_KEY_CHECKS = 0;
SET SESSION sql_mode = CONCAT(@@SESSION.sql_mode, ',PIPES_AS_CONCAT');

DROP TABLE IF EXISTS `SHIPPING_SURCHARGE`;
CREATE TABLE `SHIPPING_SURCHARGE` (
  `SHIPPING_SURCHARGE_ID` bigint NOT NULL COMMENT '배송추가금ID · 주문 뒤에 생긴 배송비 차이 한 건 (주문 금액은 고정이라 더 받거나 돌려줄 돈을 따로 남김)',
  `SHIPMENT_ID` bigint NOT NULL COMMENT '배송ID · 어느 배송의 추가금인지',
  `SETTLE_DIRECTION` varchar(10) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT '받음' COMMENT '받을지돌려줄지 · 고객에게 더 받는 돈인지 돌려줄 돈인지',
  `SURCHARGE_TYPE` varchar(30) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '추가금종류 · 섬 주소로 바꿔서·택배로 바꿔서 더 받는지, 일반 주소로 바꿔서·직접 가져가서 돌려주는지',
  `AMOUNT` bigint NOT NULL COMMENT '금액 · 더 받거나 돌려줄 금액',
  `REASON` varchar(200) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '이유 · 어떻게 계산했는지 (우편번호 변경 내용 등)',
  `CHARGED_AT` datetime NOT NULL COMMENT '청구일시 · 추가금을 알린 때',
  `SURCHARGE_STATUS` varchar(20) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '처리상태 · 청구·결제완료·면제·취소 / 환불예정·환불완료 (안 낸 추가금이 있으면 출발하지 않으려고)',
  `PAYMENT_DETAIL_ID` bigint DEFAULT NULL COMMENT '결제상세ID · 추가금을 낸 결제',
  `PAYMENT_CANCEL_ID` bigint DEFAULT NULL COMMENT '결제취소ID · 돌려준 환불',
  `WAIVE_REASON` varchar(200) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '면제이유 · 받지 않기로 했다면 왜 (우리 실수 등)',
  `ADMIN_ID` varchar(50) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '처리관리자ID · 면제·취소한 관리자',
  `PROCESSED_AT` datetime DEFAULT NULL COMMENT '처리일시 · 결제·면제·취소·환불이 끝난 때',
  `CREATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '만든사람 · 이 행을 누가 만들었는지 (문제가 생기면 따라가 보려고)',
  `CREATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '만든일시 · 이 행을 언제 만들었는지',
  `UPDATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '고친사람 · 이 행을 마지막으로 누가 고쳤는지',
  `UPDATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '고친일시 · 이 행을 마지막으로 언제 고쳤는지',
  PRIMARY KEY (`SHIPPING_SURCHARGE_ID`),
  KEY `FK_SSC_SHIPMENT` (`SHIPMENT_ID`),
  KEY `FK_SSC_PAYMENT` (`PAYMENT_DETAIL_ID`),
  KEY `FK_SSC_ADMIN` (`ADMIN_ID`),
  KEY `FK_SSC_CANCEL` (`PAYMENT_CANCEL_ID`),
  CONSTRAINT `FK_SSC_ADMIN` FOREIGN KEY (`ADMIN_ID`) REFERENCES `ADMIN` (`ADMIN_ID`),
  CONSTRAINT `FK_SSC_CANCEL` FOREIGN KEY (`PAYMENT_CANCEL_ID`) REFERENCES `PAYMENT_CANCEL` (`PAYMENT_CANCEL_ID`),
  CONSTRAINT `FK_SSC_PAYMENT` FOREIGN KEY (`PAYMENT_DETAIL_ID`) REFERENCES `PAYMENT_DETAIL` (`PAYMENT_DETAIL_ID`),
  CONSTRAINT `FK_SSC_SHIPMENT` FOREIGN KEY (`SHIPMENT_ID`) REFERENCES `SHIPMENT` (`SHIPMENT_ID`),
  CONSTRAINT `CK_SSC_ADMIN` CHECK (((`SURCHARGE_STATUS` not in (_utf8mb4'면제',_utf8mb4'취소')) or (`ADMIN_ID` is not null))),
  CONSTRAINT `CK_SSC_AMOUNT` CHECK ((`AMOUNT` > 0)),
  CONSTRAINT `CK_SSC_DONE` CHECK ((((`SURCHARGE_STATUS` in (_utf8mb4'청구',_utf8mb4'환불예정')) and (`PROCESSED_AT` is null)) or ((`SURCHARGE_STATUS` not in (_utf8mb4'청구',_utf8mb4'환불예정')) and (`PROCESSED_AT` is not null)))),
  CONSTRAINT `CK_SSC_PAID` CHECK ((((`SURCHARGE_STATUS` = _utf8mb4'결제완료') and (`PAYMENT_DETAIL_ID` is not null)) or ((`SURCHARGE_STATUS` <> _utf8mb4'결제완료') and (`PAYMENT_DETAIL_ID` is null)))),
  CONSTRAINT `CK_SSC_REFUNDED` CHECK ((((`SURCHARGE_STATUS` = _utf8mb4'환불완료') and (`PAYMENT_CANCEL_ID` is not null)) or ((`SURCHARGE_STATUS` <> _utf8mb4'환불완료') and (`PAYMENT_CANCEL_ID` is null)))),
  CONSTRAINT `CK_SSC_STATUS` CHECK ((((`SETTLE_DIRECTION` = _utf8mb4'받음') and (`SURCHARGE_STATUS` in (_utf8mb4'청구',_utf8mb4'결제완료',_utf8mb4'면제',_utf8mb4'취소'))) or ((`SETTLE_DIRECTION` = _utf8mb4'돌려줌') and (`SURCHARGE_STATUS` in (_utf8mb4'환불예정',_utf8mb4'환불완료',_utf8mb4'취소'))))),
  CONSTRAINT `CK_SSC_TYPE` CHECK ((((`SETTLE_DIRECTION` = _utf8mb4'받음') and (`SURCHARGE_TYPE` in (_utf8mb4'도서산간주소변경',_utf8mb4'택배전환'))) or ((`SETTLE_DIRECTION` = _utf8mb4'돌려줌') and (`SURCHARGE_TYPE` in (_utf8mb4'도서산간환불',_utf8mb4'방문수령환불'))))),
  CONSTRAINT `CK_SSC_WAIVE` CHECK (((`SURCHARGE_STATUS` <> _utf8mb4'면제') or (`WAIVE_REASON` is not null)))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_as_cs COMMENT='배송추가금';

-- 트리거 2개
DELIMITER //
DROP TRIGGER IF EXISTS `TRG_SSC_ROW_I`//
CREATE TRIGGER `TRG_SSC_ROW_I` BEFORE INSERT ON `SHIPPING_SURCHARGE` FOR EACH ROW main: BEGIN
    DECLARE v_cnt DECIMAL(20,4);
    
    IF 0 AND NULL NOT IN ('청구', '환불예정') AND (IFNULL(@delivery_load, 0) = 0) THEN
        SET @err_msg = IFNULL(SUBSTRING('-20140 ' || ('TRG_SSC_ROW 끝난 추가금: 결제완료·면제·취소·환불완료된 행은 못 바꿈'), 1, 128), '-20140 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    IF NEW.ADMIN_ID IS NOT NULL AND (1 OR IFNULL(NULL, '-') <> NEW.ADMIN_ID) AND NOT FN_ADMIN_ACTIVE(NEW.ADMIN_ID) THEN
        SET @err_msg = IFNULL(SUBSTRING('-20120 ' || ('TRG_SSC_ROW 재직 관리자 아님: 퇴사·휴직·잠금 관리자는 처리할 수 없음'), 1, 128), '-20120 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    IF NEW.PAYMENT_DETAIL_ID IS NOT NULL THEN
        SELECT COUNT(*) INTO v_cnt FROM PAYMENT_DETAIL D JOIN PAYMENT P ON P.PAYMENT_ID = D.PAYMENT_ID JOIN ORDERS O ON O.ORDER_NO = P.ORDER_NO
         WHERE D.PAYMENT_DETAIL_ID = NEW.PAYMENT_DETAIL_ID AND D.PAY_PURPOSE = '추가배송비' AND D.APPROVAL_STATUS = '승인'
           AND D.PAY_AMOUNT = NEW.AMOUNT AND O.ORDER_NO = (SELECT ORDER_NO FROM SHIPMENT WHERE SHIPMENT_ID = NEW.SHIPMENT_ID);
        IF v_cnt = 0 THEN
            SET @err_msg = IFNULL(SUBSTRING('-20139 ' || ('TRG_SSC_ROW 결제 불일치: 같은 주문의 추가배송비 결제(승인, 금액 = 청구금액)여야 함'), 1, 128), '-20139 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
    END IF;
    
    IF NEW.PAYMENT_CANCEL_ID IS NOT NULL THEN
        SELECT COUNT(*) INTO v_cnt FROM PAYMENT_CANCEL C JOIN PAYMENT_DETAIL D ON D.PAYMENT_DETAIL_ID = C.PAYMENT_DETAIL_ID JOIN PAYMENT P ON P.PAYMENT_ID = D.PAYMENT_ID JOIN ORDERS O ON O.ORDER_NO = P.ORDER_NO
         WHERE C.PAYMENT_CANCEL_ID = NEW.PAYMENT_CANCEL_ID AND C.CANCEL_STATUS = '완료' AND C.CANCEL_AMOUNT = NEW.AMOUNT AND O.ORDER_NO = (SELECT ORDER_NO FROM SHIPMENT WHERE SHIPMENT_ID = NEW.SHIPMENT_ID);
        IF v_cnt = 0 THEN
            SET @err_msg = IFNULL(SUBSTRING('-20141 ' || ('TRG_SSC_ROW 환불 불일치: 같은 주문의 완료된 결제취소(금액 = 돌려줄 금액)여야 함'), 1, 128), '-20141 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
    END IF;

END//

DROP TRIGGER IF EXISTS `TRG_SSC_ROW_U`//
CREATE TRIGGER `TRG_SSC_ROW_U` BEFORE UPDATE ON `SHIPPING_SURCHARGE` FOR EACH ROW main: BEGIN
    DECLARE v_cnt DECIMAL(20,4);
    
    IF 1 AND OLD.SURCHARGE_STATUS NOT IN ('청구', '환불예정') AND (IFNULL(@delivery_load, 0) = 0) THEN
        SET @err_msg = IFNULL(SUBSTRING('-20140 ' || ('TRG_SSC_ROW 끝난 추가금: 결제완료·면제·취소·환불완료된 행은 못 바꿈'), 1, 128), '-20140 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    IF NEW.ADMIN_ID IS NOT NULL AND (0 OR IFNULL(OLD.ADMIN_ID, '-') <> NEW.ADMIN_ID) AND NOT FN_ADMIN_ACTIVE(NEW.ADMIN_ID) THEN
        SET @err_msg = IFNULL(SUBSTRING('-20120 ' || ('TRG_SSC_ROW 재직 관리자 아님: 퇴사·휴직·잠금 관리자는 처리할 수 없음'), 1, 128), '-20120 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    IF NEW.PAYMENT_DETAIL_ID IS NOT NULL THEN
        SELECT COUNT(*) INTO v_cnt FROM PAYMENT_DETAIL D JOIN PAYMENT P ON P.PAYMENT_ID = D.PAYMENT_ID JOIN ORDERS O ON O.ORDER_NO = P.ORDER_NO
         WHERE D.PAYMENT_DETAIL_ID = NEW.PAYMENT_DETAIL_ID AND D.PAY_PURPOSE = '추가배송비' AND D.APPROVAL_STATUS = '승인'
           AND D.PAY_AMOUNT = NEW.AMOUNT AND O.ORDER_NO = (SELECT ORDER_NO FROM SHIPMENT WHERE SHIPMENT_ID = NEW.SHIPMENT_ID);
        IF v_cnt = 0 THEN
            SET @err_msg = IFNULL(SUBSTRING('-20139 ' || ('TRG_SSC_ROW 결제 불일치: 같은 주문의 추가배송비 결제(승인, 금액 = 청구금액)여야 함'), 1, 128), '-20139 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
    END IF;
    
    IF NEW.PAYMENT_CANCEL_ID IS NOT NULL THEN
        SELECT COUNT(*) INTO v_cnt FROM PAYMENT_CANCEL C JOIN PAYMENT_DETAIL D ON D.PAYMENT_DETAIL_ID = C.PAYMENT_DETAIL_ID JOIN PAYMENT P ON P.PAYMENT_ID = D.PAYMENT_ID JOIN ORDERS O ON O.ORDER_NO = P.ORDER_NO
         WHERE C.PAYMENT_CANCEL_ID = NEW.PAYMENT_CANCEL_ID AND C.CANCEL_STATUS = '완료' AND C.CANCEL_AMOUNT = NEW.AMOUNT AND O.ORDER_NO = (SELECT ORDER_NO FROM SHIPMENT WHERE SHIPMENT_ID = NEW.SHIPMENT_ID);
        IF v_cnt = 0 THEN
            SET @err_msg = IFNULL(SUBSTRING('-20141 ' || ('TRG_SSC_ROW 환불 불일치: 같은 주문의 완료된 결제취소(금액 = 돌려줄 금액)여야 함'), 1, 128), '-20141 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
    END IF;

END//

DELIMITER ;
SET FOREIGN_KEY_CHECKS = 1;

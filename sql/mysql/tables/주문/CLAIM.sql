-- ============================================================================
-- 취소교환반품 (CLAIM) · 주문 영역
--   취소·교환·반품 신청 한 건
-- 가리키는 표 (FK):
--   ORDER_NO,ORDER_CODE → 주문상세(ORDER_DETAIL).ORDER_NO,ORDER_CODE   [FK_CLAIM_ODETAIL]
--   CONSULT_ID → 상담(CONSULTATION).CONSULT_ID   [FKX_CLAIM_CONSULT]
--   EXCHANGE_PRODUCT_ID,EXCHANGE_OPTION_SEQ → 상품옵션(PRODUCT_OPTION).PRODUCT_ID,OPTION_SEQ   [FKX_CLAIM_EXOPTION]
-- 이 표를 가리키는 표:
--   반품검수(CLAIM_INSPECTION).CLAIM_ID → CLAIM_ID   [FK_CINSP_CLAIM]
--   발송상품(DISPATCH_ITEM).CLAIM_ID → CLAIM_ID   [FK_DPI_CLAIM]
--   알림발송(NOTIFICATION).CLAIM_ID → CLAIM_ID   [FKX_NOTI_CLAIM]
--   주문이력(ORDER_HISTORY).CLAIM_ID → CLAIM_ID   [FK_OHIST_CLAIM]
--   결제취소(PAYMENT_CANCEL).CLAIM_ID → CLAIM_ID   [FK_PCANCEL_CLAIM]
--   결제상세(PAYMENT_DETAIL).CLAIM_ID → CLAIM_ID   [FK_PDETAIL_CLAIM]
--   상품이력(PRODUCT_HISTORY).CLAIM_ID → CLAIM_ID   [FKX_PHIST_CLAIM]
-- 칸 설명은 각 칸 COMMENT (이름 · 왜 있는지), 규칙은 CHECK·UNIQUE·FK와 아래 트리거. 원본: mmd/주문.mmd
-- ============================================================================
SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs;
SET FOREIGN_KEY_CHECKS = 0;
SET SESSION sql_mode = CONCAT(@@SESSION.sql_mode, ',PIPES_AS_CONCAT');

DROP TABLE IF EXISTS `CLAIM`;
CREATE TABLE `CLAIM` (
  `CLAIM_ID` bigint NOT NULL AUTO_INCREMENT COMMENT '취소교환반품ID · 취소·교환·반품 신청 한 건',
  `ORDER_NO` varchar(20) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '주문번호 · 신청한 주문',
  `ORDER_CODE` int DEFAULT NULL COMMENT '줄번호 · 신청한 상품 줄 (상품 줄 단위로 신청)',
  `CONSULT_ID` bigint DEFAULT NULL COMMENT '상담ID · 상담을 거쳐 접수했다면 그 상담 (어떤 대화 끝에 접수됐는지 보려고)',
  `CLAIM_STATUS` varchar(30) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '신청상태 · 신청이 지금 어느 단계인지 (접수·승인·회수중·완료·거절·철회)',
  `REQUESTED_AT` datetime DEFAULT NULL COMMENT '신청일시 · 고객이 신청한 때',
  `COMPLETED_AT` datetime DEFAULT NULL COMMENT '완료일시 · 처리가 끝난 때',
  `WITHDRAWN_AT` datetime DEFAULT NULL COMMENT '철회일시 · 고객이 신청을 거둬들인 때',
  `REJECT_REASON` varchar(500) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '거절이유 · 신청을 거절했다면 왜 (고객 안내용)',
  `CLAIM_TYPE` varchar(30) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '신청종류 · 취소인지 교환인지 반품인지',
  `CLAIM_QTY` int NOT NULL COMMENT '신청수량 · 몇 개를 신청했는지 (주문 수량보다 많이 신청할 수 없음)',
  `REASON_TYPE` varchar(30) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '신청이유 · 단순변심·불량·오배송처럼 왜 신청했는지',
  `REASON_DETAIL` varchar(1000) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '고객이쓴이유 · 고객이 직접 쓴 자세한 이유',
  `REQUESTED_BY` varchar(30) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '신청한사람 · 고객이 신청했는지 관리자가 대신 접수했는지',
  `FAULT_PARTY` varchar(30) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '누구잘못 · 고객 사정인지 판매자 잘못인지',
  `PHOTO_URL_1` varchar(300) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '첨부사진1 · 불량·파손을 보여 주는 사진이나 서류',
  `PHOTO_URL_2` varchar(300) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '첨부사진2 · 두 번째 사진',
  `PHOTO_URL_3` varchar(300) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '첨부사진3 · 세 번째 사진',
  `GUARDIAN_VERIFIED_AT` datetime DEFAULT NULL COMMENT '보호자확인일시 · 보호자 동의 없는 미성년자 주문 취소일 때 보호자임을 서류로 확인한 때',
  `RETURN_DUE_DATE` datetime DEFAULT NULL COMMENT '회수기한 · 반품·교환 상품을 이날까지 보내 달라고 안내한 날',
  `RECEIVED_AT` datetime DEFAULT NULL COMMENT '입고일시 · 돌려받은 상품이 창고에 들어온 때',
  `EXCHANGE_PRODUCT_ID` bigint DEFAULT NULL COMMENT '교환상품ID · 교환으로 새로 보낼 상품 (원래 산 상품과 같아야 함)',
  `EXCHANGE_OPTION_SEQ` int DEFAULT NULL COMMENT '교환옵션번호 · 교환으로 받을 옵션 (예 M → L)',
  `RETURN_FEE` bigint DEFAULT NULL COMMENT '반품배송비 · 고객이 내는 반품 배송비 (판매자 잘못이면 0)',
  `REMOTE_RETURN_FEE` bigint NOT NULL DEFAULT '0' COMMENT '도서산간반품배송비 · 제주·섬에서 회수할 때 더 드는 배송비',
  `RETURN_FEE_METHOD` varchar(30) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '반품배송비받는방법 · 반품 배송비를 환불금에서 뺄지, 상자에 넣어 보낼지, 따로 결제할지',
  `SHIPPING_REFUND` bigint DEFAULT NULL COMMENT '돌려줄배송비 · 처음 낸 배송비를 돌려줄 금액 (전체 취소·판매자 잘못일 때)',
  `SHIPPING_DEDUCTION` bigint DEFAULT NULL COMMENT '무료배송취소차감 · 일부 반품으로 무료배송 기준 아래가 되면 환불금에서 빼는 배송비',
  `REFUND_AMOUNT` bigint DEFAULT NULL COMMENT '환불예정금액 · 고객에게 돌려줄 돈 (배송비를 더하고 뺀 뒤)',
  `RESTORED_POINT` bigint DEFAULT NULL COMMENT '돌려줄적립금 · 돌려줄 사용 적립금',
  `COUPON_RESTORE_YN` char(1) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '쿠폰돌려줌여부 · 쓴 쿠폰을 다시 쓸 수 있게 돌려줬는지',
  `CREATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '만든사람 · 이 행을 누가 만들었는지 (문제가 생기면 따라가 보려고)',
  `CREATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '만든일시 · 이 행을 언제 만들었는지',
  `UPDATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '고친사람 · 이 행을 마지막으로 누가 고쳤는지',
  `UPDATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '고친일시 · 이 행을 마지막으로 언제 고쳤는지',
  PRIMARY KEY (`CLAIM_ID`),
  KEY `FK_CLAIM_ODETAIL` (`ORDER_NO`,`ORDER_CODE`),
  KEY `FKX_CLAIM_CONSULT` (`CONSULT_ID`),
  KEY `FKX_CLAIM_EXOPTION` (`EXCHANGE_PRODUCT_ID`,`EXCHANGE_OPTION_SEQ`),
  CONSTRAINT `FK_CLAIM_ODETAIL` FOREIGN KEY (`ORDER_NO`, `ORDER_CODE`) REFERENCES `ORDER_DETAIL` (`ORDER_NO`, `ORDER_CODE`),
  CONSTRAINT `FKX_CLAIM_CONSULT` FOREIGN KEY (`CONSULT_ID`) REFERENCES `CONSULTATION` (`CONSULT_ID`),
  CONSTRAINT `FKX_CLAIM_EXOPTION` FOREIGN KEY (`EXCHANGE_PRODUCT_ID`, `EXCHANGE_OPTION_SEQ`) REFERENCES `PRODUCT_OPTION` (`PRODUCT_ID`, `OPTION_SEQ`),
  CONSTRAINT `CK_CLAIM_FEE_METHOD` CHECK (((`RETURN_FEE_METHOD` is null) or (`RETURN_FEE_METHOD` in (_utf8mb4'환불금차감',_utf8mb4'동봉',_utf8mb4'별도결제')))),
  CONSTRAINT `CK_CLAIM_QTY` CHECK ((`CLAIM_QTY` >= 1)),
  CONSTRAINT `CK_CLAIM_REASON` CHECK (((`REASON_TYPE` is null) or (`REASON_TYPE` in (_utf8mb4'단순변심',_utf8mb4'상품불량',_utf8mb4'오배송',_utf8mb4'증정품회수',_utf8mb4'법정대리인취소')))),
  CONSTRAINT `CK_CLAIM_REMOTE_FEE` CHECK (((`REMOTE_RETURN_FEE` >= 0) and ((`FAULT_PARTY` is null) or (not((`FAULT_PARTY` like _utf8mb4'판매자%'))) or (`REMOTE_RETURN_FEE` = 0)))),
  CONSTRAINT `CK_CLAIM_RETURN` CHECK ((((`CLAIM_TYPE` in (_utf8mb4'반품',_utf8mb4'교환')) or ((`RETURN_DUE_DATE` is null) and (`RECEIVED_AT` is null))) and ((`CLAIM_TYPE` <> _utf8mb4'반품') or (`CLAIM_STATUS` <> _utf8mb4'완료') or (`RECEIVED_AT` is not null)))),
  CONSTRAINT `CK_CLAIM_STATUS` CHECK (((`CLAIM_STATUS` is null) or (`CLAIM_STATUS` in (_utf8mb4'접수',_utf8mb4'승인',_utf8mb4'회수중',_utf8mb4'완료',_utf8mb4'거절',_utf8mb4'철회')))),
  CONSTRAINT `CK_CLAIM_WITHDRAWN` CHECK ((((`CLAIM_STATUS` = _utf8mb4'철회') and (`WITHDRAWN_AT` is not null)) or ((ifnull(`CLAIM_STATUS`,_utf8mb4'-') <> _utf8mb4'철회') and (`WITHDRAWN_AT` is null)))),
  CONSTRAINT `CK_CLAIM_YN` CHECK ((ifnull(`COUPON_RESTORE_YN`,_utf8mb4'N') in (_utf8mb4'Y',_utf8mb4'N')))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_as_cs COMMENT='취소교환반품';

-- 트리거 6개
DELIMITER //
DROP TRIGGER IF EXISTS `TRG_CLAIM_QTY_LOCK_I`//
CREATE TRIGGER `TRG_CLAIM_QTY_LOCK_I` BEFORE INSERT ON `CLAIM` FOR EACH ROW main: BEGIN
    DECLARE v DECIMAL(20,4);
    DECLARE EXIT HANDLER FOR NOT FOUND BEGIN  END;
    
    SELECT 1 INTO v FROM ORDER_DETAIL WHERE ORDER_NO = NEW.ORDER_NO AND ORDER_CODE = NEW.ORDER_CODE FOR UPDATE;
END//

DROP TRIGGER IF EXISTS `TRG_CLAIM_QTY_I`//
CREATE TRIGGER `TRG_CLAIM_QTY_I` AFTER INSERT ON `CLAIM` FOR EACH ROW main: BEGIN
    DECLARE v_cnt DECIMAL(20,4);
    
    SELECT COUNT(*) INTO v_cnt FROM (
        SELECT C.ORDER_NO, C.ORDER_CODE, SUM(C.CLAIM_QTY) Q FROM CLAIM C
         WHERE IFNULL(C.CLAIM_STATUS, '접수') NOT IN ('철회', '거절') GROUP BY C.ORDER_NO, C.ORDER_CODE) X
      JOIN ORDER_DETAIL D ON D.ORDER_NO = X.ORDER_NO AND D.ORDER_CODE = X.ORDER_CODE
     WHERE X.Q > D.QUANTITY;
    IF v_cnt > 0 THEN
        SET @err_msg = IFNULL(SUBSTRING('-20039 ' || ('TRG_CLAIM_QTY 신청수량 초과: 철회·거절이 아닌 같은 상품 줄 신청 합계 ≤ 주문수량'), 1, 128), '-20039 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;

END//

DROP TRIGGER IF EXISTS `TRG_CLAIM_QTY_LOCK_U`//
CREATE TRIGGER `TRG_CLAIM_QTY_LOCK_U` BEFORE UPDATE ON `CLAIM` FOR EACH ROW main: BEGIN
    DECLARE v DECIMAL(20,4);
    DECLARE EXIT HANDLER FOR NOT FOUND BEGIN  END;
    IF (NOT (NEW.ORDER_NO <=> OLD.ORDER_NO) OR NOT (NEW.ORDER_CODE <=> OLD.ORDER_CODE) OR NOT (NEW.CLAIM_QTY <=> OLD.CLAIM_QTY) OR NOT (NEW.CLAIM_STATUS <=> OLD.CLAIM_STATUS)) THEN

    SELECT 1 INTO v FROM ORDER_DETAIL WHERE ORDER_NO = NEW.ORDER_NO AND ORDER_CODE = NEW.ORDER_CODE FOR UPDATE;
    END IF;
END//

DROP TRIGGER IF EXISTS `TRG_CLAIM_WITHDRAW`//
CREATE TRIGGER `TRG_CLAIM_WITHDRAW` BEFORE UPDATE ON `CLAIM` FOR EACH ROW main: BEGIN
    DECLARE V_CNT DECIMAL(20,4);
    IF (NOT (NEW.CLAIM_STATUS <=> OLD.CLAIM_STATUS)) AND (NEW.CLAIM_STATUS = '철회' AND IFNULL(OLD.CLAIM_STATUS, '-') <> '철회') THEN

    IF OLD.CLAIM_STATUS IN ('완료', '거절') THEN
        SET @err_msg = IFNULL(SUBSTRING('-20014 ' || ('완료·거절된 신청은 철회할 수 없음 (지금 ' || IFNULL(OLD.CLAIM_STATUS, '') || ')'), 1, 128), '-20014 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    SELECT COUNT(*) INTO V_CNT FROM PAYMENT_CANCEL WHERE CLAIM_ID = NEW.CLAIM_ID AND CANCEL_STATUS IN ('요청', '처리중', '완료');
    IF V_CNT > 0 THEN
        SET @err_msg = IFNULL(SUBSTRING('-20014 ' || ('환불이 이미 진행된 신청은 철회할 수 없음 (새 주문으로 재구매 안내)'), 1, 128), '-20014 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;

    END IF;
END//

DROP TRIGGER IF EXISTS `TRG_CLAIM_STATUS_FLOW`//
CREATE TRIGGER `TRG_CLAIM_STATUS_FLOW` BEFORE UPDATE ON `CLAIM` FOR EACH ROW main: BEGIN
    -- TODO 선언: END
    IF (NOT (NEW.CLAIM_STATUS <=> OLD.CLAIM_STATUS)) AND (IFNULL(NEW.CLAIM_STATUS, '-') <> IFNULL(OLD.CLAIM_STATUS, '-') AND IFNULL(NEW.CLAIM_STATUS, '-') <> '철회') THEN

    IF IFNULL(@load_mode, 0) = 1 OR IFNULL(NEW.CLAIM_STATUS, '-') NOT IN ('접수', '승인', '회수중', '완료', '거절') THEN LEAVE main; END IF;
    IF OLD.CLAIM_STATUS IN ('완료', '거절', '철회') OR (CASE IFNULL(NEW.CLAIM_STATUS, '접수') WHEN '접수' THEN 1 WHEN '승인' THEN 2 WHEN '회수중' THEN 3 ELSE 9 END) < (CASE IFNULL(OLD.CLAIM_STATUS, '접수') WHEN '접수' THEN 1 WHEN '승인' THEN 2 WHEN '회수중' THEN 3 ELSE 9 END) THEN
        SET @err_msg = IFNULL(SUBSTRING('-20042 ' || ('TRG_CLAIM_STATUS_FLOW 신청 상태를 ' || IFNULL(OLD.CLAIM_STATUS, '접수') || ' → ' || IFNULL(NEW.CLAIM_STATUS, '') || '로 바꿀 수 없음 (끝난 신청은 새 신청으로)'), 1, 128), '-20042 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;

    END IF;
END//

DROP TRIGGER IF EXISTS `TRG_CLAIM_QTY_U`//
CREATE TRIGGER `TRG_CLAIM_QTY_U` AFTER UPDATE ON `CLAIM` FOR EACH ROW main: BEGIN
    DECLARE v_cnt DECIMAL(20,4);
    IF (NOT (NEW.ORDER_NO <=> OLD.ORDER_NO) OR NOT (NEW.ORDER_CODE <=> OLD.ORDER_CODE) OR NOT (NEW.CLAIM_QTY <=> OLD.CLAIM_QTY) OR NOT (NEW.CLAIM_STATUS <=> OLD.CLAIM_STATUS)) THEN

    SELECT COUNT(*) INTO v_cnt FROM (
        SELECT C.ORDER_NO, C.ORDER_CODE, SUM(C.CLAIM_QTY) Q FROM CLAIM C
         WHERE IFNULL(C.CLAIM_STATUS, '접수') NOT IN ('철회', '거절') GROUP BY C.ORDER_NO, C.ORDER_CODE) X
      JOIN ORDER_DETAIL D ON D.ORDER_NO = X.ORDER_NO AND D.ORDER_CODE = X.ORDER_CODE
     WHERE X.Q > D.QUANTITY;
    IF v_cnt > 0 THEN
        SET @err_msg = IFNULL(SUBSTRING('-20039 ' || ('TRG_CLAIM_QTY 신청수량 초과: 철회·거절이 아닌 같은 상품 줄 신청 합계 ≤ 주문수량'), 1, 128), '-20039 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;

    END IF;
END//

DELIMITER ;
SET FOREIGN_KEY_CHECKS = 1;

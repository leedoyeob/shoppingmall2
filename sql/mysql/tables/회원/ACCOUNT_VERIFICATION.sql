-- ============================================================================
-- 계좌인증요청 (ACCOUNT_VERIFICATION) · 회원 영역
--   고객 계좌가 진짜 고객 것인지 1원을 보내 확인하는 한 건 (환불을 엉뚱한 계좌로 보내지 않으려고)
-- 가리키는 표 (FK):
--   GUEST_ID → 비회원(GUEST).GUEST_ID   [FKM_AVR_GUEST]
--   MEMBER_ID → 회원(MEMBER).MEMBER_ID   [FKM_AVR_MEMBER]
--   BANK_CODE → 금융기관(FINANCIAL_INSTITUTION).INSTITUTION_CODE   [FKX_AVR_BANK]
--   PAYMENT_CANCEL_ID → 결제취소(PAYMENT_CANCEL).PAYMENT_CANCEL_ID   [FKX_AVR_CANCEL]
--   ORDER_NO → 주문(ORDERS).ORDER_NO   [FKX_AVR_ORDER]
-- 이 표를 가리키는 표:
--   계좌인증이력(ACCOUNT_VERIFY_HISTORY).ACCOUNT_VERIFY_ID → ACCOUNT_VERIFY_ID   [FKM_AVH_REQUEST]
--   회원인증계좌(MEMBER_BANK_ACCOUNT).ACCOUNT_VERIFY_ID → ACCOUNT_VERIFY_ID   [FKM_MBA_REQUEST]
--   환불계좌(REFUND_ACCOUNT).ACCOUNT_VERIFY_ID → ACCOUNT_VERIFY_ID   [FKM_RFA_REQUEST]
-- 칸 설명은 각 칸 COMMENT (이름 · 왜 있는지), 규칙은 CHECK·UNIQUE·FK와 아래 트리거. 원본: mmd/회원.mmd
-- ============================================================================
SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs;
SET FOREIGN_KEY_CHECKS = 0;
SET SESSION sql_mode = CONCAT(@@SESSION.sql_mode, ',PIPES_AS_CONCAT');

DROP TABLE IF EXISTS `ACCOUNT_VERIFICATION`;
CREATE TABLE `ACCOUNT_VERIFICATION` (
  `ACCOUNT_VERIFY_ID` bigint NOT NULL AUTO_INCREMENT COMMENT '계좌인증요청ID · 고객 계좌가 진짜 고객 것인지 1원을 보내 확인하는 한 건 (환불을 엉뚱한 계좌로 보내지 않으려고)',
  `MEMBER_ID` bigint DEFAULT NULL COMMENT '회원ID · 확인을 요청한 회원',
  `GUEST_ID` bigint DEFAULT NULL COMMENT '비회원ID · 확인을 요청한 비회원 (그 주문에서만 씀)',
  `ORDER_NO` varchar(20) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '주문번호 · 어느 주문 때문에 확인하는지',
  `PAYMENT_CANCEL_ID` bigint DEFAULT NULL COMMENT '결제취소ID · 환불 계좌 확인이면 그 환불',
  `VERIFY_PURPOSE` varchar(30) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '확인목적 · 산 사람 본인 계좌인지 확인인지, 환불 받을 계좌 확인인지',
  `BANK_CODE` varchar(10) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '은행코드 · 계좌의 은행',
  `ACCOUNT_NO_ENC` varchar(500) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '계좌번호암호문 · 계좌번호 (암호화해서 저장)',
  `ACCOUNT_HASH` varchar(64) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '계좌식별값 · 같은 계좌인지 찾는 값 (계좌번호를 풀지 않고 비교하려고)',
  `INPUT_HOLDER_NAME` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '입력예금주 · 고객이 적은 예금주',
  `VERIFIED_HOLDER_NAME` varchar(50) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '확인된예금주 · 은행이 알려 준 실제 예금주',
  `CODE_HASH` varchar(128) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '확인코드해시 · 1원 송금에 적힌 확인 코드 (원문 대신 해시)',
  `TRANSFER_MEMO` varchar(100) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '송금표시문구 · 1원 송금 내역에 보이는 글자',
  `PROVIDER_TX_ID` varchar(100) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '송금거래번호 · 1원 송금 거래 번호',
  `VERIFY_STATUS` varchar(20) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '확인상태 · 요청·송금함·확인됨·실패·만료·취소',
  `FAIL_COUNT` int NOT NULL DEFAULT '0' COMMENT '실패횟수 · 코드를 틀린 횟수 (너무 많으면 막으려고)',
  `LAST_FAIL_REASON` varchar(500) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '마지막실패이유 · 마지막으로 실패한 이유',
  `HOLDER_MATCH_RESULT` varchar(20) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '예금주일치결과 · 예금주가 산 사람과 같은지, 다른 사람이지만 본인 확인을 했는지, 다른지',
  `HOLDER_IDENTITY_RESULT` varchar(20) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '다른예금주확인결과 · 예금주가 다른 사람이면 그 사람의 본인 확인 결과 (확인 없이 다른 사람 계좌로 환불하지 않으려고)',
  `HOLDER_IDENTITY_TX_ID` varchar(100) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '다른예금주확인번호 · 그 본인 확인의 거래 번호 (증거)',
  `HOLDER_IDENTITY_AT` datetime DEFAULT NULL COMMENT '다른예금주확인일시 · 그 본인 확인을 한 때',
  `REQUESTED_AT` datetime NOT NULL COMMENT '요청일시 · 확인을 요청한 때',
  `TRANSFERRED_AT` datetime DEFAULT NULL COMMENT '송금일시 · 1원을 보낸 때',
  `VERIFIED_AT` datetime DEFAULT NULL COMMENT '확인일시 · 코드가 맞아 확인된 때',
  `EXPIRES_AT` datetime NOT NULL COMMENT '만료일시 · 이때까지 코드를 넣어야 함',
  `IDEMPOTENCY_KEY` varchar(100) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '중복송금방지키 · 같은 요청을 다시 보내도 1원을 두 번 보내지 않게',
  `CREATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '만든사람 · 이 행을 누가 만들었는지 (문제가 생기면 따라가 보려고)',
  `CREATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '만든일시 · 이 행을 언제 만들었는지',
  `UPDATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '고친사람 · 이 행을 마지막으로 누가 고쳤는지',
  `UPDATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '고친일시 · 이 행을 마지막으로 언제 고쳤는지',
  PRIMARY KEY (`ACCOUNT_VERIFY_ID`),
  UNIQUE KEY `UQ_AVR_IDEMPOTENCY` (`IDEMPOTENCY_KEY`),
  KEY `IX_AVR_ORDER` (`ORDER_NO`),
  KEY `IX_AVR_CANCEL` (`PAYMENT_CANCEL_ID`),
  KEY `IX_AVR_STATUS` (`VERIFY_STATUS`,`EXPIRES_AT`),
  KEY `FKM_AVR_MEMBER` (`MEMBER_ID`),
  KEY `FKM_AVR_GUEST` (`GUEST_ID`),
  KEY `FKX_AVR_BANK` (`BANK_CODE`),
  CONSTRAINT `FKM_AVR_GUEST` FOREIGN KEY (`GUEST_ID`) REFERENCES `GUEST` (`GUEST_ID`),
  CONSTRAINT `FKM_AVR_MEMBER` FOREIGN KEY (`MEMBER_ID`) REFERENCES `MEMBER` (`MEMBER_ID`),
  CONSTRAINT `FKX_AVR_BANK` FOREIGN KEY (`BANK_CODE`) REFERENCES `FINANCIAL_INSTITUTION` (`INSTITUTION_CODE`),
  CONSTRAINT `FKX_AVR_CANCEL` FOREIGN KEY (`PAYMENT_CANCEL_ID`) REFERENCES `PAYMENT_CANCEL` (`PAYMENT_CANCEL_ID`),
  CONSTRAINT `FKX_AVR_ORDER` FOREIGN KEY (`ORDER_NO`) REFERENCES `ORDERS` (`ORDER_NO`),
  CONSTRAINT `CK_AVR_IDENTITY` CHECK ((((`HOLDER_IDENTITY_RESULT` is null) and (`HOLDER_IDENTITY_TX_ID` is null) and (`HOLDER_IDENTITY_AT` is null)) or ((`HOLDER_IDENTITY_RESULT` in (_utf8mb4'성공',_utf8mb4'실패',_utf8mb4'확인불가')) and (`HOLDER_IDENTITY_TX_ID` is not null) and (`HOLDER_IDENTITY_AT` is not null)))),
  CONSTRAINT `CK_AVR_MATCH` CHECK ((((`HOLDER_MATCH_RESULT` is null) or ((`VERIFY_STATUS` = _utf8mb4'인증완료') and (`HOLDER_MATCH_RESULT` in (_utf8mb4'동일',_utf8mb4'제3자확인완료',_utf8mb4'불일치',_utf8mb4'확인불가')))) and (((ifnull(`HOLDER_MATCH_RESULT`,_utf8mb4'-') = _utf8mb4'제3자확인완료') and (ifnull(`HOLDER_IDENTITY_RESULT`,_utf8mb4'-') = _utf8mb4'성공')) or ((ifnull(`HOLDER_MATCH_RESULT`,_utf8mb4'-') <> _utf8mb4'제3자확인완료') and (ifnull(`HOLDER_IDENTITY_RESULT`,_utf8mb4'-') <> _utf8mb4'성공'))))),
  CONSTRAINT `CK_AVR_OWNER` CHECK ((((`MEMBER_ID` is not null) and (`GUEST_ID` is null)) or ((`MEMBER_ID` is null) and (`GUEST_ID` is not null)))),
  CONSTRAINT `CK_AVR_PURPOSE` CHECK (((`VERIFY_PURPOSE` in (_utf8mb4'구매자동일성확인',_utf8mb4'환불계좌확인')) and ((`VERIFY_PURPOSE` <> _utf8mb4'환불계좌확인') or (`PAYMENT_CANCEL_ID` is not null)))),
  CONSTRAINT `CK_AVR_STATUS` CHECK (((`VERIFY_STATUS` in (_utf8mb4'요청',_utf8mb4'송금완료',_utf8mb4'인증완료',_utf8mb4'실패',_utf8mb4'만료',_utf8mb4'취소')) and (((`VERIFY_STATUS` = _utf8mb4'인증완료') and (`VERIFIED_AT` is not null)) or ((`VERIFY_STATUS` <> _utf8mb4'인증완료') and (`VERIFIED_AT` is null))) and ((`VERIFY_STATUS` not in (_utf8mb4'송금완료',_utf8mb4'인증완료')) or ((`TRANSFERRED_AT` is not null) and (`PROVIDER_TX_ID` is not null))) and (`FAIL_COUNT` >= 0) and (`EXPIRES_AT` > `REQUESTED_AT`)))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_as_cs COMMENT='계좌인증요청';

-- 트리거 3개
DELIMITER //
DROP TRIGGER IF EXISTS `TRG_AVR_ORDER_I`//
CREATE TRIGGER `TRG_AVR_ORDER_I` BEFORE INSERT ON `ACCOUNT_VERIFICATION` FOR EACH ROW main: BEGIN
    DECLARE v_mem DECIMAL(20,4);
    DECLARE v_guest DECIMAL(20,4);
    DECLARE v_order VARCHAR(20);
    
    BEGIN  DECLARE EXIT HANDLER FOR NOT FOUND BEGIN  END;
    
        SELECT MEMBER_ID, GUEST_ID INTO v_mem, v_guest FROM ORDERS WHERE ORDER_NO = NEW.ORDER_NO;
        IF NOT ((v_mem IS NOT NULL AND v_mem = IFNULL(NEW.MEMBER_ID, -1) AND NEW.GUEST_ID IS NULL) OR (v_guest IS NOT NULL AND v_guest = IFNULL(NEW.GUEST_ID, -1) AND NEW.MEMBER_ID IS NULL)) THEN
            SET @err_msg = IFNULL(SUBSTRING('-20529 ' || ('TRG_AVR_ORDER 계좌 인증 요청의 회원·비회원이 주문의 주인과 다름'), 1, 128), '-20529 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
     END;
    IF NEW.PAYMENT_CANCEL_ID IS NOT NULL THEN
        BEGIN  DECLARE EXIT HANDLER FOR NOT FOUND BEGIN  END;
    
            SELECT P.ORDER_NO INTO v_order FROM PAYMENT_CANCEL C JOIN PAYMENT_DETAIL D ON D.PAYMENT_DETAIL_ID = C.PAYMENT_DETAIL_ID JOIN PAYMENT P ON P.PAYMENT_ID = D.PAYMENT_ID
             WHERE C.PAYMENT_CANCEL_ID = NEW.PAYMENT_CANCEL_ID;
            IF v_order <> NEW.ORDER_NO THEN SET @err_msg = IFNULL(SUBSTRING('-20530 ' || ('TRG_AVR_ORDER 환불 결제취소의 주문이 인증 요청의 주문과 다름'), 1, 128), '-20530 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg; END IF;
         END;
    END IF;
    CALL PR_CHECK_INST(NEW.BANK_CODE, '은행', '계좌인증요청.은행코드');

END//

DROP TRIGGER IF EXISTS `TRG_AVR_LOCK`//
CREATE TRIGGER `TRG_AVR_LOCK` BEFORE UPDATE ON `ACCOUNT_VERIFICATION` FOR EACH ROW main: BEGIN
    
    
    -- 암호화 키 교체(@key_rotation = 1, com.shop.ops.KeyRotation만 켬) 때는 암호문·검색값 두 칸만 바뀌어도 됨 (같은 번호를 새 키로 다시 암호화)
    IF OLD.VERIFY_STATUS = '인증완료' AND ((NOT (OLD.BANK_CODE <=> NEW.BANK_CODE)) OR (IFNULL(@key_rotation, 0) <> 1 AND NOT (OLD.ACCOUNT_HASH <=> NEW.ACCOUNT_HASH))
       OR (NOT (OLD.ACCOUNT_NO_ENC <=> NEW.ACCOUNT_NO_ENC) AND NOT (IFNULL(@key_rotation, 0) = 1 AND NEW.ACCOUNT_NO_ENC LIKE 'enc:v2:%')) OR (NOT (OLD.INPUT_HOLDER_NAME <=> NEW.INPUT_HOLDER_NAME))
       OR (NOT (OLD.VERIFIED_HOLDER_NAME <=> NEW.VERIFIED_HOLDER_NAME)) OR (NOT (OLD.MEMBER_ID <=> NEW.MEMBER_ID)) OR (NOT (OLD.GUEST_ID <=> NEW.GUEST_ID))
       OR (NOT (OLD.ORDER_NO <=> NEW.ORDER_NO)) OR (NOT (OLD.PAYMENT_CANCEL_ID <=> NEW.PAYMENT_CANCEL_ID))) THEN
        SET @err_msg = IFNULL(SUBSTRING('-20313 ' || ('TRG_AVR_LOCK 인증완료된 계좌 정보는 바꾸지 않음 (계좌가 바뀌면 새 요청으로 다시 인증)'), 1, 128), '-20313 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;

END//

DROP TRIGGER IF EXISTS `TRG_AVR_ORDER_U`//
CREATE TRIGGER `TRG_AVR_ORDER_U` BEFORE UPDATE ON `ACCOUNT_VERIFICATION` FOR EACH ROW main: BEGIN
    DECLARE v_mem DECIMAL(20,4);
    DECLARE v_guest DECIMAL(20,4);
    DECLARE v_order VARCHAR(20);
    IF (NOT (NEW.MEMBER_ID <=> OLD.MEMBER_ID) OR NOT (NEW.GUEST_ID <=> OLD.GUEST_ID) OR NOT (NEW.ORDER_NO <=> OLD.ORDER_NO) OR NOT (NEW.PAYMENT_CANCEL_ID <=> OLD.PAYMENT_CANCEL_ID) OR NOT (NEW.BANK_CODE <=> OLD.BANK_CODE)) THEN

    BEGIN  DECLARE EXIT HANDLER FOR NOT FOUND BEGIN  END;
    
        SELECT MEMBER_ID, GUEST_ID INTO v_mem, v_guest FROM ORDERS WHERE ORDER_NO = NEW.ORDER_NO;
        IF NOT ((v_mem IS NOT NULL AND v_mem = IFNULL(NEW.MEMBER_ID, -1) AND NEW.GUEST_ID IS NULL) OR (v_guest IS NOT NULL AND v_guest = IFNULL(NEW.GUEST_ID, -1) AND NEW.MEMBER_ID IS NULL)) THEN
            SET @err_msg = IFNULL(SUBSTRING('-20529 ' || ('TRG_AVR_ORDER 계좌 인증 요청의 회원·비회원이 주문의 주인과 다름'), 1, 128), '-20529 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
     END;
    IF NEW.PAYMENT_CANCEL_ID IS NOT NULL THEN
        BEGIN  DECLARE EXIT HANDLER FOR NOT FOUND BEGIN  END;
    
            SELECT P.ORDER_NO INTO v_order FROM PAYMENT_CANCEL C JOIN PAYMENT_DETAIL D ON D.PAYMENT_DETAIL_ID = C.PAYMENT_DETAIL_ID JOIN PAYMENT P ON P.PAYMENT_ID = D.PAYMENT_ID
             WHERE C.PAYMENT_CANCEL_ID = NEW.PAYMENT_CANCEL_ID;
            IF v_order <> NEW.ORDER_NO THEN SET @err_msg = IFNULL(SUBSTRING('-20530 ' || ('TRG_AVR_ORDER 환불 결제취소의 주문이 인증 요청의 주문과 다름'), 1, 128), '-20530 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg; END IF;
         END;
    END IF;
    CALL PR_CHECK_INST(NEW.BANK_CODE, '은행', '계좌인증요청.은행코드');

    END IF;
END//

DELIMITER ;
SET FOREIGN_KEY_CHECKS = 1;

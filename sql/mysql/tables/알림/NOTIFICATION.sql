-- ============================================================================
-- 알림발송 (NOTIFICATION) · 알림 영역
--   한 사람에게 한 번 보낸 알림
-- 가리키는 표 (FK):
--   RETRY_OF_ID → 알림발송(NOTIFICATION).NOTIFICATION_ID   [FKO_NOTI_RETRY]
--   TEMPLATE_CODE → 알림템플릿(NOTIFICATION_TEMPLATE).TEMPLATE_CODE   [FKO_NOTI_TEMPLATE]
--   ADMIN_ID → 관리자(ADMIN).ADMIN_ID   [FKX_NOTI_ADMIN]
--   CLAIM_ID → 취소교환반품(CLAIM).CLAIM_ID   [FKX_NOTI_CLAIM]
--   DISPATCH_ID → 발송(DISPATCH).DISPATCH_ID   [FKX_NOTI_DISPATCH]
--   GUEST_ID → 비회원(GUEST).GUEST_ID   [FKX_NOTI_GUEST]
--   INTEREST_ID → 관심상품(INTEREST).INTEREST_ID   [FKX_NOTI_INTEREST]
--   MEMBER_COUPON_ID → 회원보유쿠폰(MEMBER_COUPON).MEMBER_COUPON_ID   [FKX_NOTI_MCOUPON]
--   MEMBER_ID → 회원(MEMBER).MEMBER_ID   [FKX_NOTI_MEMBER]
--   ORDER_NO → 주문(ORDERS).ORDER_NO   [FKX_NOTI_ORDER]
--   RECEIVER_ADMIN_ID → 관리자(ADMIN).ADMIN_ID   [FKX_NOTI_RADMIN]
-- 이 표를 가리키는 표:
--   알림발송(NOTIFICATION).RETRY_OF_ID → NOTIFICATION_ID   [FKO_NOTI_RETRY]
--   배송이력(SHIPMENT_HISTORY).NOTIFICATION_ID → NOTIFICATION_ID   [FKX_SH_NOTI]
-- 칸 설명은 각 칸 COMMENT (이름 · 왜 있는지), 규칙은 CHECK·UNIQUE·FK와 아래 트리거. 원본: mmd/알림.mmd
-- ============================================================================
SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs;
SET FOREIGN_KEY_CHECKS = 0;
SET SESSION sql_mode = CONCAT(@@SESSION.sql_mode, ',PIPES_AS_CONCAT');

DROP TABLE IF EXISTS `NOTIFICATION`;
CREATE TABLE `NOTIFICATION` (
  `NOTIFICATION_ID` bigint NOT NULL AUTO_INCREMENT COMMENT '알림발송ID · 한 사람에게 한 번 보낸 알림',
  `TEMPLATE_CODE` varchar(40) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '템플릿코드 · 어떤 틀로 보냈는지',
  `SEND_REQUEST_KEY` varchar(200) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '중복발송방지키 · 같은 일로 두 번 보내지 않게 하는 키 (이벤트',
  `RETRY_OF_ID` bigint DEFAULT NULL COMMENT '재시도원본ID · 실패해서 다시 보낸 것이면 처음 실패한 알림 (실패 기록을 지우지 않고 남기려고)',
  `RETRY_NO` int NOT NULL DEFAULT '0' COMMENT '재시도횟수 · 몇 번째 다시 보낸 것인지 (처음 0, 최대 3번)',
  `MEMBER_ID` bigint DEFAULT NULL COMMENT '회원ID · 받는 회원',
  `GUEST_ID` bigint DEFAULT NULL COMMENT '비회원ID · 받는 비회원 (비회원 주문 알림)',
  `RECEIVER_ADMIN_ID` varchar(50) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '받는관리자ID · 받는 관리자 (관리자 계정 보안 알림)',
  `RECEIVER_PHONE` varchar(20) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '받는번호 · 보낸 때의 번호 (회원이 번호를 바꿔도 누구에게 보냈는지 남김)',
  `RECEIVER_EMAIL` varchar(100) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '받는이메일 · 보낸 때의 이메일 주소',
  `ORDER_NO` varchar(20) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '주문번호 · 어느 주문 때문에 보낸 알림인지',
  `DISPATCH_ID` bigint DEFAULT NULL COMMENT '발송ID · 발송·배송완료 알림이면 어느 상자(운송장)에 대한 것인지',
  `CLAIM_ID` bigint DEFAULT NULL COMMENT '취소교환반품ID · 교환·반품 접수·환불완료 알림이면 그 신청',
  `INTEREST_ID` bigint DEFAULT NULL COMMENT '관심상품ID · 재입고 알림이면 그 신청',
  `MEMBER_COUPON_ID` bigint DEFAULT NULL COMMENT '회원쿠폰ID · 쿠폰 발급 알림이면 그 쿠폰',
  `SENT_TITLE` varchar(200) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '보낸제목 · 실제로 보낸 제목 (틀을 나중에 고쳐도 그때 보낸 문구가 남게)',
  `SENT_BODY` varchar(2000) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '보낸본문 · 실제로 보낸 문구 (고객 문의 때 증거)',
  `SEND_STATUS` varchar(10) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '발송상태 · 보내는 중인지, 업체가 받았는지, 성공·실패했는지',
  `REQUESTED_AT` datetime NOT NULL COMMENT '요청일시 · 보내 달라고 한 때 (한국 시간)',
  `ACCEPTED_AT` datetime DEFAULT NULL COMMENT '업체접수일시 · 문자 업체가 받은 때',
  `COMPLETED_AT` datetime DEFAULT NULL COMMENT '완료일시 · 성공·실패가 정해진 때',
  `FAIL_KIND` varchar(10) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '실패종류 · 잠깐 문제(다시 보내 봄)인지 영구 문제(번호 없음 등, 다시 안 보냄)인지',
  `FAIL_REASON` varchar(500) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '실패이유 · 왜 못 보냈는지 (번호 없음·수신 거부 등)',
  `EXTERNAL_MESSAGE_ID` varchar(100) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '업체메시지번호 · 문자 업체가 준 번호',
  `ADMIN_ID` varchar(50) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '발송관리자ID · 관리자가 직접 보냈다면 그 관리자 (자동 발송이면 비어 있음)',
  `CREATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '만든사람 · 이 행을 누가 만들었는지 (문제가 생기면 따라가 보려고)',
  `CREATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '만든일시 · 이 행을 언제 만들었는지',
  `UPDATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '고친사람 · 이 행을 마지막으로 누가 고쳤는지',
  `UPDATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '고친일시 · 이 행을 마지막으로 언제 고쳤는지',
  PRIMARY KEY (`NOTIFICATION_ID`),
  UNIQUE KEY `UQ_NOTI_REQUEST` (`SEND_REQUEST_KEY`),
  UNIQUE KEY `UQ_NOTI_EXTERNAL` (`EXTERNAL_MESSAGE_ID`),
  KEY `IX_NOTI_MEMBER` (`MEMBER_ID`,`REQUESTED_AT`),
  KEY `IX_NOTI_GUEST` (`GUEST_ID`),
  KEY `IX_NOTI_RADMIN` (`RECEIVER_ADMIN_ID`),
  KEY `IX_NOTI_ORDER` (`ORDER_NO`),
  KEY `IX_NOTI_STATUS` (`SEND_STATUS`,`REQUESTED_AT`),
  KEY `IX_NOTI_RETRY` (`RETRY_OF_ID`),
  KEY `FKO_NOTI_TEMPLATE` (`TEMPLATE_CODE`),
  KEY `FKX_NOTI_DISPATCH` (`DISPATCH_ID`),
  KEY `FKX_NOTI_CLAIM` (`CLAIM_ID`),
  KEY `FKX_NOTI_INTEREST` (`INTEREST_ID`),
  KEY `FKX_NOTI_MCOUPON` (`MEMBER_COUPON_ID`),
  KEY `FKX_NOTI_ADMIN` (`ADMIN_ID`),
  CONSTRAINT `FKO_NOTI_RETRY` FOREIGN KEY (`RETRY_OF_ID`) REFERENCES `NOTIFICATION` (`NOTIFICATION_ID`),
  CONSTRAINT `FKO_NOTI_TEMPLATE` FOREIGN KEY (`TEMPLATE_CODE`) REFERENCES `NOTIFICATION_TEMPLATE` (`TEMPLATE_CODE`),
  CONSTRAINT `FKX_NOTI_ADMIN` FOREIGN KEY (`ADMIN_ID`) REFERENCES `ADMIN` (`ADMIN_ID`),
  CONSTRAINT `FKX_NOTI_CLAIM` FOREIGN KEY (`CLAIM_ID`) REFERENCES `CLAIM` (`CLAIM_ID`),
  CONSTRAINT `FKX_NOTI_DISPATCH` FOREIGN KEY (`DISPATCH_ID`) REFERENCES `DISPATCH` (`DISPATCH_ID`),
  CONSTRAINT `FKX_NOTI_GUEST` FOREIGN KEY (`GUEST_ID`) REFERENCES `GUEST` (`GUEST_ID`),
  CONSTRAINT `FKX_NOTI_INTEREST` FOREIGN KEY (`INTEREST_ID`) REFERENCES `INTEREST` (`INTEREST_ID`),
  CONSTRAINT `FKX_NOTI_MCOUPON` FOREIGN KEY (`MEMBER_COUPON_ID`) REFERENCES `MEMBER_COUPON` (`MEMBER_COUPON_ID`),
  CONSTRAINT `FKX_NOTI_MEMBER` FOREIGN KEY (`MEMBER_ID`) REFERENCES `MEMBER` (`MEMBER_ID`),
  CONSTRAINT `FKX_NOTI_ORDER` FOREIGN KEY (`ORDER_NO`) REFERENCES `ORDERS` (`ORDER_NO`),
  CONSTRAINT `FKX_NOTI_RADMIN` FOREIGN KEY (`RECEIVER_ADMIN_ID`) REFERENCES `ADMIN` (`ADMIN_ID`),
  CONSTRAINT `CK_NOTI_OWNER` CHECK (((((`MEMBER_ID` is not null) + (`GUEST_ID` is not null)) + (`RECEIVER_ADMIN_ID` is not null)) = 1)),
  CONSTRAINT `CK_NOTI_PHONE` CHECK (((`RECEIVER_PHONE` is null) or (`RECEIVER_PHONE` = _utf8mb4'(파기)') or regexp_like(`RECEIVER_PHONE`,_utf8mb4'^[0-9-]+$'))),
  CONSTRAINT `CK_NOTI_RETRY_NO` CHECK (((`RETRY_NO` between 0 and 3) and (((`RETRY_OF_ID` is null) and (`RETRY_NO` = 0)) or ((`RETRY_OF_ID` is not null) and (`RETRY_NO` >= 1))))),
  CONSTRAINT `CK_NOTI_STATUS` CHECK ((((`SEND_STATUS` in (_utf8mb4'요청',_utf8mb4'확인필요')) and (`COMPLETED_AT` is null) and (`FAIL_REASON` is null) and (`FAIL_KIND` is null) and (`ACCEPTED_AT` is null)) or ((`SEND_STATUS` = _utf8mb4'접수') and (`ACCEPTED_AT` is not null) and (`EXTERNAL_MESSAGE_ID` is not null) and (`COMPLETED_AT` is null) and (`FAIL_REASON` is null) and (`FAIL_KIND` is null)) or ((`SEND_STATUS` = _utf8mb4'성공') and (`COMPLETED_AT` is not null) and (`FAIL_REASON` is null) and (`FAIL_KIND` is null)) or ((`SEND_STATUS` = _utf8mb4'실패') and (`COMPLETED_AT` is not null) and (`FAIL_REASON` is not null) and (`FAIL_KIND` in (_utf8mb4'일시',_utf8mb4'영구'))))),
  CONSTRAINT `CK_NOTI_TIME` CHECK ((((`COMPLETED_AT` is null) or (`COMPLETED_AT` >= `REQUESTED_AT`)) and ((`ACCEPTED_AT` is null) or (`ACCEPTED_AT` >= `REQUESTED_AT`)) and ((`ACCEPTED_AT` is null) or (`COMPLETED_AT` is null) or (`COMPLETED_AT` >= `ACCEPTED_AT`))))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_as_cs COMMENT='알림발송';

-- 트리거 4개
DELIMITER //
DROP TRIGGER IF EXISTS `TRG_NOTI_RULES_I`//
CREATE TRIGGER `TRG_NOTI_RULES_I` BEFORE INSERT ON `NOTIFICATION` FOR EACH ROW main: BEGIN
    DECLARE v_event VARCHAR(30);
    DECLARE v_channel VARCHAR(10);
    DECLARE v_kind VARCHAR(10);
    DECLARE v_use CHAR(1);
    DECLARE v_n DECIMAL(20,4);
    DECLARE v_mem DECIMAL(20,4);
    DECLARE v_guest DECIMAL(20,4);
    DECLARE v_type VARCHAR(30);
    DECLARE v_at DATETIME;
    DECLARE v_pstatus VARCHAR(10);
    DECLARE v_pkind VARCHAR(10);
    DECLARE v_pno DECIMAL(20,4);
    
    IF 0 AND NULL IN ('성공', '실패') THEN
        IF NOT ((NULL <=> NEW.SEND_STATUS) AND (NULL <=> NEW.TEMPLATE_CODE) AND (NULL <=> NEW.GUEST_ID)
                AND (NULL <=> NEW.SEND_REQUEST_KEY) AND (CAST(NULL AS CHAR) <=> CAST(NEW.RETRY_NO AS CHAR)) AND (NULL <=> NEW.FAIL_KIND)
                AND (DATE_FORMAT(NULL, '%Y%m%d%H%i%s') <=> DATE_FORMAT(NEW.ACCEPTED_AT, '%Y%m%d%H%i%s'))
                AND (NULL <=> NEW.MEMBER_ID) AND (NULL <=> NEW.ORDER_NO) AND (NULL <=> NEW.DISPATCH_ID)
                AND (NULL <=> NEW.CLAIM_ID) AND (NULL <=> NEW.INTEREST_ID) AND (NULL <=> NEW.MEMBER_COUPON_ID)
                AND (NULL <=> NEW.RETRY_OF_ID) AND (NULL <=> NEW.EXTERNAL_MESSAGE_ID) AND (NULL <=> NEW.FAIL_REASON)
                AND NULL = NEW.REQUESTED_AT AND (DATE_FORMAT(NULL, '%Y%m%d%H%i%s') <=> DATE_FORMAT(NEW.COMPLETED_AT, '%Y%m%d%H%i%s'))
                AND ((NULL <=> NEW.RECEIVER_PHONE) OR IFNULL(NEW.RECEIVER_PHONE, '-') = '(파기)') AND ((NULL <=> NEW.RECEIVER_EMAIL) OR IFNULL(NEW.RECEIVER_EMAIL, '-') = '(파기)')
                AND ((NULL <=> NEW.SENT_TITLE) OR IFNULL(NEW.SENT_TITLE, '-') = '(파기)') AND ((NULL <=> NEW.SENT_BODY) OR IFNULL(NEW.SENT_BODY, '-') = '(파기)')) THEN
            SET @err_msg = IFNULL(SUBSTRING('-20521 ' || ('TRG_NOTI_RULES 끝난 알림(성공·실패)은 고치지 않음. 다시 보내려면 이 행을 가리키는 새 행'), 1, 128), '-20521 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
        LEAVE main;
    END IF;
    
    IF 0 THEN
        IF NOT ((NULL = '요청'     AND NEW.SEND_STATUS IN ('요청', '확인필요', '접수', '성공', '실패'))
             OR (NULL = '확인필요' AND NEW.SEND_STATUS IN ('확인필요', '접수', '성공', '실패'))
             OR (NULL = '접수'     AND NEW.SEND_STATUS IN ('접수', '성공', '실패')))
           OR NOT ((NULL <=> NEW.SEND_REQUEST_KEY) AND (NULL <=> NEW.TEMPLATE_CODE)
                   AND (NULL <=> NEW.MEMBER_ID) AND (NULL <=> NEW.GUEST_ID) AND (NULL <=> NEW.ORDER_NO)
                   AND (NULL <=> NEW.DISPATCH_ID) AND (NULL <=> NEW.CLAIM_ID) AND (NULL <=> NEW.INTEREST_ID)
                   AND (NULL <=> NEW.MEMBER_COUPON_ID) AND (NULL <=> NEW.RETRY_OF_ID)
                   AND (CAST(NULL AS CHAR) <=> CAST(NEW.RETRY_NO AS CHAR)) AND (NULL <=> NEW.SENT_BODY) AND (NULL <=> NEW.SENT_TITLE)
                   AND NULL = NEW.REQUESTED_AT) THEN
            SET @err_msg = IFNULL(SUBSTRING('-20535 ' || ('TRG_NOTI_RULES 알림 상태는 요청 → 확인필요·접수 → 성공·실패로만, 보내기 전 행의 키·받는 사람·문구는 바꾸지 않음'), 1, 128), '-20535 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
    END IF;
    SELECT EVENT_TYPE, CHANNEL, MESSAGE_KIND, USE_YN INTO v_event, v_channel, v_kind, v_use FROM NOTIFICATION_TEMPLATE WHERE TEMPLATE_CODE = NEW.TEMPLATE_CODE;
    IF 1 AND v_use <> 'Y' THEN SET @err_msg = IFNULL(SUBSTRING('-20522 ' || ('TRG_NOTI_RULES 사용하지 않는 템플릿'), 1, 128), '-20522 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg; END IF;
    IF (v_channel IN ('알림톡', 'SMS') AND NEW.RECEIVER_PHONE IS NULL) OR (v_channel = '이메일' AND (NEW.RECEIVER_EMAIL IS NULL OR NEW.SENT_TITLE IS NULL)) THEN
        SET @err_msg = IFNULL(SUBSTRING('-20523 ' || ('TRG_NOTI_RULES ' || IFNULL(v_channel, '') || '에 맞는 받는 곳(번호·이메일·제목)이 없음'), 1, 128), '-20523 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    IF (v_event IN ('주문접수', '입금안내', '결제완료', '발송', '배송완료', '배송지연', '배송문제', '주문취소', '환불완료') AND NEW.ORDER_NO IS NULL)
       OR (v_event IN ('발송', '배송완료') AND NEW.DISPATCH_ID IS NULL)
       OR (v_event = '교환반품접수' AND NEW.CLAIM_ID IS NULL)
       OR (v_event = '재입고' AND (NEW.INTEREST_ID IS NULL OR NEW.MEMBER_ID IS NULL))
       OR (v_event = '쿠폰발급' AND (NEW.MEMBER_COUPON_ID IS NULL OR NEW.MEMBER_ID IS NULL))
       OR (v_event IN ('적립금소멸예정', '휴면예정', '새기기로그인') AND NEW.MEMBER_ID IS NULL)
       OR ((v_event = '관리자낯선곳로그인') <> (NEW.RECEIVER_ADMIN_ID IS NOT NULL)) THEN
        SET @err_msg = IFNULL(SUBSTRING('-20524 ' || ('TRG_NOTI_RULES ' || IFNULL(v_event, '') || ' 알림에 필요한 연결 칸(주문·발송·신청·관심상품·쿠폰·회원·받는 관리자)이 없거나 맞지 않음'), 1, 128), '-20524 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    
    IF NEW.ORDER_NO IS NOT NULL THEN SELECT MEMBER_ID, GUEST_ID INTO v_mem, v_guest FROM ORDERS WHERE ORDER_NO = NEW.ORDER_NO;
        IF NOT ((v_mem <=> NEW.MEMBER_ID) AND (v_guest <=> NEW.GUEST_ID)) THEN SET @err_msg = IFNULL(SUBSTRING('-20525 ' || ('TRG_NOTI_RULES 다른 사람의 주문'), 1, 128), '-20525 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg; END IF; END IF;
    IF NEW.DISPATCH_ID IS NOT NULL THEN SELECT COUNT(*) INTO v_n FROM DISPATCH_ITEM WHERE DISPATCH_ID = NEW.DISPATCH_ID AND ORDER_NO = NEW.ORDER_NO;
        IF v_n = 0 THEN SET @err_msg = IFNULL(SUBSTRING('-20525 ' || ('TRG_NOTI_RULES 그 주문의 상품이 든 상자가 아님'), 1, 128), '-20525 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg; END IF; END IF;
    IF NEW.CLAIM_ID IS NOT NULL THEN SELECT O.MEMBER_ID, O.GUEST_ID INTO v_mem, v_guest FROM CLAIM C JOIN ORDERS O ON O.ORDER_NO = C.ORDER_NO WHERE C.CLAIM_ID = NEW.CLAIM_ID;
        IF NOT ((v_mem <=> NEW.MEMBER_ID) AND (v_guest <=> NEW.GUEST_ID)) THEN SET @err_msg = IFNULL(SUBSTRING('-20525 ' || ('TRG_NOTI_RULES 다른 사람의 취소·교환·반품 신청'), 1, 128), '-20525 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg; END IF; END IF;
    IF NEW.INTEREST_ID IS NOT NULL THEN SELECT MEMBER_ID, INTEREST_TYPE INTO v_mem, v_type FROM INTEREST WHERE INTEREST_ID = NEW.INTEREST_ID;
        IF v_mem <> IFNULL(NEW.MEMBER_ID, -1) OR v_type <> '재입고알림' THEN SET @err_msg = IFNULL(SUBSTRING('-20525 ' || ('TRG_NOTI_RULES 그 회원의 재입고알림이 아님'), 1, 128), '-20525 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg; END IF; END IF;
    IF NEW.MEMBER_COUPON_ID IS NOT NULL THEN SELECT MEMBER_ID INTO v_mem FROM MEMBER_COUPON WHERE MEMBER_COUPON_ID = NEW.MEMBER_COUPON_ID;
        IF v_mem <> IFNULL(NEW.MEMBER_ID, -1) THEN SET @err_msg = IFNULL(SUBSTRING('-20525 ' || ('TRG_NOTI_RULES 그 회원의 쿠폰이 아님'), 1, 128), '-20525 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg; END IF; END IF;
    
    
    IF v_kind = '광고성' AND 1 THEN
        IF NOT (INSTR(NEW.SENT_BODY, '수신거부') > 0 AND ((v_channel = '이메일' AND NEW.SENT_TITLE LIKE '(광고)%') OR (v_channel <> '이메일' AND NEW.SENT_BODY LIKE '(광고)%'))) THEN
            SET @err_msg = IFNULL(SUBSTRING('-20537 ' || ('TRG_NOTI_RULES 광고성 알림은 (광고)로 시작(이메일은 제목)하고 본문에 수신거부 방법이 있어야 함'), 1, 128), '-20537 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
    END IF;
    SET v_at = CASE WHEN 1 THEN NEW.REQUESTED_AT ELSE IFNULL(NEW.ACCEPTED_AT, IFNULL(NEW.COMPLETED_AT, NOW())) END;
    IF v_kind = '광고성' AND (1 OR (NULL IN ('요청', '확인필요') AND NEW.SEND_STATUS IN ('접수', '성공'))) THEN
        SELECT COUNT(*) INTO v_n FROM (
            SELECT A.AGREE_STATUS, ROW_NUMBER() OVER (ORDER BY A.AGREED_AT DESC, A.TERMS_AGREE_ID DESC) RN
              FROM TERMS_AGREEMENT A JOIN TERMS T ON T.TERMS_ID = A.TERMS_ID
             WHERE (A.MEMBER_ID = NEW.MEMBER_ID OR A.GUEST_ID = NEW.GUEST_ID) AND T.TERMS_TYPE = '쇼핑정보 수신' AND A.MARKETING_CHANNEL = v_channel) AS dt1
         WHERE RN = 1 AND AGREE_STATUS = '동의';
        IF v_n = 0 THEN SET @err_msg = IFNULL(SUBSTRING('-20526 ' || ('TRG_NOTI_RULES 광고성 알림인데 ' || IFNULL(v_channel, '') || ' 수신 동의가 없음'), 1, 128), '-20526 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg; END IF;
        IF CAST(DATE_FORMAT(v_at, '%H') AS UNSIGNED) >= 21 OR CAST(DATE_FORMAT(v_at, '%H') AS UNSIGNED) < 8 THEN
            SET @err_msg = IFNULL(SUBSTRING('-20527 ' || ('TRG_NOTI_RULES 광고성 알림은 밤 9시 ~ 아침 8시에 보낼 수 없음 (정보통신망법)'), 1, 128), '-20527 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
    END IF;
    IF 1 AND NEW.RETRY_OF_ID IS NOT NULL THEN
        SELECT COUNT(*), MAX(SEND_STATUS), MAX(FAIL_KIND), MAX(RETRY_NO) INTO v_n, v_pstatus, v_pkind, v_pno FROM NOTIFICATION
         WHERE NOTIFICATION_ID = NEW.RETRY_OF_ID AND TEMPLATE_CODE = NEW.TEMPLATE_CODE AND IFNULL(MEMBER_ID, -1) = IFNULL(NEW.MEMBER_ID, -1) AND IFNULL(GUEST_ID, -1) = IFNULL(NEW.GUEST_ID, -1)
           AND RECEIVER_ADMIN_ID <=> NEW.RECEIVER_ADMIN_ID;
        
        IF v_n = 0 OR v_pstatus <> '실패' OR NEW.RETRY_NO <> v_pno + 1 OR (v_pkind = '영구' AND NEW.ADMIN_ID IS NULL) THEN
            SET @err_msg = IFNULL(SUBSTRING('-20528 ' || ('TRG_NOTI_RULES 재시도는 같은 템플릿·받는 사람의 실패한 알림만, 차수 = 앞 + 1, 영구 실패는 관리자 수동 재발송만'), 1, 128), '-20528 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
    END IF;
    
    IF NEW.ADMIN_ID IS NOT NULL AND (1 OR NOT (NULL <=> NEW.ADMIN_ID)) AND FN_ADMIN_HAS_MENU(NEW.ADMIN_ID, '알림', '처리') = 'N' THEN
        SET @err_msg = IFNULL(SUBSTRING('-20536 ' || ('TRG_NOTI_RULES 수동 발송 관리자는 재직 중이고 알림 처리 권한이 있어야 함'), 1, 128), '-20536 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;

END//

DROP TRIGGER IF EXISTS `TRG_NOTI_RETRY_SELF_I`//
CREATE TRIGGER `TRG_NOTI_RETRY_SELF_I` BEFORE INSERT ON `NOTIFICATION` FOR EACH ROW BEGIN
    IF NEW.RETRY_OF_ID IS NOT NULL AND NEW.RETRY_OF_ID = NEW.NOTIFICATION_ID THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = '-20542 TRG_NOTI_RETRY_SELF 재발송원이 자기 자신 (CK_NOTI_RETRY)';
    END IF;
END//

DROP TRIGGER IF EXISTS `TRG_NOTI_RULES_U`//
CREATE TRIGGER `TRG_NOTI_RULES_U` BEFORE UPDATE ON `NOTIFICATION` FOR EACH ROW main: BEGIN
    DECLARE v_event VARCHAR(30);
    DECLARE v_channel VARCHAR(10);
    DECLARE v_kind VARCHAR(10);
    DECLARE v_use CHAR(1);
    DECLARE v_n DECIMAL(20,4);
    DECLARE v_mem DECIMAL(20,4);
    DECLARE v_guest DECIMAL(20,4);
    DECLARE v_type VARCHAR(30);
    DECLARE v_at DATETIME;
    DECLARE v_pstatus VARCHAR(10);
    DECLARE v_pkind VARCHAR(10);
    DECLARE v_pno DECIMAL(20,4);
    
    IF 1 AND OLD.SEND_STATUS IN ('성공', '실패') THEN
        IF NOT ((OLD.SEND_STATUS <=> NEW.SEND_STATUS) AND (OLD.TEMPLATE_CODE <=> NEW.TEMPLATE_CODE) AND (OLD.GUEST_ID <=> NEW.GUEST_ID) AND (OLD.RECEIVER_ADMIN_ID <=> NEW.RECEIVER_ADMIN_ID)
                AND (OLD.SEND_REQUEST_KEY <=> NEW.SEND_REQUEST_KEY) AND (CAST(OLD.RETRY_NO AS CHAR) <=> CAST(NEW.RETRY_NO AS CHAR)) AND (OLD.FAIL_KIND <=> NEW.FAIL_KIND)
                AND (DATE_FORMAT(OLD.ACCEPTED_AT, '%Y%m%d%H%i%s') <=> DATE_FORMAT(NEW.ACCEPTED_AT, '%Y%m%d%H%i%s'))
                AND (OLD.MEMBER_ID <=> NEW.MEMBER_ID) AND (OLD.ORDER_NO <=> NEW.ORDER_NO) AND (OLD.DISPATCH_ID <=> NEW.DISPATCH_ID)
                AND (OLD.CLAIM_ID <=> NEW.CLAIM_ID) AND (OLD.INTEREST_ID <=> NEW.INTEREST_ID) AND (OLD.MEMBER_COUPON_ID <=> NEW.MEMBER_COUPON_ID)
                AND (OLD.RETRY_OF_ID <=> NEW.RETRY_OF_ID) AND (OLD.EXTERNAL_MESSAGE_ID <=> NEW.EXTERNAL_MESSAGE_ID) AND (OLD.FAIL_REASON <=> NEW.FAIL_REASON)
                AND OLD.REQUESTED_AT = NEW.REQUESTED_AT AND (DATE_FORMAT(OLD.COMPLETED_AT, '%Y%m%d%H%i%s') <=> DATE_FORMAT(NEW.COMPLETED_AT, '%Y%m%d%H%i%s'))
                AND ((OLD.RECEIVER_PHONE <=> NEW.RECEIVER_PHONE) OR IFNULL(NEW.RECEIVER_PHONE, '-') = '(파기)') AND ((OLD.RECEIVER_EMAIL <=> NEW.RECEIVER_EMAIL) OR IFNULL(NEW.RECEIVER_EMAIL, '-') = '(파기)')
                AND ((OLD.SENT_TITLE <=> NEW.SENT_TITLE) OR IFNULL(NEW.SENT_TITLE, '-') = '(파기)') AND ((OLD.SENT_BODY <=> NEW.SENT_BODY) OR IFNULL(NEW.SENT_BODY, '-') = '(파기)')) THEN
            SET @err_msg = IFNULL(SUBSTRING('-20521 ' || ('TRG_NOTI_RULES 끝난 알림(성공·실패)은 고치지 않음. 다시 보내려면 이 행을 가리키는 새 행'), 1, 128), '-20521 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
        LEAVE main;
    END IF;
    
    IF 1 THEN
        IF NOT ((OLD.SEND_STATUS = '요청'     AND NEW.SEND_STATUS IN ('요청', '확인필요', '접수', '성공', '실패'))
             OR (OLD.SEND_STATUS = '확인필요' AND NEW.SEND_STATUS IN ('확인필요', '접수', '성공', '실패'))
             OR (OLD.SEND_STATUS = '접수'     AND NEW.SEND_STATUS IN ('접수', '성공', '실패')))
           OR NOT ((OLD.SEND_REQUEST_KEY <=> NEW.SEND_REQUEST_KEY) AND (OLD.TEMPLATE_CODE <=> NEW.TEMPLATE_CODE)
                   AND (OLD.MEMBER_ID <=> NEW.MEMBER_ID) AND (OLD.GUEST_ID <=> NEW.GUEST_ID) AND (OLD.RECEIVER_ADMIN_ID <=> NEW.RECEIVER_ADMIN_ID) AND (OLD.ORDER_NO <=> NEW.ORDER_NO)
                   AND (OLD.DISPATCH_ID <=> NEW.DISPATCH_ID) AND (OLD.CLAIM_ID <=> NEW.CLAIM_ID) AND (OLD.INTEREST_ID <=> NEW.INTEREST_ID)
                   AND (OLD.MEMBER_COUPON_ID <=> NEW.MEMBER_COUPON_ID) AND (OLD.RETRY_OF_ID <=> NEW.RETRY_OF_ID)
                   AND (CAST(OLD.RETRY_NO AS CHAR) <=> CAST(NEW.RETRY_NO AS CHAR)) AND (OLD.SENT_BODY <=> NEW.SENT_BODY) AND (OLD.SENT_TITLE <=> NEW.SENT_TITLE)
                   AND OLD.REQUESTED_AT = NEW.REQUESTED_AT) THEN
            SET @err_msg = IFNULL(SUBSTRING('-20535 ' || ('TRG_NOTI_RULES 알림 상태는 요청 → 확인필요·접수 → 성공·실패로만, 보내기 전 행의 키·받는 사람·문구는 바꾸지 않음'), 1, 128), '-20535 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
    END IF;
    SELECT EVENT_TYPE, CHANNEL, MESSAGE_KIND, USE_YN INTO v_event, v_channel, v_kind, v_use FROM NOTIFICATION_TEMPLATE WHERE TEMPLATE_CODE = NEW.TEMPLATE_CODE;
    IF 0 AND v_use <> 'Y' THEN SET @err_msg = IFNULL(SUBSTRING('-20522 ' || ('TRG_NOTI_RULES 사용하지 않는 템플릿'), 1, 128), '-20522 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg; END IF;
    IF (v_channel IN ('알림톡', 'SMS') AND NEW.RECEIVER_PHONE IS NULL) OR (v_channel = '이메일' AND (NEW.RECEIVER_EMAIL IS NULL OR NEW.SENT_TITLE IS NULL)) THEN
        SET @err_msg = IFNULL(SUBSTRING('-20523 ' || ('TRG_NOTI_RULES ' || IFNULL(v_channel, '') || '에 맞는 받는 곳(번호·이메일·제목)이 없음'), 1, 128), '-20523 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    IF (v_event IN ('주문접수', '입금안내', '결제완료', '발송', '배송완료', '배송지연', '배송문제', '주문취소', '환불완료') AND NEW.ORDER_NO IS NULL)
       OR (v_event IN ('발송', '배송완료') AND NEW.DISPATCH_ID IS NULL)
       OR (v_event = '교환반품접수' AND NEW.CLAIM_ID IS NULL)
       OR (v_event = '재입고' AND (NEW.INTEREST_ID IS NULL OR NEW.MEMBER_ID IS NULL))
       OR (v_event = '쿠폰발급' AND (NEW.MEMBER_COUPON_ID IS NULL OR NEW.MEMBER_ID IS NULL))
       OR (v_event IN ('적립금소멸예정', '휴면예정', '새기기로그인') AND NEW.MEMBER_ID IS NULL)
       OR ((v_event = '관리자낯선곳로그인') <> (NEW.RECEIVER_ADMIN_ID IS NOT NULL)) THEN
        SET @err_msg = IFNULL(SUBSTRING('-20524 ' || ('TRG_NOTI_RULES ' || IFNULL(v_event, '') || ' 알림에 필요한 연결 칸(주문·발송·신청·관심상품·쿠폰·회원·받는 관리자)이 없거나 맞지 않음'), 1, 128), '-20524 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    
    IF NEW.ORDER_NO IS NOT NULL THEN SELECT MEMBER_ID, GUEST_ID INTO v_mem, v_guest FROM ORDERS WHERE ORDER_NO = NEW.ORDER_NO;
        IF NOT ((v_mem <=> NEW.MEMBER_ID) AND (v_guest <=> NEW.GUEST_ID)) THEN SET @err_msg = IFNULL(SUBSTRING('-20525 ' || ('TRG_NOTI_RULES 다른 사람의 주문'), 1, 128), '-20525 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg; END IF; END IF;
    IF NEW.DISPATCH_ID IS NOT NULL THEN SELECT COUNT(*) INTO v_n FROM DISPATCH_ITEM WHERE DISPATCH_ID = NEW.DISPATCH_ID AND ORDER_NO = NEW.ORDER_NO;
        IF v_n = 0 THEN SET @err_msg = IFNULL(SUBSTRING('-20525 ' || ('TRG_NOTI_RULES 그 주문의 상품이 든 상자가 아님'), 1, 128), '-20525 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg; END IF; END IF;
    IF NEW.CLAIM_ID IS NOT NULL THEN SELECT O.MEMBER_ID, O.GUEST_ID INTO v_mem, v_guest FROM CLAIM C JOIN ORDERS O ON O.ORDER_NO = C.ORDER_NO WHERE C.CLAIM_ID = NEW.CLAIM_ID;
        IF NOT ((v_mem <=> NEW.MEMBER_ID) AND (v_guest <=> NEW.GUEST_ID)) THEN SET @err_msg = IFNULL(SUBSTRING('-20525 ' || ('TRG_NOTI_RULES 다른 사람의 취소·교환·반품 신청'), 1, 128), '-20525 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg; END IF; END IF;
    IF NEW.INTEREST_ID IS NOT NULL THEN SELECT MEMBER_ID, INTEREST_TYPE INTO v_mem, v_type FROM INTEREST WHERE INTEREST_ID = NEW.INTEREST_ID;
        IF v_mem <> IFNULL(NEW.MEMBER_ID, -1) OR v_type <> '재입고알림' THEN SET @err_msg = IFNULL(SUBSTRING('-20525 ' || ('TRG_NOTI_RULES 그 회원의 재입고알림이 아님'), 1, 128), '-20525 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg; END IF; END IF;
    IF NEW.MEMBER_COUPON_ID IS NOT NULL THEN SELECT MEMBER_ID INTO v_mem FROM MEMBER_COUPON WHERE MEMBER_COUPON_ID = NEW.MEMBER_COUPON_ID;
        IF v_mem <> IFNULL(NEW.MEMBER_ID, -1) THEN SET @err_msg = IFNULL(SUBSTRING('-20525 ' || ('TRG_NOTI_RULES 그 회원의 쿠폰이 아님'), 1, 128), '-20525 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg; END IF; END IF;
    
    
    IF v_kind = '광고성' AND 0 THEN
        IF NOT (INSTR(NEW.SENT_BODY, '수신거부') > 0 AND ((v_channel = '이메일' AND NEW.SENT_TITLE LIKE '(광고)%') OR (v_channel <> '이메일' AND NEW.SENT_BODY LIKE '(광고)%'))) THEN
            SET @err_msg = IFNULL(SUBSTRING('-20537 ' || ('TRG_NOTI_RULES 광고성 알림은 (광고)로 시작(이메일은 제목)하고 본문에 수신거부 방법이 있어야 함'), 1, 128), '-20537 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
    END IF;
    SET v_at = CASE WHEN 0 THEN NEW.REQUESTED_AT ELSE IFNULL(NEW.ACCEPTED_AT, IFNULL(NEW.COMPLETED_AT, NOW())) END;
    IF v_kind = '광고성' AND (0 OR (OLD.SEND_STATUS IN ('요청', '확인필요') AND NEW.SEND_STATUS IN ('접수', '성공'))) THEN
        SELECT COUNT(*) INTO v_n FROM (
            SELECT A.AGREE_STATUS, ROW_NUMBER() OVER (ORDER BY A.AGREED_AT DESC, A.TERMS_AGREE_ID DESC) RN
              FROM TERMS_AGREEMENT A JOIN TERMS T ON T.TERMS_ID = A.TERMS_ID
             WHERE (A.MEMBER_ID = NEW.MEMBER_ID OR A.GUEST_ID = NEW.GUEST_ID) AND T.TERMS_TYPE = '쇼핑정보 수신' AND A.MARKETING_CHANNEL = v_channel) AS dt1
         WHERE RN = 1 AND AGREE_STATUS = '동의';
        IF v_n = 0 THEN SET @err_msg = IFNULL(SUBSTRING('-20526 ' || ('TRG_NOTI_RULES 광고성 알림인데 ' || IFNULL(v_channel, '') || ' 수신 동의가 없음'), 1, 128), '-20526 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg; END IF;
        IF CAST(DATE_FORMAT(v_at, '%H') AS UNSIGNED) >= 21 OR CAST(DATE_FORMAT(v_at, '%H') AS UNSIGNED) < 8 THEN
            SET @err_msg = IFNULL(SUBSTRING('-20527 ' || ('TRG_NOTI_RULES 광고성 알림은 밤 9시 ~ 아침 8시에 보낼 수 없음 (정보통신망법)'), 1, 128), '-20527 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
    END IF;
    IF 0 AND NEW.RETRY_OF_ID IS NOT NULL THEN
        SELECT COUNT(*), MAX(SEND_STATUS), MAX(FAIL_KIND), MAX(RETRY_NO) INTO v_n, v_pstatus, v_pkind, v_pno FROM NOTIFICATION
         WHERE NOTIFICATION_ID = NEW.RETRY_OF_ID AND TEMPLATE_CODE = NEW.TEMPLATE_CODE AND IFNULL(MEMBER_ID, -1) = IFNULL(NEW.MEMBER_ID, -1) AND IFNULL(GUEST_ID, -1) = IFNULL(NEW.GUEST_ID, -1)
           AND RECEIVER_ADMIN_ID <=> NEW.RECEIVER_ADMIN_ID;
        
        IF v_n = 0 OR v_pstatus <> '실패' OR NEW.RETRY_NO <> v_pno + 1 OR (v_pkind = '영구' AND NEW.ADMIN_ID IS NULL) THEN
            SET @err_msg = IFNULL(SUBSTRING('-20528 ' || ('TRG_NOTI_RULES 재시도는 같은 템플릿·받는 사람의 실패한 알림만, 차수 = 앞 + 1, 영구 실패는 관리자 수동 재발송만'), 1, 128), '-20528 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
    END IF;
    
    IF NEW.ADMIN_ID IS NOT NULL AND (0 OR NOT (OLD.ADMIN_ID <=> NEW.ADMIN_ID)) AND FN_ADMIN_HAS_MENU(NEW.ADMIN_ID, '알림', '처리') = 'N' THEN
        SET @err_msg = IFNULL(SUBSTRING('-20536 ' || ('TRG_NOTI_RULES 수동 발송 관리자는 재직 중이고 알림 처리 권한이 있어야 함'), 1, 128), '-20536 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;

END//

DROP TRIGGER IF EXISTS `TRG_NOTI_RETRY_SELF_U`//
CREATE TRIGGER `TRG_NOTI_RETRY_SELF_U` BEFORE UPDATE ON `NOTIFICATION` FOR EACH ROW BEGIN
    IF NEW.RETRY_OF_ID IS NOT NULL AND NEW.RETRY_OF_ID = NEW.NOTIFICATION_ID THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = '-20542 TRG_NOTI_RETRY_SELF 재발송원이 자기 자신 (CK_NOTI_RETRY)';
    END IF;
END//

DELIMITER ;
SET FOREIGN_KEY_CHECKS = 1;

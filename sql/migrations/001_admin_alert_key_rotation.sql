-- 001 (2026-12-23) 관리자 낯선 곳 로그인 문자 · 암호화 키 교체 허용
--   이미 데이터가 있는 DB에: bash deploy/migrate.sh (새로 만드는 DB는 sql/mysql/ 원본에 이미 들어 있음)
ALTER TABLE NOTIFICATION ADD COLUMN RECEIVER_ADMIN_ID VARCHAR(50) COMMENT '받는관리자ID · 받는 관리자 (관리자 계정 보안 알림)' AFTER GUEST_ID;
ALTER TABLE NOTIFICATION DROP CHECK CK_NOTI_OWNER;
ALTER TABLE NOTIFICATION_TEMPLATE DROP CHECK CK_NTPL_EVENT;
ALTER TABLE NOTIFICATION ADD CONSTRAINT CK_NOTI_OWNER CHECK ((MEMBER_ID IS NOT NULL) + (GUEST_ID IS NOT NULL) + (RECEIVER_ADMIN_ID IS NOT NULL) = 1);
ALTER TABLE NOTIFICATION_TEMPLATE ADD CONSTRAINT CK_NTPL_EVENT CHECK (EVENT_TYPE IN ('주문접수', '입금안내', '결제완료', '발송', '배송완료', '배송지연', '배송문제', '주문취소', '교환반품접수', '환불완료', '재입고', '쿠폰발급', '적립금소멸예정', '휴면예정', '새기기로그인', '관리자낯선곳로그인', '광고'));
CREATE INDEX IX_NOTI_RADMIN ON NOTIFICATION (RECEIVER_ADMIN_ID);
ALTER TABLE NOTIFICATION ADD CONSTRAINT FKX_NOTI_RADMIN FOREIGN KEY (RECEIVER_ADMIN_ID) REFERENCES ADMIN (ADMIN_ID);
-- 다시 만든 트리거는 맨 뒤로 가므로 PRECEDES로 원래 순서(규칙 → 나머지)를 지킴
DELIMITER //
DROP TRIGGER IF EXISTS TRG_NOTI_RULES_I//
CREATE TRIGGER TRG_NOTI_RULES_I BEFORE INSERT ON NOTIFICATION
FOR EACH ROW PRECEDES TRG_NOTI_RETRY_SELF_I
main: BEGIN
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
DROP TRIGGER IF EXISTS TRG_NOTI_RULES_U//
CREATE TRIGGER TRG_NOTI_RULES_U BEFORE UPDATE ON NOTIFICATION
FOR EACH ROW PRECEDES TRG_NOTI_RETRY_SELF_U
main: BEGIN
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
DROP TRIGGER IF EXISTS TRG_AVR_LOCK//
CREATE TRIGGER TRG_AVR_LOCK BEFORE UPDATE ON ACCOUNT_VERIFICATION
FOR EACH ROW PRECEDES TRG_AVR_ORDER_U
main: BEGIN
    
    
    -- 암호화 키 교체(@key_rotation = 1, com.shop.ops.KeyRotation만 켬) 때는 암호문·검색값 두 칸만 바뀌어도 됨 (같은 번호를 새 키로 다시 암호화)
    IF OLD.VERIFY_STATUS = '인증완료' AND ((NOT (OLD.BANK_CODE <=> NEW.BANK_CODE)) OR (IFNULL(@key_rotation, 0) <> 1 AND NOT (OLD.ACCOUNT_HASH <=> NEW.ACCOUNT_HASH))
       OR (NOT (OLD.ACCOUNT_NO_ENC <=> NEW.ACCOUNT_NO_ENC) AND NOT (IFNULL(@key_rotation, 0) = 1 AND NEW.ACCOUNT_NO_ENC LIKE 'enc:v1:%')) OR (NOT (OLD.INPUT_HOLDER_NAME <=> NEW.INPUT_HOLDER_NAME))
       OR (NOT (OLD.VERIFIED_HOLDER_NAME <=> NEW.VERIFIED_HOLDER_NAME)) OR (NOT (OLD.MEMBER_ID <=> NEW.MEMBER_ID)) OR (NOT (OLD.GUEST_ID <=> NEW.GUEST_ID))
       OR (NOT (OLD.ORDER_NO <=> NEW.ORDER_NO)) OR (NOT (OLD.PAYMENT_CANCEL_ID <=> NEW.PAYMENT_CANCEL_ID))) THEN
        SET @err_msg = IFNULL(SUBSTRING('-20313 ' || ('TRG_AVR_LOCK 인증완료된 계좌 정보는 바꾸지 않음 (계좌가 바뀌면 새 요청으로 다시 인증)'), 1, 128), '-20313 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;

END//
DROP TRIGGER IF EXISTS TRG_RFA_RULES_U//
CREATE TRIGGER TRG_RFA_RULES_U BEFORE UPDATE ON REFUND_ACCOUNT
FOR EACH ROW
main: BEGIN
    DECLARE r__ACCOUNT_HASH VARCHAR(64);
    DECLARE r__BANK_CODE VARCHAR(10);
    DECLARE r__HOLDER_IDENTITY_AT DATETIME;
    DECLARE r__HOLDER_IDENTITY_RESULT VARCHAR(20);
    DECLARE r__HOLDER_IDENTITY_TX_ID VARCHAR(100);
    DECLARE r__HOLDER_MATCH_RESULT VARCHAR(20);
    DECLARE r__ORDER_NO VARCHAR(20);
    DECLARE r__PAYMENT_CANCEL_ID BIGINT;
    DECLARE r__VERIFY_PURPOSE VARCHAR(30);
    DECLARE r__VERIFY_STATUS VARCHAR(20);
    DECLARE v_mem DECIMAL(20,4);
    DECLARE v_guest DECIMAL(20,4);
    DECLARE v_mba_mem DECIMAL(20,4);
    DECLARE v_mba_status VARCHAR(20);
    DECLARE v_mba_hash VARCHAR(64);
    DECLARE EXIT HANDLER FOR NOT FOUND BEGIN  END;
    
    IF 0 THEN SET @err_msg = IFNULL(SUBSTRING('-20533 ' || ('TRG_RFA_RULES 환불계좌 스냅샷은 지우지 않음'), 1, 128), '-20533 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg; END IF;
    -- 암호화 키 교체(@key_rotation = 1, com.shop.ops.KeyRotation만 켬) 때는 암호문·검색값 두 칸만 바뀌어도 됨 (같은 번호를 새 키로 다시 암호화)
    IF 1 THEN
        IF NOT ((OLD.PAYMENT_CANCEL_ID <=> NEW.PAYMENT_CANCEL_ID) AND (OLD.ACCOUNT_VERIFY_ID <=> NEW.ACCOUNT_VERIFY_ID) AND (OLD.MEMBER_ACCOUNT_ID <=> NEW.MEMBER_ACCOUNT_ID)
                AND (OLD.BANK_CODE <=> NEW.BANK_CODE) AND ((OLD.ACCOUNT_HASH <=> NEW.ACCOUNT_HASH) OR IFNULL(@key_rotation, 0) = 1) AND (OLD.RECIPIENT_TYPE <=> NEW.RECIPIENT_TYPE)
                AND (OLD.CONFIRM_STATUS <=> NEW.CONFIRM_STATUS) AND OLD.REGISTERED_AT = NEW.REGISTERED_AT
                AND ((OLD.HOLDER_NAME <=> NEW.HOLDER_NAME) OR NEW.HOLDER_NAME = '(파기)') AND ((OLD.ACCOUNT_NO_ENC <=> NEW.ACCOUNT_NO_ENC) OR NEW.ACCOUNT_NO_ENC = '(파기)' OR (IFNULL(@key_rotation, 0) = 1 AND NEW.ACCOUNT_NO_ENC LIKE 'enc:v1:%'))) THEN
            SET @err_msg = IFNULL(SUBSTRING('-20533 ' || ('TRG_RFA_RULES 환불계좌 스냅샷은 고치지 않음 (개인정보 파기 (파기)만). 다른 계좌면 새 인증 + 새 행'), 1, 128), '-20533 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
        LEAVE main;
    END IF;
    SELECT ACCOUNT_HASH, BANK_CODE, HOLDER_IDENTITY_AT, HOLDER_IDENTITY_RESULT, HOLDER_IDENTITY_TX_ID, HOLDER_MATCH_RESULT, ORDER_NO, PAYMENT_CANCEL_ID, VERIFY_PURPOSE, VERIFY_STATUS INTO r__ACCOUNT_HASH, r__BANK_CODE, r__HOLDER_IDENTITY_AT, r__HOLDER_IDENTITY_RESULT, r__HOLDER_IDENTITY_TX_ID, r__HOLDER_MATCH_RESULT, r__ORDER_NO, r__PAYMENT_CANCEL_ID, r__VERIFY_PURPOSE, r__VERIFY_STATUS FROM ACCOUNT_VERIFICATION WHERE ACCOUNT_VERIFY_ID = NEW.ACCOUNT_VERIFY_ID;
    IF r__VERIFY_PURPOSE <> '환불계좌확인' OR r__VERIFY_STATUS <> '인증완료' OR IFNULL(r__PAYMENT_CANCEL_ID, -1) <> NEW.PAYMENT_CANCEL_ID
       OR r__BANK_CODE <> NEW.BANK_CODE OR r__ACCOUNT_HASH <> NEW.ACCOUNT_HASH
       OR (NEW.CONFIRM_STATUS = '본인확인완료' AND IFNULL(r__HOLDER_MATCH_RESULT, '-') <> '동일')
       OR (NEW.CONFIRM_STATUS = '제3자본인확인완료' AND (IFNULL(r__HOLDER_MATCH_RESULT, '-') <> '제3자확인완료' OR IFNULL(r__HOLDER_IDENTITY_RESULT, '-') <> '성공'
                                                     OR r__HOLDER_IDENTITY_TX_ID IS NULL OR r__HOLDER_IDENTITY_AT IS NULL))
       OR (NEW.RECIPIENT_TYPE = '본인' AND IFNULL(r__HOLDER_MATCH_RESULT, '-') = '제3자확인완료')
       OR (NEW.RECIPIENT_TYPE = '제3자' AND IFNULL(r__HOLDER_MATCH_RESULT, '-') = '동일') THEN
        SET @err_msg = IFNULL(SUBSTRING('-20531 ' || ('TRG_RFA_RULES 환불계좌가 인증 결과와 맞지 않음 (환불계좌확인·인증완료·같은 결제취소·같은 계좌, 제3자는 예금주 본인확인 성공 후에만)'), 1, 128), '-20531 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    IF NEW.MEMBER_ACCOUNT_ID IS NOT NULL THEN
        SELECT O.MEMBER_ID, O.GUEST_ID INTO v_mem, v_guest FROM ORDERS O WHERE O.ORDER_NO = r__ORDER_NO;
        SELECT MEMBER_ID, ACCOUNT_STATUS, ACCOUNT_HASH INTO v_mba_mem, v_mba_status, v_mba_hash FROM MEMBER_BANK_ACCOUNT WHERE MEMBER_ACCOUNT_ID = NEW.MEMBER_ACCOUNT_ID;
        IF v_mem IS NULL OR v_mba_mem <> v_mem OR v_mba_status <> '사용' OR v_mba_hash <> NEW.ACCOUNT_HASH THEN
            SET @err_msg = IFNULL(SUBSTRING('-20532 ' || ('TRG_RFA_RULES 저장 계좌는 그 주문 회원의 사용 중 계좌이고 같은 계좌여야 함 (비회원 환불은 저장 계좌 없음)'), 1, 128), '-20532 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
    END IF;
    CALL PR_CHECK_INST(NEW.BANK_CODE, '은행', '환불계좌.은행코드');
END//
DELIMITER ;
INSERT INTO NOTIFICATION_TEMPLATE (TEMPLATE_CODE, EVENT_TYPE, CHANNEL, MESSAGE_KIND, TITLE, BODY, KAKAO_TEMPLATE_CODE, USE_YN) VALUES ('ADMIN_NEW_PLACE_SMS', '관리자낯선곳로그인', 'SMS', '정보성', NULL, '[쇼핑몰 관리자] #{일시} 처음 보는 곳(#{접속IP})에서 로그인했습니다. 본인이 아니면 바로 다른 관리자에게 계정 잠금을 요청하세요.', NULL, 'Y');

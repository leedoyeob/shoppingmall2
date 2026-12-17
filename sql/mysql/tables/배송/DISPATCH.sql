-- ============================================================================
-- 발송 (DISPATCH) · 배송 영역
--   상자(운송장) 하나를 한 번 보낸 것 (또는 회수한 것)
-- 가리키는 표 (FK):
--   ADMIN_ID → 관리자(ADMIN).ADMIN_ID   [FK_DSP_ADMIN]
--   CARRIER_CODE → 택배사(CARRIER).CARRIER_CODE   [FK_DSP_CARRIER]
--   SHIPMENT_ID → 배송(SHIPMENT).SHIPMENT_ID   [FK_DSP_SHIPMENT]
-- 이 표를 가리키는 표:
--   배송문제(DELIVERY_PROBLEM).DISPATCH_ID → DISPATCH_ID   [FK_DP_DISPATCH]
--   발송상품(DISPATCH_ITEM).DISPATCH_ID → DISPATCH_ID   [FK_DPI_DISPATCH]
--   알림발송(NOTIFICATION).DISPATCH_ID → DISPATCH_ID   [FKX_NOTI_DISPATCH]
--   배송이력(SHIPMENT_HISTORY).DISPATCH_ID → DISPATCH_ID   [FK_SH_DISPATCH]
-- 칸 설명은 각 칸 COMMENT (이름 · 왜 있는지), 규칙은 CHECK·UNIQUE·FK와 아래 트리거. 원본: mmd/배송.mmd
-- ============================================================================
SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs;
SET FOREIGN_KEY_CHECKS = 0;
SET SESSION sql_mode = CONCAT(@@SESSION.sql_mode, ',PIPES_AS_CONCAT');

DROP TABLE IF EXISTS `DISPATCH`;
CREATE TABLE `DISPATCH` (
  `DISPATCH_ID` bigint NOT NULL AUTO_INCREMENT COMMENT '발송ID · 상자(운송장) 하나를 한 번 보낸 것 (또는 회수한 것)',
  `SHIPMENT_ID` bigint NOT NULL COMMENT '배송ID · 어느 배송의 상자인지',
  `SHIPMENT_TYPE` varchar(20) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '발송종류 · 처음 보내는 상자인지, 다시 보내는 상자인지, 반품·교환으로 가져오는 상자인지',
  `DELIVERY_METHOD` varchar(20) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '보내는방법 · 계약 택배·직접 접수 택배·퀵·방문수령 중 무엇으로 보내는지',
  `CARRIER_CODE` varchar(10) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '택배사코드 · 어느 택배사인지',
  `TRACKING_NO` varchar(30) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '운송장번호 · 배송 조회 번호',
  `TRACKING_REGISTERED_AT` datetime DEFAULT NULL COMMENT '운송장넣은일시 · 운송장번호를 넣은 때',
  `LABEL_PRINTED_AT` datetime DEFAULT NULL COMMENT '송장출력일시 · 송장을 마지막으로 뽑은 때 (뽑고 안 보낸 상자를 찾으려고)',
  `LABEL_PRINT_COUNT` int NOT NULL DEFAULT '0' COMMENT '송장출력횟수 · 송장을 몇 번 뽑았는지 (두 번 넘게 뽑으면 중복 발송을 의심)',
  `SHIPMENT_STATUS` varchar(20) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '배송상태 · 상자가 지금 어디쯤인지 (준비중·보류·대기·배송중·완료·실패·취소)',
  `HOLD_REASON` varchar(20) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '보류이유 · 보내지 않고 멈춘 이유 (고객 요청·입금 확인 등)',
  `SHIPPED_AT` datetime DEFAULT NULL COMMENT '발송일시 · 택배사에 넘긴 때 (출고 통계 기준)',
  `DELIVERED_AT` datetime DEFAULT NULL COMMENT '배송완료일시 · 고객이 받은 때',
  `ADMIN_ID` varchar(50) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '처리관리자ID · 운송장을 넣었거나 직접 건넨 관리자',
  `PICKUP_NAME` varchar(50) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '회수지사람 · 배송 주소가 아닌 곳에서 가져가야 할 때 상품을 내어 줄 사람 (고객이 이사했거나 회사에서 내어 줄 때)',
  `PICKUP_PHONE` varchar(20) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '회수지연락처 · 회수 기사가 연락할 번호',
  `PICKUP_ZIPCODE` varchar(5) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '회수지우편번호 · 회수할 곳 우편번호 (도서산간 회수 추가운임 판단)',
  `PICKUP_ROAD_ADDRESS` varchar(200) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '회수지주소 · 회수할 곳 주소',
  `PICKUP_ADDRESS_DETAIL` varchar(200) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '회수지상세주소 · 동·호수',
  `PICKUP_MEMO` varchar(300) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '회수요청사항 · 기사에게 전할 말 (예 경비실에 맡겨 둠)',
  `CREATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '만든사람 · 이 행을 누가 만들었는지 (문제가 생기면 따라가 보려고)',
  `CREATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '만든일시 · 이 행을 언제 만들었는지',
  `UPDATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '고친사람 · 이 행을 마지막으로 누가 고쳤는지',
  `UPDATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '고친일시 · 이 행을 마지막으로 언제 고쳤는지',
  PRIMARY KEY (`DISPATCH_ID`),
  UNIQUE KEY `UQ_DSP_TRACKING` (((case when ((`CARRIER_CODE` is null) and (`TRACKING_NO` is null)) then NULL else cast(ifnull(`CARRIER_CODE`,_utf8mb4'~') as char(100) charset utf8mb4) end)),((case when ((`CARRIER_CODE` is null) and (`TRACKING_NO` is null)) then NULL else cast(ifnull(`TRACKING_NO`,_utf8mb4'~') as char(100) charset utf8mb4) end))),
  KEY `FK_DSP_SHIPMENT` (`SHIPMENT_ID`),
  KEY `FK_DSP_ADMIN` (`ADMIN_ID`),
  KEY `FK_DSP_CARRIER` (`CARRIER_CODE`),
  CONSTRAINT `FK_DSP_ADMIN` FOREIGN KEY (`ADMIN_ID`) REFERENCES `ADMIN` (`ADMIN_ID`),
  CONSTRAINT `FK_DSP_CARRIER` FOREIGN KEY (`CARRIER_CODE`) REFERENCES `CARRIER` (`CARRIER_CODE`),
  CONSTRAINT `FK_DSP_SHIPMENT` FOREIGN KEY (`SHIPMENT_ID`) REFERENCES `SHIPMENT` (`SHIPMENT_ID`),
  CONSTRAINT `CK_DSP_DELIVERED` CHECK ((((`SHIPMENT_STATUS` = _utf8mb4'배송완료') and (`DELIVERED_AT` is not null)) or ((`SHIPMENT_STATUS` <> _utf8mb4'배송완료') and (`DELIVERED_AT` is null)))),
  CONSTRAINT `CK_DSP_HOLD` CHECK ((((`SHIPMENT_STATUS` = _utf8mb4'배송보류') and (`HOLD_REASON` is not null) and (`HOLD_REASON` in (_utf8mb4'고객요청',_utf8mb4'입금확인',_utf8mb4'주문확인',_utf8mb4'재고부족',_utf8mb4'주소확인'))) or ((`SHIPMENT_STATUS` <> _utf8mb4'배송보류') and (`HOLD_REASON` is null)))),
  CONSTRAINT `CK_DSP_LABEL` CHECK ((((`LABEL_PRINT_COUNT` = 0) and (`LABEL_PRINTED_AT` is null)) or ((`LABEL_PRINT_COUNT` >= 1) and (`LABEL_PRINTED_AT` is not null) and (`TRACKING_NO` is not null)))),
  CONSTRAINT `CK_DSP_METHOD` CHECK ((`DELIVERY_METHOD` in (_utf8mb4'계약택배',_utf8mb4'개인택배',_utf8mb4'퀵',_utf8mb4'방문수령'))),
  CONSTRAINT `CK_DSP_PICKUP` CHECK ((((`PICKUP_NAME` is null) and (`PICKUP_PHONE` is null) and (`PICKUP_ZIPCODE` is null) and (`PICKUP_ROAD_ADDRESS` is null) and (`PICKUP_ADDRESS_DETAIL` is null) and (`PICKUP_MEMO` is null)) or ((`SHIPMENT_TYPE` = _utf8mb4'회수') and (`PICKUP_NAME` is not null) and (`PICKUP_PHONE` is not null) and (`PICKUP_ZIPCODE` is not null) and (`PICKUP_ROAD_ADDRESS` is not null) and regexp_like(`PICKUP_PHONE`,_utf8mb4'^[0-9-]+$') and regexp_like(`PICKUP_ZIPCODE`,_utf8mb4'^[0-9]{5}$')))),
  CONSTRAINT `CK_DSP_REG` CHECK (((`TRACKING_REGISTERED_AT` is null) or (`TRACKING_NO` is not null))),
  CONSTRAINT `CK_DSP_SHIPPED` CHECK ((((`SHIPMENT_STATUS` in (_utf8mb4'배송준비중',_utf8mb4'배송보류',_utf8mb4'배송대기',_utf8mb4'배송취소')) and (`SHIPPED_AT` is null)) or ((`SHIPMENT_STATUS` in (_utf8mb4'배송중',_utf8mb4'배송실패')) and (`SHIPPED_AT` is not null)) or ((`SHIPMENT_STATUS` = _utf8mb4'배송완료') and ((`DELIVERY_METHOD` = _utf8mb4'방문수령') or (`SHIPPED_AT` is not null))))),
  CONSTRAINT `CK_DSP_STATUS` CHECK ((`SHIPMENT_STATUS` in (_utf8mb4'배송준비중',_utf8mb4'배송보류',_utf8mb4'배송대기',_utf8mb4'배송중',_utf8mb4'배송완료',_utf8mb4'배송실패',_utf8mb4'배송취소'))),
  CONSTRAINT `CK_DSP_TIME` CHECK (((`DELIVERED_AT` is null) or (`SHIPPED_AT` is null) or (`SHIPPED_AT` <= `DELIVERED_AT`))),
  CONSTRAINT `CK_DSP_TRACK_FMT` CHECK (((`TRACKING_NO` is null) or regexp_like(`TRACKING_NO`,_utf8mb4'^[0-9A-Z]+$') or ((`DELIVERY_METHOD` = _utf8mb4'퀵') and regexp_like(`TRACKING_NO`,_utf8mb4'^[0-9A-Z-]+$')))),
  CONSTRAINT `CK_DSP_TRACKING` CHECK ((((`SHIPMENT_STATUS` in (_utf8mb4'배송준비중',_utf8mb4'배송보류',_utf8mb4'배송취소')) and (`TRACKING_NO` is null)) or ((`SHIPMENT_STATUS` not in (_utf8mb4'배송준비중',_utf8mb4'배송보류',_utf8mb4'배송취소')) and ((`DELIVERY_METHOD` = _utf8mb4'방문수령') or ((`TRACKING_NO` is not null) and (`CARRIER_CODE` is not null)))))),
  CONSTRAINT `CK_DSP_TYPE` CHECK ((`SHIPMENT_TYPE` in (_utf8mb4'출고',_utf8mb4'재발송',_utf8mb4'회수')))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_as_cs COMMENT='발송';

-- 트리거 11개
DELIMITER //
DROP TRIGGER IF EXISTS `TRG_DSP_ROW_I`//
CREATE TRIGGER `TRG_DSP_ROW_I` BEFORE INSERT ON `DISPATCH` FOR EACH ROW main: BEGIN
    DECLARE v_cnt DECIMAL(20,4);
    DECLARE v_ok TINYINT;
    DECLARE o VARCHAR(20);
    DECLARE n VARCHAR(20);
    DECLARE v_ctype VARCHAR(10);
    DECLARE v_cuse CHAR(1);
    
    
    IF NEW.TRACKING_NO IS NULL THEN
        SET NEW.TRACKING_REGISTERED_AT = NULL;
    ELSEIF NEW.TRACKING_REGISTERED_AT IS NULL OR (0 AND IFNULL(NULL, '-') <> NEW.TRACKING_NO AND NEW.TRACKING_REGISTERED_AT = NULL) THEN
        SET NEW.TRACKING_REGISTERED_AT = NOW();
    END IF;
    
    IF 0 AND NULL IS NOT NULL AND IFNULL(NEW.TRACKING_NO, '-') <> NULL THEN
        SET NEW.LABEL_PRINTED_AT = NULL; SET NEW.LABEL_PRINT_COUNT = 0;
    ELSEIF (IFNULL(@delivery_load, 0) = 0) AND NEW.LABEL_PRINTED_AT IS NOT NULL
          AND (1 OR NULL IS NULL OR NEW.LABEL_PRINTED_AT <> NULL) THEN
        SET NEW.LABEL_PRINT_COUNT = CASE WHEN 1 THEN 0 ELSE IFNULL(NULL, 0) END + 1;
    END IF;
    IF NEW.DELIVERY_METHOD = '방문수령' THEN
        IF NEW.CARRIER_CODE IS NOT NULL OR NEW.TRACKING_NO IS NOT NULL THEN
            SET @err_msg = IFNULL(SUBSTRING('-20102 ' || ('TRG_DSP_ROW 방문수령 택배정보: 방문수령은 택배사·운송장이 없어요'), 1, 128), '-20102 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
        IF NEW.SHIPMENT_STATUS NOT IN ('배송준비중', '배송보류', '배송완료', '배송취소') THEN
            SET @err_msg = IFNULL(SUBSTRING('-20104 ' || ('TRG_DSP_ROW 방문수령 상태: 배송준비중 / 배송보류 / 배송완료 / 배송취소만'), 1, 128), '-20104 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
        IF NEW.SHIPMENT_STATUS = '배송완료' AND NEW.ADMIN_ID IS NULL THEN
            SET @err_msg = IFNULL(SUBSTRING('-20103 ' || ('TRG_DSP_ROW 방문수령 관리자: 건넨 관리자 필수'), 1, 128), '-20103 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
    END IF;
    IF (IFNULL(@delivery_load, 0) = 0) AND (NEW.SHIPPED_AT > NOW() + INTERVAL 10 MINUTE OR NEW.DELIVERED_AT > NOW() + INTERVAL 10 MINUTE OR NEW.TRACKING_REGISTERED_AT > NOW() + INTERVAL 10 MINUTE OR NEW.LABEL_PRINTED_AT > NOW() + INTERVAL 10 MINUTE) THEN
        SET @err_msg = IFNULL(SUBSTRING('-20130 ' || ('TRG_DSP_ROW 미래 시각: 발송일시·배송완료일시·운송장넣은일시·송장출력일시는 지금 이후일 수 없음'), 1, 128), '-20130 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    
    IF NEW.CARRIER_CODE IS NOT NULL THEN
        BEGIN  DECLARE EXIT HANDLER FOR NOT FOUND BEGIN SET v_ctype = NULL; END;
    
            SELECT CARRIER_TYPE, USE_YN INTO v_ctype, v_cuse FROM CARRIER WHERE CARRIER_CODE = NEW.CARRIER_CODE;
         END;
        IF v_ctype IS NOT NULL THEN
            IF (NEW.DELIVERY_METHOD = '퀵' AND v_ctype <> '퀵') OR (NEW.DELIVERY_METHOD IN ('계약택배', '개인택배') AND v_ctype <> '택배') THEN
                SET @err_msg = IFNULL(SUBSTRING('-20135 ' || ('TRG_DSP_ROW 택배사 구분: 퀵은 퀵업체, 계약택배·개인택배는 택배사만'), 1, 128), '-20135 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
            END IF;
            IF v_cuse = 'N' AND (1 OR IFNULL(NULL, '-') <> NEW.CARRIER_CODE) AND (IFNULL(@delivery_load, 0) = 0) THEN
                SET @err_msg = IFNULL(SUBSTRING('-20136 ' || ('TRG_DSP_ROW 안 쓰는 택배사: 사용여부 N인 택배사로 새로 보낼 수 없음'), 1, 128), '-20136 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
            END IF;
            
            IF NEW.DELIVERY_METHOD = '계약택배' AND (1 OR IFNULL(NULL, '-') <> NEW.CARRIER_CODE) AND (IFNULL(@delivery_load, 0) = 0) THEN
                SELECT COUNT(*) INTO v_cnt FROM CARRIER_CONTRACT
                 WHERE CARRIER_CODE = NEW.CARRIER_CODE AND START_DATE <= CURDATE() AND (END_DATE IS NULL OR END_DATE >= CURDATE());
                IF v_cnt = 0 THEN
                    SET @err_msg = IFNULL(SUBSTRING('-20145 ' || ('TRG_DSP_ROW 계약 없음: 계약택배는 오늘 유효한 택배계약이 있는 택배사로만 보냄'), 1, 128), '-20145 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
                END IF;
            END IF;
        END IF;
    END IF;
    
    IF NEW.SHIPMENT_TYPE = '출고' AND NEW.DELIVERY_METHOD <> '방문수령' AND NEW.SHIPMENT_STATUS <> '배송취소' THEN
        SELECT COUNT(*) INTO v_cnt FROM SHIPMENT WHERE SHIPMENT_ID = NEW.SHIPMENT_ID AND RECEIPT_METHOD = '방문수령';
        IF v_cnt > 0 THEN
            SET @err_msg = IFNULL(SUBSTRING('-20138 ' || ('TRG_DSP_ROW 방문수령 배송: 고객이 방문수령을 골랐으니 출고 상자는 방문수령만'), 1, 128), '-20138 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
    END IF;
    
    IF (IFNULL(@delivery_load, 0) = 0) AND NEW.SHIPMENT_STATUS IN ('배송중', '배송완료') AND (1 OR NULL NOT IN ('배송중', '배송완료')) THEN
        SELECT COUNT(*) INTO v_cnt FROM SHIPPING_SURCHARGE WHERE SHIPMENT_ID = NEW.SHIPMENT_ID AND SURCHARGE_STATUS = '청구';
        IF v_cnt > 0 THEN
            SET @err_msg = IFNULL(SUBSTRING('-20137 ' || ('TRG_DSP_ROW 추가금 미처리: 청구 중인 배송추가금을 결제하거나 면제해야 보냄'), 1, 128), '-20137 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
    END IF;
    IF NEW.ADMIN_ID IS NOT NULL AND (1 OR IFNULL(NULL, '-') <> NEW.ADMIN_ID) AND NOT FN_ADMIN_ACTIVE(NEW.ADMIN_ID) THEN
        SET @err_msg = IFNULL(SUBSTRING('-20120 ' || ('TRG_DSP_ROW 재직 관리자 아님: 퇴사·휴직·잠금 관리자는 처리할 수 없음'), 1, 128), '-20120 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    IF NOT 0 OR (IFNULL(@delivery_load, 0) = 1) THEN LEAVE main; END IF;

    SET o = NULL; SET n = NEW.SHIPMENT_STATUS;
    
    IF o <> n AND n IN ('배송준비중', '배송보류', '배송대기', '배송중', '배송완료', '배송실패', '배송취소') THEN  
        SET v_ok = (o = '배송준비중' AND n IN ('배송보류', '배송대기', '배송중', '배송취소'))
             OR (o = '배송준비중' AND n = '배송완료' AND NEW.DELIVERY_METHOD = '방문수령')
             OR (o = '배송보류' AND n IN ('배송준비중', '배송취소'))
             OR (o = '배송대기' AND n IN ('배송준비중', '배송보류', '배송중', '배송취소'))
             OR (o = '배송중' AND n IN ('배송완료', '배송실패', '배송대기', '배송준비중'));
        IF NOT v_ok THEN
            SET @err_msg = IFNULL(SUBSTRING('-20110 ' || ('TRG_DSP_ROW 상태 변경 불가: ' || IFNULL(o, '') || ' → ' || IFNULL(n, '') || ' (배송완료·배송실패·배송취소는 끝, 배송취소는 배송중 전만)'), 1, 128), '-20110 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
        IF o = '배송중' AND n IN ('배송대기', '배송준비중') THEN
            SELECT COUNT(*) INTO v_cnt FROM SHIPMENT_HISTORY WHERE DISPATCH_ID = NEW.DISPATCH_ID AND SOURCE = '택배사조회';
            IF v_cnt > 0 THEN
                SET @err_msg = IFNULL(SUBSTRING('-20122 ' || ('TRG_DSP_ROW 되돌리기 불가: 택배사가 이미 집화한 상자'), 1, 128), '-20122 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
            END IF;
        END IF;
    END IF;
    
    IF o IN ('배송중', '배송완료', '배송실패') THEN
        IF NEW.SHIPMENT_ID <> NULL OR NEW.SHIPMENT_TYPE <> NULL OR NEW.DELIVERY_METHOD <> NULL
           OR (NEW.TRACKING_NO IS NOT NULL AND (IFNULL(NULL, '-') <> NEW.TRACKING_NO OR IFNULL(NULL, '-') <> IFNULL(NEW.CARRIER_CODE, '-')))
           OR (o = '배송완료' AND NEW.DELIVERED_AT <> NULL)
           OR (n = o AND IFNULL(NEW.SHIPPED_AT, NOW()) <> IFNULL(NULL, NOW())) THEN
            SET @err_msg = IFNULL(SUBSTRING('-20121 ' || ('TRG_DSP_ROW 상자 잠금: 보낸 상자의 운송장·택배사·방법·종류·받는 곳·발송일시는 못 바꿈'), 1, 128), '-20121 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
    END IF;

END//

DROP TRIGGER IF EXISTS `TRG_DSP_NOT_EMPTY_INS`//
CREATE TRIGGER `TRG_DSP_NOT_EMPTY_INS` BEFORE INSERT ON `DISPATCH` FOR EACH ROW BEGIN
    IF NEW.SHIPMENT_STATUS IN ('배송중', '배송완료', '배송실패') AND IFNULL(@load_mode, 0) = 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = '-20148 TRG_DSP_NOT_EMPTY_INS 상자는 배송준비중·배송보류·배송대기로 만들고 상품을 넣은 뒤 보냄';
    END IF;
END//

DROP TRIGGER IF EXISTS `TRG_DSP_SET_I`//
CREATE TRIGGER `TRG_DSP_SET_I` AFTER INSERT ON `DISPATCH` FOR EACH ROW main: BEGIN
    
     CALL CHK_DISPATCH_SET; 
END//

DROP TRIGGER IF EXISTS `TRG_DSP_LOG_I`//
CREATE TRIGGER `TRG_DSP_LOG_I` AFTER INSERT ON `DISPATCH` FOR EACH ROW BEGIN CALL PR_SH_LOG(NEW.SHIPMENT_ID, NEW.DISPATCH_ID, NULL, NULL, NULL, NEW.SHIPMENT_STATUS, CASE WHEN NEW.HOLD_REASON IS NOT NULL THEN '보류사유: ' || IFNULL(NEW.HOLD_REASON, '') END); END//

DROP TRIGGER IF EXISTS `TRG_DSP_ORDER_STATUS_I`//
CREATE TRIGGER `TRG_DSP_ORDER_STATUS_I` AFTER INSERT ON `DISPATCH` FOR EACH ROW BEGIN IF NEW.SHIPMENT_TYPE IN ('출고', '재발송') THEN CALL PR_SYNC_ORDERS_OF_DISPATCH(NEW.DISPATCH_ID); END IF; END//

DROP TRIGGER IF EXISTS `TRG_DSP_ROW_U`//
CREATE TRIGGER `TRG_DSP_ROW_U` BEFORE UPDATE ON `DISPATCH` FOR EACH ROW main: BEGIN
    DECLARE v_cnt DECIMAL(20,4);
    DECLARE v_ok TINYINT;
    DECLARE o VARCHAR(20);
    DECLARE n VARCHAR(20);
    DECLARE v_ctype VARCHAR(10);
    DECLARE v_cuse CHAR(1);
    
    
    IF NEW.TRACKING_NO IS NULL THEN
        SET NEW.TRACKING_REGISTERED_AT = NULL;
    ELSEIF NEW.TRACKING_REGISTERED_AT IS NULL OR (1 AND IFNULL(OLD.TRACKING_NO, '-') <> NEW.TRACKING_NO AND NEW.TRACKING_REGISTERED_AT = OLD.TRACKING_REGISTERED_AT) THEN
        SET NEW.TRACKING_REGISTERED_AT = NOW();
    END IF;
    
    IF 1 AND OLD.TRACKING_NO IS NOT NULL AND IFNULL(NEW.TRACKING_NO, '-') <> OLD.TRACKING_NO THEN
        SET NEW.LABEL_PRINTED_AT = NULL; SET NEW.LABEL_PRINT_COUNT = 0;
    ELSEIF (IFNULL(@delivery_load, 0) = 0) AND NEW.LABEL_PRINTED_AT IS NOT NULL
          AND (0 OR OLD.LABEL_PRINTED_AT IS NULL OR NEW.LABEL_PRINTED_AT <> OLD.LABEL_PRINTED_AT) THEN
        SET NEW.LABEL_PRINT_COUNT = CASE WHEN 0 THEN 0 ELSE IFNULL(OLD.LABEL_PRINT_COUNT, 0) END + 1;
    END IF;
    IF NEW.DELIVERY_METHOD = '방문수령' THEN
        IF NEW.CARRIER_CODE IS NOT NULL OR NEW.TRACKING_NO IS NOT NULL THEN
            SET @err_msg = IFNULL(SUBSTRING('-20102 ' || ('TRG_DSP_ROW 방문수령 택배정보: 방문수령은 택배사·운송장이 없어요'), 1, 128), '-20102 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
        IF NEW.SHIPMENT_STATUS NOT IN ('배송준비중', '배송보류', '배송완료', '배송취소') THEN
            SET @err_msg = IFNULL(SUBSTRING('-20104 ' || ('TRG_DSP_ROW 방문수령 상태: 배송준비중 / 배송보류 / 배송완료 / 배송취소만'), 1, 128), '-20104 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
        IF NEW.SHIPMENT_STATUS = '배송완료' AND NEW.ADMIN_ID IS NULL THEN
            SET @err_msg = IFNULL(SUBSTRING('-20103 ' || ('TRG_DSP_ROW 방문수령 관리자: 건넨 관리자 필수'), 1, 128), '-20103 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
    END IF;
    IF (IFNULL(@delivery_load, 0) = 0) AND (NEW.SHIPPED_AT > NOW() + INTERVAL 10 MINUTE OR NEW.DELIVERED_AT > NOW() + INTERVAL 10 MINUTE OR NEW.TRACKING_REGISTERED_AT > NOW() + INTERVAL 10 MINUTE OR NEW.LABEL_PRINTED_AT > NOW() + INTERVAL 10 MINUTE) THEN
        SET @err_msg = IFNULL(SUBSTRING('-20130 ' || ('TRG_DSP_ROW 미래 시각: 발송일시·배송완료일시·운송장넣은일시·송장출력일시는 지금 이후일 수 없음'), 1, 128), '-20130 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    
    IF NEW.CARRIER_CODE IS NOT NULL THEN
        BEGIN  DECLARE EXIT HANDLER FOR NOT FOUND BEGIN SET v_ctype = NULL; END;
    
            SELECT CARRIER_TYPE, USE_YN INTO v_ctype, v_cuse FROM CARRIER WHERE CARRIER_CODE = NEW.CARRIER_CODE;
         END;
        IF v_ctype IS NOT NULL THEN
            IF (NEW.DELIVERY_METHOD = '퀵' AND v_ctype <> '퀵') OR (NEW.DELIVERY_METHOD IN ('계약택배', '개인택배') AND v_ctype <> '택배') THEN
                SET @err_msg = IFNULL(SUBSTRING('-20135 ' || ('TRG_DSP_ROW 택배사 구분: 퀵은 퀵업체, 계약택배·개인택배는 택배사만'), 1, 128), '-20135 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
            END IF;
            IF v_cuse = 'N' AND (0 OR IFNULL(OLD.CARRIER_CODE, '-') <> NEW.CARRIER_CODE) AND (IFNULL(@delivery_load, 0) = 0) THEN
                SET @err_msg = IFNULL(SUBSTRING('-20136 ' || ('TRG_DSP_ROW 안 쓰는 택배사: 사용여부 N인 택배사로 새로 보낼 수 없음'), 1, 128), '-20136 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
            END IF;
            
            IF NEW.DELIVERY_METHOD = '계약택배' AND (0 OR IFNULL(OLD.CARRIER_CODE, '-') <> NEW.CARRIER_CODE) AND (IFNULL(@delivery_load, 0) = 0) THEN
                SELECT COUNT(*) INTO v_cnt FROM CARRIER_CONTRACT
                 WHERE CARRIER_CODE = NEW.CARRIER_CODE AND START_DATE <= CURDATE() AND (END_DATE IS NULL OR END_DATE >= CURDATE());
                IF v_cnt = 0 THEN
                    SET @err_msg = IFNULL(SUBSTRING('-20145 ' || ('TRG_DSP_ROW 계약 없음: 계약택배는 오늘 유효한 택배계약이 있는 택배사로만 보냄'), 1, 128), '-20145 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
                END IF;
            END IF;
        END IF;
    END IF;
    
    IF NEW.SHIPMENT_TYPE = '출고' AND NEW.DELIVERY_METHOD <> '방문수령' AND NEW.SHIPMENT_STATUS <> '배송취소' THEN
        SELECT COUNT(*) INTO v_cnt FROM SHIPMENT WHERE SHIPMENT_ID = NEW.SHIPMENT_ID AND RECEIPT_METHOD = '방문수령';
        IF v_cnt > 0 THEN
            SET @err_msg = IFNULL(SUBSTRING('-20138 ' || ('TRG_DSP_ROW 방문수령 배송: 고객이 방문수령을 골랐으니 출고 상자는 방문수령만'), 1, 128), '-20138 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
    END IF;
    
    IF (IFNULL(@delivery_load, 0) = 0) AND NEW.SHIPMENT_STATUS IN ('배송중', '배송완료') AND (0 OR OLD.SHIPMENT_STATUS NOT IN ('배송중', '배송완료')) THEN
        SELECT COUNT(*) INTO v_cnt FROM SHIPPING_SURCHARGE WHERE SHIPMENT_ID = NEW.SHIPMENT_ID AND SURCHARGE_STATUS = '청구';
        IF v_cnt > 0 THEN
            SET @err_msg = IFNULL(SUBSTRING('-20137 ' || ('TRG_DSP_ROW 추가금 미처리: 청구 중인 배송추가금을 결제하거나 면제해야 보냄'), 1, 128), '-20137 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
    END IF;
    IF NEW.ADMIN_ID IS NOT NULL AND (0 OR IFNULL(OLD.ADMIN_ID, '-') <> NEW.ADMIN_ID) AND NOT FN_ADMIN_ACTIVE(NEW.ADMIN_ID) THEN
        SET @err_msg = IFNULL(SUBSTRING('-20120 ' || ('TRG_DSP_ROW 재직 관리자 아님: 퇴사·휴직·잠금 관리자는 처리할 수 없음'), 1, 128), '-20120 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    IF NOT 1 OR (IFNULL(@delivery_load, 0) = 1) THEN LEAVE main; END IF;

    SET o = OLD.SHIPMENT_STATUS; SET n = NEW.SHIPMENT_STATUS;
    
    IF o <> n AND n IN ('배송준비중', '배송보류', '배송대기', '배송중', '배송완료', '배송실패', '배송취소') THEN  
        SET v_ok = (o = '배송준비중' AND n IN ('배송보류', '배송대기', '배송중', '배송취소'))
             OR (o = '배송준비중' AND n = '배송완료' AND NEW.DELIVERY_METHOD = '방문수령')
             OR (o = '배송보류' AND n IN ('배송준비중', '배송취소'))
             OR (o = '배송대기' AND n IN ('배송준비중', '배송보류', '배송중', '배송취소'))
             OR (o = '배송중' AND n IN ('배송완료', '배송실패', '배송대기', '배송준비중'));
        IF NOT v_ok THEN
            SET @err_msg = IFNULL(SUBSTRING('-20110 ' || ('TRG_DSP_ROW 상태 변경 불가: ' || IFNULL(o, '') || ' → ' || IFNULL(n, '') || ' (배송완료·배송실패·배송취소는 끝, 배송취소는 배송중 전만)'), 1, 128), '-20110 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
        IF o = '배송중' AND n IN ('배송대기', '배송준비중') THEN
            SELECT COUNT(*) INTO v_cnt FROM SHIPMENT_HISTORY WHERE DISPATCH_ID = NEW.DISPATCH_ID AND SOURCE = '택배사조회';
            IF v_cnt > 0 THEN
                SET @err_msg = IFNULL(SUBSTRING('-20122 ' || ('TRG_DSP_ROW 되돌리기 불가: 택배사가 이미 집화한 상자'), 1, 128), '-20122 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
            END IF;
        END IF;
    END IF;
    
    IF o IN ('배송중', '배송완료', '배송실패') THEN
        IF NEW.SHIPMENT_ID <> OLD.SHIPMENT_ID OR NEW.SHIPMENT_TYPE <> OLD.SHIPMENT_TYPE OR NEW.DELIVERY_METHOD <> OLD.DELIVERY_METHOD
           OR (NEW.TRACKING_NO IS NOT NULL AND (IFNULL(OLD.TRACKING_NO, '-') <> NEW.TRACKING_NO OR IFNULL(OLD.CARRIER_CODE, '-') <> IFNULL(NEW.CARRIER_CODE, '-')))
           OR (o = '배송완료' AND NEW.DELIVERED_AT <> OLD.DELIVERED_AT)
           OR (n = o AND IFNULL(NEW.SHIPPED_AT, NOW()) <> IFNULL(OLD.SHIPPED_AT, NOW())) THEN
            SET @err_msg = IFNULL(SUBSTRING('-20121 ' || ('TRG_DSP_ROW 상자 잠금: 보낸 상자의 운송장·택배사·방법·종류·받는 곳·발송일시는 못 바꿈'), 1, 128), '-20121 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
    END IF;

END//

DROP TRIGGER IF EXISTS `TRG_DSP_NOT_EMPTY`//
CREATE TRIGGER `TRG_DSP_NOT_EMPTY` BEFORE UPDATE ON `DISPATCH` FOR EACH ROW BEGIN
    IF NEW.SHIPMENT_STATUS IN ('배송대기', '배송중', '배송완료') AND NOT (NEW.SHIPMENT_STATUS <=> OLD.SHIPMENT_STATUS)
       AND IFNULL(@load_mode, 0) = 0
       AND NOT EXISTS (SELECT 1 FROM DISPATCH_ITEM di WHERE di.DISPATCH_ID = NEW.DISPATCH_ID) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = '-20148 TRG_DSP_NOT_EMPTY 상품 줄이 없는 상자는 보낼 수 없음 (발송상품을 먼저 넣기)';
    END IF;
END//

DROP TRIGGER IF EXISTS `TRG_DSP_SET_U`//
CREATE TRIGGER `TRG_DSP_SET_U` AFTER UPDATE ON `DISPATCH` FOR EACH ROW main: BEGIN
    
     CALL CHK_DISPATCH_SET; 
END//

DROP TRIGGER IF EXISTS `TRG_DSP_LOG_U`//
CREATE TRIGGER `TRG_DSP_LOG_U` AFTER UPDATE ON `DISPATCH` FOR EACH ROW BEGIN
    IF NOT (OLD.SHIPMENT_STATUS <=> NEW.SHIPMENT_STATUS) THEN
        CALL PR_SH_LOG(NEW.SHIPMENT_ID, NEW.DISPATCH_ID, NULL, NULL, OLD.SHIPMENT_STATUS, NEW.SHIPMENT_STATUS, CASE WHEN NEW.HOLD_REASON IS NOT NULL THEN '보류사유: ' || IFNULL(NEW.HOLD_REASON, '') END);
    END IF;
END//

DROP TRIGGER IF EXISTS `TRG_DSP_ORDER_STATUS_U`//
CREATE TRIGGER `TRG_DSP_ORDER_STATUS_U` AFTER UPDATE ON `DISPATCH` FOR EACH ROW BEGIN IF NEW.SHIPMENT_TYPE IN ('출고', '재발송') AND NOT (OLD.SHIPMENT_STATUS <=> NEW.SHIPMENT_STATUS) THEN CALL PR_SYNC_ORDERS_OF_DISPATCH(NEW.DISPATCH_ID); END IF; END//

DROP TRIGGER IF EXISTS `TRG_DSP_PICKUP_REFUND`//
CREATE TRIGGER `TRG_DSP_PICKUP_REFUND` AFTER UPDATE ON `DISPATCH` FOR EACH ROW main: BEGIN
    DECLARE v_courier, v_done INT; DECLARE v_fee, v_remote BIGINT; DECLARE v_method VARCHAR(20);
    IF IFNULL(@delivery_load, 0) = 1 OR NOT (NEW.SHIPMENT_STATUS = '배송완료' AND OLD.SHIPMENT_STATUS <> '배송완료' AND NEW.DELIVERY_METHOD = '방문수령' AND NEW.SHIPMENT_TYPE = '출고') THEN
        LEAVE main;
    END IF;
    SELECT RECEIPT_METHOD INTO v_method FROM SHIPMENT WHERE SHIPMENT_ID = NEW.SHIPMENT_ID;
    SELECT COUNT(*) INTO v_courier FROM DISPATCH WHERE SHIPMENT_ID = NEW.SHIPMENT_ID AND SHIPMENT_TYPE = '출고' AND SHIPMENT_STATUS <> '배송취소'
       AND (DELIVERY_METHOD <> '방문수령' OR SHIPMENT_STATUS <> '배송완료');
    SELECT COUNT(*) INTO v_done FROM SHIPPING_SURCHARGE WHERE SHIPMENT_ID = NEW.SHIPMENT_ID AND SURCHARGE_TYPE = '방문수령환불' AND SURCHARGE_STATUS <> '취소';
    IF v_method = '택배' AND v_courier = 0 AND v_done = 0 THEN
        SELECT IFNULL(MAX(DELIVERY_FEE), 0), IFNULL(MAX(REMOTE_AREA_FEE), 0) INTO v_fee, v_remote FROM ORDERS WHERE ORDER_NO = (SELECT ORDER_NO FROM SHIPMENT WHERE SHIPMENT_ID = NEW.SHIPMENT_ID);
        SELECT v_remote + IFNULL(SUM(CASE WHEN SURCHARGE_TYPE IN ('도서산간주소변경', '택배전환') AND SURCHARGE_STATUS = '결제완료' THEN AMOUNT
                                         WHEN SURCHARGE_TYPE = '도서산간환불' AND SURCHARGE_STATUS IN ('환불예정', '환불완료') THEN -AMOUNT ELSE 0 END), 0)
          INTO v_remote FROM SHIPPING_SURCHARGE WHERE SHIPMENT_ID = NEW.SHIPMENT_ID;
        IF v_fee + v_remote > 0 THEN
            INSERT INTO SHIPPING_SURCHARGE (SHIPPING_SURCHARGE_ID, SHIPMENT_ID, SETTLE_DIRECTION, SURCHARGE_TYPE, AMOUNT, REASON, CHARGED_AT, SURCHARGE_STATUS, CREATED_BY)
            VALUES (NEXTVAL('SEQ_SHIPPING_SURCHARGE'), NEW.SHIPMENT_ID, '돌려줌', '방문수령환불', v_fee + v_remote,
                    '택배로 주문했지만 창고에서 직접 받아 감 (배송비 ' || IFNULL(v_fee, '') || ' + 도서산간·추가금 ' || IFNULL(v_remote, '') || ')', NOW(), '환불예정', IFNULL(@admin_id, 'SYSTEM'));
        END IF;
    END IF;
END//

DELIMITER ;
SET FOREIGN_KEY_CHECKS = 1;

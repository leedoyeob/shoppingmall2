-- ============================================================================
-- 배송이력 (SHIPMENT_HISTORY) · 배송 영역
--   배송에 일어난 일 한 건 (상태 변화·택배 추적·문제 처리)
-- 가리키는 표 (FK):
--   ADMIN_ID → 관리자(ADMIN).ADMIN_ID   [FK_SH_ADMIN]
--   DISPATCH_ID → 발송(DISPATCH).DISPATCH_ID   [FK_SH_DISPATCH]
--   DELIVERY_PROBLEM_ID → 배송문제(DELIVERY_PROBLEM).DELIVERY_PROBLEM_ID   [FK_SH_PROBLEM]
--   SHIPMENT_ID → 배송(SHIPMENT).SHIPMENT_ID   [FK_SH_SHIPMENT]
--   NOTIFICATION_ID → 알림발송(NOTIFICATION).NOTIFICATION_ID   [FKX_SH_NOTI]
-- 칸 설명은 각 칸 COMMENT (이름 · 왜 있는지), 규칙은 CHECK·UNIQUE·FK와 아래 트리거. 원본: mmd/배송.mmd
-- ============================================================================
SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs;
SET FOREIGN_KEY_CHECKS = 0;
SET SESSION sql_mode = CONCAT(@@SESSION.sql_mode, ',PIPES_AS_CONCAT');

DROP TABLE IF EXISTS `SHIPMENT_HISTORY`;
CREATE TABLE `SHIPMENT_HISTORY` (
  `SHIPMENT_HISTORY_ID` bigint NOT NULL COMMENT '배송이력ID · 배송에 일어난 일 한 건 (상태 변화·택배 추적·문제 처리)',
  `SHIPMENT_ID` bigint NOT NULL COMMENT '배송ID · 어느 주문의 배송인지',
  `DISPATCH_ID` bigint DEFAULT NULL COMMENT '발송ID · 어느 상자에 관한 일인지',
  `DELIVERY_PROBLEM_ID` bigint DEFAULT NULL COMMENT '배송문제ID · 어떤 배송 문제를 처리한 기록인지',
  `NOTIFICATION_ID` bigint DEFAULT NULL COMMENT '알림발송ID · 고객에게 문자를 보냈다면 그 알림',
  `SOURCE` varchar(20) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '어디서온기록 · 택배사 조회로 자동으로 온 것인지, 택배사 담당자 말을 적은 것인지, 관리자가 한 일인지',
  `ACTION_TYPE` varchar(30) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '한일 · 상태 변경·원인 확인·문자 발송 같은 한 일',
  `OLD_STATUS` varchar(20) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '바뀌기전상태 · 바뀌기 전 상태',
  `NEW_STATUS` varchar(20) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '바뀐후상태 · 바뀐 뒤 상태',
  `CARRIER_STEP` varchar(50) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '택배단계 · 택배사가 알려 준 단계 (집화·배송출발 등)',
  `CARRIER_LOCATION` varchar(100) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '택배위치 · 택배사가 알려 준 지금 위치 (고객 안내용)',
  `CARRIER_EVENT_ID` varchar(100) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '택배사이벤트번호 · 택배사가 알려 준 소식(배송 단계·예외)의 고유 번호',
  `COURIER_NAME` varchar(50) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '기사이름 · 배달 기사 이름 (고객 안내용)',
  `COURIER_PHONE` varchar(20) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '기사연락처 · 배달 기사 연락처 (배송 끝나고 90일 뒤 지움)',
  `VEHICLE_NO` varchar(20) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '차량번호 · 택배 차량·퀵 오토바이 번호',
  `CONTENT` varchar(500) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '내용 · 무슨 일이었는지 적은 글',
  `ATTACHMENT_PATH` varchar(500) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '첨부파일 · 파손 사진 같은 증거 파일',
  `ADMIN_ID` varchar(50) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '처리관리자ID · 관리자가 한 일이면 그 관리자',
  `OCCURRED_AT` datetime NOT NULL COMMENT '일어난일시 · 그 일이 일어난 때',
  `CREATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '만든사람 · 이 행을 누가 만들었는지 (문제가 생기면 따라가 보려고)',
  `CREATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '만든일시 · 이 행을 언제 만들었는지',
  PRIMARY KEY (`SHIPMENT_HISTORY_ID`),
  UNIQUE KEY `UQ_SH_TRACK` (((case when (`SOURCE` = _utf8mb4'택배사조회') then `DISPATCH_ID` end)),((case when (`SOURCE` = _utf8mb4'택배사조회') then `OCCURRED_AT` end)),((case when (`SOURCE` = _utf8mb4'택배사조회') then `CARRIER_STEP` end))),
  UNIQUE KEY `UQ_SH_EVENT` (((case when (`CARRIER_EVENT_ID` is not null) then `DISPATCH_ID` end)),`CARRIER_EVENT_ID`),
  KEY `FK_SH_SHIPMENT` (`SHIPMENT_ID`),
  KEY `FK_SH_PROBLEM` (`DELIVERY_PROBLEM_ID`),
  KEY `FK_SH_DISPATCH` (`DISPATCH_ID`),
  KEY `FK_SH_ADMIN` (`ADMIN_ID`),
  KEY `FKX_SH_NOTI` (`NOTIFICATION_ID`),
  CONSTRAINT `FK_SH_ADMIN` FOREIGN KEY (`ADMIN_ID`) REFERENCES `ADMIN` (`ADMIN_ID`),
  CONSTRAINT `FK_SH_DISPATCH` FOREIGN KEY (`DISPATCH_ID`) REFERENCES `DISPATCH` (`DISPATCH_ID`),
  CONSTRAINT `FK_SH_PROBLEM` FOREIGN KEY (`DELIVERY_PROBLEM_ID`) REFERENCES `DELIVERY_PROBLEM` (`DELIVERY_PROBLEM_ID`),
  CONSTRAINT `FK_SH_SHIPMENT` FOREIGN KEY (`SHIPMENT_ID`) REFERENCES `SHIPMENT` (`SHIPMENT_ID`),
  CONSTRAINT `FKX_SH_NOTI` FOREIGN KEY (`NOTIFICATION_ID`) REFERENCES `NOTIFICATION` (`NOTIFICATION_ID`),
  CONSTRAINT `CK_SH_ACTION` CHECK (((`ACTION_TYPE` is null) or (`ACTION_TYPE` in (_utf8mb4'상태변경',_utf8mb4'원인확인',_utf8mb4'증빙등록',_utf8mb4'SMS발송',_utf8mb4'전화',_utf8mb4'지연알림',_utf8mb4'택배사문의',_utf8mb4'주소변경',_utf8mb4'수령장소변경',_utf8mb4'재배송일정등록',_utf8mb4'기사재배정',_utf8mb4'송장재발급',_utf8mb4'보류',_utf8mb4'재개',_utf8mb4'재발송',_utf8mb4'회수',_utf8mb4'환불',_utf8mb4'보상청구')))),
  CONSTRAINT `CK_SH_ADMIN` CHECK (((`SOURCE` <> _utf8mb4'관리자') or (`ADMIN_ID` is not null))),
  CONSTRAINT `CK_SH_CARRIER` CHECK (((`SOURCE` <> _utf8mb4'택배사조회') or (`CARRIER_STEP` is not null))),
  CONSTRAINT `CK_SH_COURIER` CHECK ((((`COURIER_NAME` is null) and (`COURIER_PHONE` is null) and (`VEHICLE_NO` is null)) or (`SOURCE` in (_utf8mb4'택배사조회',_utf8mb4'택배사')))),
  CONSTRAINT `CK_SH_COURIER_PHONE` CHECK (((`COURIER_PHONE` is null) or (`COURIER_PHONE` = _utf8mb4'(파기)') or regexp_like(`COURIER_PHONE`,_utf8mb4'^[0-9-]+$'))),
  CONSTRAINT `CK_SH_PROBLEM` CHECK ((((`DELIVERY_PROBLEM_ID` is null) and (`ACTION_TYPE` is null)) or ((`DELIVERY_PROBLEM_ID` is not null) and (`ACTION_TYPE` is not null)))),
  CONSTRAINT `CK_SH_SOURCE` CHECK ((`SOURCE` in (_utf8mb4'택배사조회',_utf8mb4'택배사',_utf8mb4'관리자',_utf8mb4'고객',_utf8mb4'시스템'))),
  CONSTRAINT `CK_SH_STATUS` CHECK (((ifnull(`OLD_STATUS`,_utf8mb4'배송준비중') in (_utf8mb4'배송준비중',_utf8mb4'배송보류',_utf8mb4'배송대기',_utf8mb4'배송중',_utf8mb4'배송완료',_utf8mb4'배송실패',_utf8mb4'배송취소',_utf8mb4'접수',_utf8mb4'처리중',_utf8mb4'보류',_utf8mb4'해결',_utf8mb4'취소')) and (ifnull(`NEW_STATUS`,_utf8mb4'배송준비중') in (_utf8mb4'배송준비중',_utf8mb4'배송보류',_utf8mb4'배송대기',_utf8mb4'배송중',_utf8mb4'배송완료',_utf8mb4'배송실패',_utf8mb4'배송취소',_utf8mb4'접수',_utf8mb4'처리중',_utf8mb4'보류',_utf8mb4'해결',_utf8mb4'취소'))))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_as_cs COMMENT='배송이력';

-- 트리거 3개
DELIMITER //
DROP TRIGGER IF EXISTS `TRG_SH_GUARD_I`//
CREATE TRIGGER `TRG_SH_GUARD_I` BEFORE INSERT ON `SHIPMENT_HISTORY` FOR EACH ROW main: BEGIN
    DECLARE v_ship DECIMAL(20,4);
    DECLARE v_trk VARCHAR(30);
    
    
    IF 0 AND (IFNULL(@g_courier_purge_on, 0) = 1) THEN
        IF IFNULL(NEW.CONTENT, '-') <> IFNULL(NULL, '-') OR NEW.OCCURRED_AT <> NULL OR NEW.SOURCE <> NULL OR IFNULL(NEW.DISPATCH_ID, -1) <> IFNULL(NULL, -1)
           OR IFNULL(NEW.CARRIER_STEP, '-') <> IFNULL(NULL, '-') OR IFNULL(NEW.CARRIER_LOCATION, '-') <> IFNULL(NULL, '-') OR IFNULL(NEW.VEHICLE_NO, '-') <> IFNULL(NULL, '-') THEN
            SET @err_msg = IFNULL(SUBSTRING('-20111 ' || ('TRG_SH_GUARD 기록 수정 금지: 파기 절차는 기사 이름·연락처만 덮음'), 1, 128), '-20111 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
        LEAVE main;
    END IF;
    IF 0 OR 0 THEN
        SET @err_msg = IFNULL(SUBSTRING('-20111 ' || ('TRG_SH_GUARD 기록 수정 금지: 배송이력은 고치거나 지우지 않음'), 1, 128), '-20111 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    IF NEW.DISPATCH_ID IS NOT NULL THEN
        SELECT SHIPMENT_ID, TRACKING_NO INTO v_ship, v_trk FROM DISPATCH WHERE DISPATCH_ID = NEW.DISPATCH_ID;
        IF v_ship <> NEW.SHIPMENT_ID THEN
            SET @err_msg = IFNULL(SUBSTRING('-20112 ' || ('TRG_SH_GUARD 배송 불일치: 발송과 배송ID가 다름'), 1, 128), '-20112 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
        IF NEW.SOURCE = '택배사조회' AND v_trk IS NULL THEN
            SET @err_msg = IFNULL(SUBSTRING('-20125 ' || ('TRG_SH_GUARD 운송장 없는 추적: 운송장이 없는 상자(방문수령·발송 전)에는 택배사 추적 기록이 없음'), 1, 128), '-20125 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
    ELSEIF NEW.SOURCE = '택배사조회' THEN
        SET @err_msg = IFNULL(SUBSTRING('-20125 ' || ('TRG_SH_GUARD 운송장 없는 추적: 택배사 추적은 상자(발송ID)가 있어야 함'), 1, 128), '-20125 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    IF NEW.DELIVERY_PROBLEM_ID IS NOT NULL THEN
        SELECT D.SHIPMENT_ID INTO v_ship FROM DELIVERY_PROBLEM P JOIN DISPATCH D ON D.DISPATCH_ID = P.DISPATCH_ID WHERE P.DELIVERY_PROBLEM_ID = NEW.DELIVERY_PROBLEM_ID;
        IF v_ship <> NEW.SHIPMENT_ID THEN
            SET @err_msg = IFNULL(SUBSTRING('-20115 ' || ('TRG_SH_GUARD 문제 배송 불일치: 다른 주문 배송의 배송문제'), 1, 128), '-20115 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
    END IF;
    IF (IFNULL(@delivery_load, 0) = 0) AND NEW.OCCURRED_AT > NOW() + INTERVAL 10 MINUTE THEN
        SET @err_msg = IFNULL(SUBSTRING('-20130 ' || ('TRG_SH_GUARD 미래 시각: 발생일시는 지금 이후일 수 없음'), 1, 128), '-20130 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    IF NEW.ADMIN_ID IS NOT NULL AND (IFNULL(@delivery_load, 0) = 0) AND NOT FN_ADMIN_ACTIVE(NEW.ADMIN_ID) THEN
        SET @err_msg = IFNULL(SUBSTRING('-20120 ' || ('TRG_SH_GUARD 재직 관리자 아님: 퇴사·휴직·잠금 관리자 이름으로 기록할 수 없음'), 1, 128), '-20120 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;

END//

DROP TRIGGER IF EXISTS `TRG_SH_GUARD_U`//
CREATE TRIGGER `TRG_SH_GUARD_U` BEFORE UPDATE ON `SHIPMENT_HISTORY` FOR EACH ROW main: BEGIN
    DECLARE v_ship DECIMAL(20,4);
    DECLARE v_trk VARCHAR(30);
    
    
    IF 1 AND (IFNULL(@g_courier_purge_on, 0) = 1) THEN
        IF IFNULL(NEW.CONTENT, '-') <> IFNULL(OLD.CONTENT, '-') OR NEW.OCCURRED_AT <> OLD.OCCURRED_AT OR NEW.SOURCE <> OLD.SOURCE OR IFNULL(NEW.DISPATCH_ID, -1) <> IFNULL(OLD.DISPATCH_ID, -1)
           OR IFNULL(NEW.CARRIER_STEP, '-') <> IFNULL(OLD.CARRIER_STEP, '-') OR IFNULL(NEW.CARRIER_LOCATION, '-') <> IFNULL(OLD.CARRIER_LOCATION, '-') OR IFNULL(NEW.VEHICLE_NO, '-') <> IFNULL(OLD.VEHICLE_NO, '-') THEN
            SET @err_msg = IFNULL(SUBSTRING('-20111 ' || ('TRG_SH_GUARD 기록 수정 금지: 파기 절차는 기사 이름·연락처만 덮음'), 1, 128), '-20111 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
        LEAVE main;
    END IF;
    IF 1 OR 0 THEN
        SET @err_msg = IFNULL(SUBSTRING('-20111 ' || ('TRG_SH_GUARD 기록 수정 금지: 배송이력은 고치거나 지우지 않음'), 1, 128), '-20111 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    IF NEW.DISPATCH_ID IS NOT NULL THEN
        SELECT SHIPMENT_ID, TRACKING_NO INTO v_ship, v_trk FROM DISPATCH WHERE DISPATCH_ID = NEW.DISPATCH_ID;
        IF v_ship <> NEW.SHIPMENT_ID THEN
            SET @err_msg = IFNULL(SUBSTRING('-20112 ' || ('TRG_SH_GUARD 배송 불일치: 발송과 배송ID가 다름'), 1, 128), '-20112 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
        IF NEW.SOURCE = '택배사조회' AND v_trk IS NULL THEN
            SET @err_msg = IFNULL(SUBSTRING('-20125 ' || ('TRG_SH_GUARD 운송장 없는 추적: 운송장이 없는 상자(방문수령·발송 전)에는 택배사 추적 기록이 없음'), 1, 128), '-20125 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
    ELSEIF NEW.SOURCE = '택배사조회' THEN
        SET @err_msg = IFNULL(SUBSTRING('-20125 ' || ('TRG_SH_GUARD 운송장 없는 추적: 택배사 추적은 상자(발송ID)가 있어야 함'), 1, 128), '-20125 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    IF NEW.DELIVERY_PROBLEM_ID IS NOT NULL THEN
        SELECT D.SHIPMENT_ID INTO v_ship FROM DELIVERY_PROBLEM P JOIN DISPATCH D ON D.DISPATCH_ID = P.DISPATCH_ID WHERE P.DELIVERY_PROBLEM_ID = NEW.DELIVERY_PROBLEM_ID;
        IF v_ship <> NEW.SHIPMENT_ID THEN
            SET @err_msg = IFNULL(SUBSTRING('-20115 ' || ('TRG_SH_GUARD 문제 배송 불일치: 다른 주문 배송의 배송문제'), 1, 128), '-20115 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
    END IF;
    IF (IFNULL(@delivery_load, 0) = 0) AND NEW.OCCURRED_AT > NOW() + INTERVAL 10 MINUTE THEN
        SET @err_msg = IFNULL(SUBSTRING('-20130 ' || ('TRG_SH_GUARD 미래 시각: 발생일시는 지금 이후일 수 없음'), 1, 128), '-20130 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    IF NEW.ADMIN_ID IS NOT NULL AND (IFNULL(@delivery_load, 0) = 0) AND NOT FN_ADMIN_ACTIVE(NEW.ADMIN_ID) THEN
        SET @err_msg = IFNULL(SUBSTRING('-20120 ' || ('TRG_SH_GUARD 재직 관리자 아님: 퇴사·휴직·잠금 관리자 이름으로 기록할 수 없음'), 1, 128), '-20120 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;

END//

DROP TRIGGER IF EXISTS `TRG_SH_GUARD_D`//
CREATE TRIGGER `TRG_SH_GUARD_D` BEFORE DELETE ON `SHIPMENT_HISTORY` FOR EACH ROW main: BEGIN
    DECLARE v_ship DECIMAL(20,4);
    DECLARE v_trk VARCHAR(30);
    
    
    IF 0 AND (IFNULL(@g_courier_purge_on, 0) = 1) THEN
        IF IFNULL(NULL, '-') <> IFNULL(OLD.CONTENT, '-') OR NULL <> OLD.OCCURRED_AT OR NULL <> OLD.SOURCE OR IFNULL(NULL, -1) <> IFNULL(OLD.DISPATCH_ID, -1)
           OR IFNULL(NULL, '-') <> IFNULL(OLD.CARRIER_STEP, '-') OR IFNULL(NULL, '-') <> IFNULL(OLD.CARRIER_LOCATION, '-') OR IFNULL(NULL, '-') <> IFNULL(OLD.VEHICLE_NO, '-') THEN
            SET @err_msg = IFNULL(SUBSTRING('-20111 ' || ('TRG_SH_GUARD 기록 수정 금지: 파기 절차는 기사 이름·연락처만 덮음'), 1, 128), '-20111 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
        LEAVE main;
    END IF;
    IF 0 OR 1 THEN
        SET @err_msg = IFNULL(SUBSTRING('-20111 ' || ('TRG_SH_GUARD 기록 수정 금지: 배송이력은 고치거나 지우지 않음'), 1, 128), '-20111 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    IF NULL IS NOT NULL THEN
        SELECT SHIPMENT_ID, TRACKING_NO INTO v_ship, v_trk FROM DISPATCH WHERE DISPATCH_ID = NULL;
        IF v_ship <> NULL THEN
            SET @err_msg = IFNULL(SUBSTRING('-20112 ' || ('TRG_SH_GUARD 배송 불일치: 발송과 배송ID가 다름'), 1, 128), '-20112 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
        IF NULL = '택배사조회' AND v_trk IS NULL THEN
            SET @err_msg = IFNULL(SUBSTRING('-20125 ' || ('TRG_SH_GUARD 운송장 없는 추적: 운송장이 없는 상자(방문수령·발송 전)에는 택배사 추적 기록이 없음'), 1, 128), '-20125 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
    ELSEIF NULL = '택배사조회' THEN
        SET @err_msg = IFNULL(SUBSTRING('-20125 ' || ('TRG_SH_GUARD 운송장 없는 추적: 택배사 추적은 상자(발송ID)가 있어야 함'), 1, 128), '-20125 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    IF NULL IS NOT NULL THEN
        SELECT D.SHIPMENT_ID INTO v_ship FROM DELIVERY_PROBLEM P JOIN DISPATCH D ON D.DISPATCH_ID = P.DISPATCH_ID WHERE P.DELIVERY_PROBLEM_ID = NULL;
        IF v_ship <> NULL THEN
            SET @err_msg = IFNULL(SUBSTRING('-20115 ' || ('TRG_SH_GUARD 문제 배송 불일치: 다른 주문 배송의 배송문제'), 1, 128), '-20115 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
        END IF;
    END IF;
    IF (IFNULL(@delivery_load, 0) = 0) AND NULL > NOW() + INTERVAL 10 MINUTE THEN
        SET @err_msg = IFNULL(SUBSTRING('-20130 ' || ('TRG_SH_GUARD 미래 시각: 발생일시는 지금 이후일 수 없음'), 1, 128), '-20130 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    IF NULL IS NOT NULL AND (IFNULL(@delivery_load, 0) = 0) AND NOT FN_ADMIN_ACTIVE(NULL) THEN
        SET @err_msg = IFNULL(SUBSTRING('-20120 ' || ('TRG_SH_GUARD 재직 관리자 아님: 퇴사·휴직·잠금 관리자 이름으로 기록할 수 없음'), 1, 128), '-20120 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;

END//

DELIMITER ;
SET FOREIGN_KEY_CHECKS = 1;

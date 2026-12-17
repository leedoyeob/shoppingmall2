-- ============================================================================
-- 쿠폰이력 (COUPON_HISTORY) · 회원 영역
--   쿠폰 한 장에 일어난 일 한 건 (발급·사용·취소 등을 되짚어 보려고)
-- 가리키는 표 (FK):
--   MEMBER_COUPON_ID → 회원보유쿠폰(MEMBER_COUPON).MEMBER_COUPON_ID   [FKM_CHIST_MCOUPON]
--   ADMIN_ID → 관리자(ADMIN).ADMIN_ID   [FKX_CHIST_ADMIN]
--   ORDER_NO → 주문(ORDERS).ORDER_NO   [FKX_CHIST_ORDER]
-- 칸 설명은 각 칸 COMMENT (이름 · 왜 있는지), 규칙은 CHECK·UNIQUE·FK와 아래 트리거. 원본: mmd/회원.mmd
-- ============================================================================
SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs;
SET FOREIGN_KEY_CHECKS = 0;
SET SESSION sql_mode = CONCAT(@@SESSION.sql_mode, ',PIPES_AS_CONCAT');

DROP TABLE IF EXISTS `COUPON_HISTORY`;
CREATE TABLE `COUPON_HISTORY` (
  `COUPON_HISTORY_ID` bigint NOT NULL COMMENT '쿠폰기록ID · 쿠폰 한 장에 일어난 일 한 건 (발급·사용·취소 등을 되짚어 보려고)',
  `MEMBER_COUPON_ID` bigint NOT NULL COMMENT '회원쿠폰ID · 어느 쿠폰 한 장인지',
  `ORDER_NO` varchar(20) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '주문번호 · 주문에 쓰거나 돌려받은 경우 그 주문',
  `HISTORY_TYPE` varchar(20) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '일어난일 · 발급·잡아둠·풀어줌·사용·사용취소·만료·회수',
  `BEFORE_STATUS` varchar(20) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '바뀌기전상태 · 바뀌기 전 쿠폰 상태',
  `AFTER_STATUS` varchar(20) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '바뀐후상태 · 바뀐 뒤 쿠폰 상태',
  `ACTOR_TYPE` varchar(20) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '누가 · 시스템·관리자·회원 중 누가',
  `ADMIN_ID` varchar(50) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '처리관리자ID · 관리자가 했다면 그 관리자',
  `REASON` varchar(500) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '이유 · 회수 같은 관리자 처리 이유',
  `OCCURRED_AT` datetime NOT NULL COMMENT '일어난일시 · 언제',
  `CREATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '만든사람 · 이 행을 누가 만들었는지 (문제가 생기면 따라가 보려고)',
  `CREATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '만든일시 · 이 행을 언제 만들었는지',
  `UPDATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '고친사람 · 이 행을 마지막으로 누가 고쳤는지',
  `UPDATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '고친일시 · 이 행을 마지막으로 언제 고쳤는지',
  PRIMARY KEY (`COUPON_HISTORY_ID`),
  KEY `IX_CHIST_MCOUPON` (`MEMBER_COUPON_ID`,`OCCURRED_AT`),
  KEY `IX_CHIST_ORDER` (`ORDER_NO`),
  KEY `FKX_CHIST_ADMIN` (`ADMIN_ID`),
  CONSTRAINT `FKM_CHIST_MCOUPON` FOREIGN KEY (`MEMBER_COUPON_ID`) REFERENCES `MEMBER_COUPON` (`MEMBER_COUPON_ID`),
  CONSTRAINT `FKX_CHIST_ADMIN` FOREIGN KEY (`ADMIN_ID`) REFERENCES `ADMIN` (`ADMIN_ID`),
  CONSTRAINT `FKX_CHIST_ORDER` FOREIGN KEY (`ORDER_NO`) REFERENCES `ORDERS` (`ORDER_NO`),
  CONSTRAINT `CK_CHIST_ACTOR` CHECK ((((`ACTOR_TYPE` = _utf8mb4'관리자') and (`ADMIN_ID` is not null)) or ((`ACTOR_TYPE` in (_utf8mb4'시스템',_utf8mb4'회원')) and (`ADMIN_ID` is null)))),
  CONSTRAINT `CK_CHIST_VALUES` CHECK (((`HISTORY_TYPE` in (_utf8mb4'발급',_utf8mb4'예약',_utf8mb4'예약해제',_utf8mb4'사용',_utf8mb4'사용취소',_utf8mb4'만료',_utf8mb4'회수')) and (`AFTER_STATUS` in (_utf8mb4'사용가능',_utf8mb4'예약중',_utf8mb4'사용완료',_utf8mb4'만료',_utf8mb4'회수')) and ((`BEFORE_STATUS` is null) or (`BEFORE_STATUS` in (_utf8mb4'사용가능',_utf8mb4'예약중',_utf8mb4'사용완료',_utf8mb4'만료',_utf8mb4'회수'))) and (((`HISTORY_TYPE` = _utf8mb4'발급') and (`BEFORE_STATUS` is null)) or ((`HISTORY_TYPE` <> _utf8mb4'발급') and (`BEFORE_STATUS` is not null)))))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_as_cs COMMENT='쿠폰이력';

-- 트리거 3개
DELIMITER //
DROP TRIGGER IF EXISTS `TRG_CHIST_GUARD_I`//
CREATE TRIGGER `TRG_CHIST_GUARD_I` BEFORE INSERT ON `COUPON_HISTORY` FOR EACH ROW main: BEGIN
    
    
    IF 1 AND (IFNULL(@g_coupon_hist_auto, 0) = 0) THEN
        SET @err_msg = IFNULL(SUBSTRING('-20309 ' || ('TRG_CHIST_GUARD 쿠폰이력은 회원보유쿠폰 상태가 바뀔 때 DB가 자동으로만 넣음 (서비스가 따로 넣으면 이중 기록)'), 1, 128), '-20309 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    IF 0 OR 0 THEN
        SET @err_msg = IFNULL(SUBSTRING('-20310 ' || ('TRG_CHIST_GUARD 쿠폰이력은 고치거나 지우지 않음 (정정은 반대 이벤트로)'), 1, 128), '-20310 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;

END//

DROP TRIGGER IF EXISTS `TRG_CHIST_GUARD_U`//
CREATE TRIGGER `TRG_CHIST_GUARD_U` BEFORE UPDATE ON `COUPON_HISTORY` FOR EACH ROW main: BEGIN
    
    
    IF 0 AND (IFNULL(@g_coupon_hist_auto, 0) = 0) THEN
        SET @err_msg = IFNULL(SUBSTRING('-20309 ' || ('TRG_CHIST_GUARD 쿠폰이력은 회원보유쿠폰 상태가 바뀔 때 DB가 자동으로만 넣음 (서비스가 따로 넣으면 이중 기록)'), 1, 128), '-20309 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    IF 1 OR 0 THEN
        SET @err_msg = IFNULL(SUBSTRING('-20310 ' || ('TRG_CHIST_GUARD 쿠폰이력은 고치거나 지우지 않음 (정정은 반대 이벤트로)'), 1, 128), '-20310 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;

END//

DROP TRIGGER IF EXISTS `TRG_CHIST_GUARD_D`//
CREATE TRIGGER `TRG_CHIST_GUARD_D` BEFORE DELETE ON `COUPON_HISTORY` FOR EACH ROW main: BEGIN
    
    
    IF 0 AND (IFNULL(@g_coupon_hist_auto, 0) = 0) THEN
        SET @err_msg = IFNULL(SUBSTRING('-20309 ' || ('TRG_CHIST_GUARD 쿠폰이력은 회원보유쿠폰 상태가 바뀔 때 DB가 자동으로만 넣음 (서비스가 따로 넣으면 이중 기록)'), 1, 128), '-20309 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;
    IF 0 OR 1 THEN
        SET @err_msg = IFNULL(SUBSTRING('-20310 ' || ('TRG_CHIST_GUARD 쿠폰이력은 고치거나 지우지 않음 (정정은 반대 이벤트로)'), 1, 128), '-20310 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;

END//

DELIMITER ;
SET FOREIGN_KEY_CHECKS = 1;

-- ============================================================================
-- 쿠폰 (COUPON) · 회원 영역
--   쿠폰 종류 하나 (이 틀로 회원에게 쿠폰을 발급)
-- 가리키는 표 (FK):
--   TARGET_GRADE_ID → 회원등급(MEMBER_GRADE).GRADE_ID   [FKM_COUPON_GRADE]
--   TARGET_CATEGORY_ID → 카테고리(CATEGORY).CATEGORY_ID   [FKX_COUPON_CAT]
--   TARGET_PRODUCT_ID → 상품(PRODUCT).PRODUCT_ID   [FKX_COUPON_PRODUCT]
-- 이 표를 가리키는 표:
--   회원보유쿠폰(MEMBER_COUPON).COUPON_ID → COUPON_ID   [FKM_MCOUPON_COUPON]
-- 칸 설명은 각 칸 COMMENT (이름 · 왜 있는지), 규칙은 CHECK·UNIQUE·FK와 아래 트리거. 원본: mmd/회원.mmd
-- ============================================================================
SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs;
SET FOREIGN_KEY_CHECKS = 0;
SET SESSION sql_mode = CONCAT(@@SESSION.sql_mode, ',PIPES_AS_CONCAT');

DROP TABLE IF EXISTS `COUPON`;
CREATE TABLE `COUPON` (
  `COUPON_ID` bigint NOT NULL AUTO_INCREMENT COMMENT '쿠폰ID · 쿠폰 종류 하나 (이 틀로 회원에게 쿠폰을 발급)',
  `COUPON_NAME` varchar(100) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '쿠폰이름 · 화면에 보이는 쿠폰 이름',
  `COUPON_STATUS` varchar(10) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '쿠폰상태 · 준비중·발급중·발급중지·종료',
  `AUTO_ISSUE_YN` char(1) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'N' COMMENT '자동발급여부 · 가입·등급 조건이 되면 시스템이 저절로 주는 쿠폰인지',
  `MANUAL_ISSUE_YN` char(1) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'Y' COMMENT '수동발급여부 · 관리자가 직접 줄 수 있는 쿠폰인지',
  `AUTO_ISSUE_CONDITION` varchar(30) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '자동발급조건 · 가입 축하·등급 정기·이벤트 중 언제 주는지',
  `TARGET_GRADE_ID` bigint DEFAULT NULL COMMENT '대상등급ID · 등급 정기 쿠폰이면 받을 등급',
  `REGULAR_CYCLE` varchar(20) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '정기주기 · 매월 1일인지 승급할 때인지',
  `ISSUE_QTY_PER_TIME` int DEFAULT NULL COMMENT '한번에주는장수 · 정기 쿠폰을 한 번에 몇 장 주는지',
  `TOTAL_ISSUE_LIMIT` int DEFAULT NULL COMMENT '전체발급한도 · 전부 합쳐 최대 몇 장까지 줄지 (비면 제한 없음)',
  `PER_MEMBER_LIMIT` int NOT NULL DEFAULT '1' COMMENT '회원당한도 · 한 회원이 최대 몇 장 받을 수 있는지',
  `ISSUED_COUNT` int NOT NULL DEFAULT '0' COMMENT '발급한수량 · 지금까지 준 장수 (한도에 닿으면 멈추려고 따로 셈)',
  `ISSUE_START_AT` datetime NOT NULL COMMENT '발급시작일시 · 이때부터 줄 수 있음',
  `ISSUE_END_AT` datetime NOT NULL COMMENT '발급끝일시 · 이때까지만 줄 수 있음',
  `TARGET_TYPE` varchar(10) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '적용대상 · 모든 상품인지, 한 카테고리인지, 한 상품인지',
  `TARGET_CATEGORY_ID` bigint DEFAULT NULL COMMENT '대상카테고리ID · 카테고리 쿠폰이면 그 카테고리',
  `TARGET_PRODUCT_ID` bigint DEFAULT NULL COMMENT '대상상품ID · 상품 쿠폰이면 그 상품',
  `STACKABLE_YN` char(1) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '같이쓰기가능여부 · 다른 쿠폰과 한 주문에 같이 쓸 수 있는지',
  `DISCOUNT_TYPE` varchar(10) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '할인방식 · 금액을 깎는지(정액) 비율로 깎는지(정률)',
  `DISCOUNT_VALUE` bigint NOT NULL COMMENT '할인값 · 깎는 금액이나 %',
  `MIN_ORDER_AMOUNT` bigint NOT NULL DEFAULT '0' COMMENT '최소주문금액 · 이 금액 이상 사야 쓸 수 있음',
  `MAX_DISCOUNT_AMOUNT` bigint DEFAULT NULL COMMENT '최대할인금액 · 비율 할인의 상한 (너무 많이 깎이지 않게)',
  `VALIDITY_TYPE` varchar(10) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '유효기간방식 · 정해진 기간에만 쓰는지, 받은 날부터 며칠인지',
  `VALID_FROM` datetime DEFAULT NULL COMMENT '사용시작일시 · 정해진 기간 쿠폰의 첫날',
  `VALID_TO` datetime DEFAULT NULL COMMENT '사용끝일시 · 정해진 기간 쿠폰의 마지막 날',
  `VALID_DAYS_AFTER_ISSUE` int DEFAULT NULL COMMENT '받은후사용일수 · 받은 날부터 며칠 동안 쓸 수 있는지',
  `CREATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '만든사람 · 이 행을 누가 만들었는지 (문제가 생기면 따라가 보려고)',
  `CREATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '만든일시 · 이 행을 언제 만들었는지',
  `UPDATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '고친사람 · 이 행을 마지막으로 누가 고쳤는지',
  `UPDATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '고친일시 · 이 행을 마지막으로 언제 고쳤는지',
  PRIMARY KEY (`COUPON_ID`),
  KEY `FKM_COUPON_GRADE` (`TARGET_GRADE_ID`),
  KEY `FKX_COUPON_CAT` (`TARGET_CATEGORY_ID`),
  KEY `FKX_COUPON_PRODUCT` (`TARGET_PRODUCT_ID`),
  CONSTRAINT `FKM_COUPON_GRADE` FOREIGN KEY (`TARGET_GRADE_ID`) REFERENCES `MEMBER_GRADE` (`GRADE_ID`),
  CONSTRAINT `FKX_COUPON_CAT` FOREIGN KEY (`TARGET_CATEGORY_ID`) REFERENCES `CATEGORY` (`CATEGORY_ID`),
  CONSTRAINT `FKX_COUPON_PRODUCT` FOREIGN KEY (`TARGET_PRODUCT_ID`) REFERENCES `PRODUCT` (`PRODUCT_ID`),
  CONSTRAINT `CK_COUPON_COUNT` CHECK (((`ISSUED_COUNT` >= 0) and ((`TOTAL_ISSUE_LIMIT` is null) or ((`TOTAL_ISSUE_LIMIT` >= 0) and (`ISSUED_COUNT` <= `TOTAL_ISSUE_LIMIT`))) and (`MIN_ORDER_AMOUNT` >= 0) and (`PER_MEMBER_LIMIT` >= 1))),
  CONSTRAINT `CK_COUPON_DISC` CHECK ((((`DISCOUNT_TYPE` = _utf8mb4'정액') and (`DISCOUNT_VALUE` >= 1) and (`MAX_DISCOUNT_AMOUNT` is null)) or ((`DISCOUNT_TYPE` = _utf8mb4'정률') and (`DISCOUNT_VALUE` between 1 and 100) and ((`MAX_DISCOUNT_AMOUNT` is null) or (`MAX_DISCOUNT_AMOUNT` >= 1))))),
  CONSTRAINT `CK_COUPON_ISSUE` CHECK (((`AUTO_ISSUE_YN` in (_utf8mb4'Y',_utf8mb4'N')) and (`MANUAL_ISSUE_YN` in (_utf8mb4'Y',_utf8mb4'N')) and ((`AUTO_ISSUE_YN` = _utf8mb4'Y') or (`MANUAL_ISSUE_YN` = _utf8mb4'Y')) and (((`AUTO_ISSUE_YN` = _utf8mb4'Y') and (`AUTO_ISSUE_CONDITION` in (_utf8mb4'가입축하',_utf8mb4'등급정기',_utf8mb4'이벤트'))) or ((`AUTO_ISSUE_YN` = _utf8mb4'N') and (`AUTO_ISSUE_CONDITION` is null))) and (((ifnull(`AUTO_ISSUE_CONDITION`,_utf8mb4'-') = _utf8mb4'등급정기') and (`TARGET_GRADE_ID` is not null)) or ((ifnull(`AUTO_ISSUE_CONDITION`,_utf8mb4'-') <> _utf8mb4'등급정기') and (`TARGET_GRADE_ID` is null))))),
  CONSTRAINT `CK_COUPON_ISSUE_AT` CHECK (((`ISSUE_START_AT` < `ISSUE_END_AT`) and (`STACKABLE_YN` in (_utf8mb4'Y',_utf8mb4'N')))),
  CONSTRAINT `CK_COUPON_PERIOD` CHECK ((((`VALIDITY_TYPE` = _utf8mb4'고정기간') and (`VALID_FROM` is not null) and (`VALID_TO` is not null) and (`VALID_FROM` < `VALID_TO`) and (`VALID_DAYS_AFTER_ISSUE` is null)) or ((`VALIDITY_TYPE` = _utf8mb4'발급후일수') and (`VALID_DAYS_AFTER_ISSUE` >= 1) and (`VALID_FROM` is null) and (`VALID_TO` is null)))),
  CONSTRAINT `CK_COUPON_STATUS` CHECK ((`COUPON_STATUS` in (_utf8mb4'준비중',_utf8mb4'발급중',_utf8mb4'발급중지',_utf8mb4'종료'))),
  CONSTRAINT `CK_COUPON_TARGET` CHECK ((((`TARGET_TYPE` = _utf8mb4'전체') and (`TARGET_CATEGORY_ID` is null) and (`TARGET_PRODUCT_ID` is null)) or ((`TARGET_TYPE` = _utf8mb4'카테고리') and (`TARGET_CATEGORY_ID` is not null) and (`TARGET_PRODUCT_ID` is null)) or ((`TARGET_TYPE` = _utf8mb4'상품') and (`TARGET_PRODUCT_ID` is not null) and (`TARGET_CATEGORY_ID` is null))))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_as_cs COMMENT='쿠폰';

-- 트리거 1개
DELIMITER //
DROP TRIGGER IF EXISTS `TRG_COUPON_FREEZE`//
CREATE TRIGGER `TRG_COUPON_FREEZE` BEFORE UPDATE ON `COUPON` FOR EACH ROW main: BEGIN
    
    IF (NOT (NEW.DISCOUNT_TYPE <=> OLD.DISCOUNT_TYPE) OR NOT (NEW.DISCOUNT_VALUE <=> OLD.DISCOUNT_VALUE) OR NOT (NEW.MIN_ORDER_AMOUNT <=> OLD.MIN_ORDER_AMOUNT) OR NOT (NEW.MAX_DISCOUNT_AMOUNT <=> OLD.MAX_DISCOUNT_AMOUNT) OR NOT (NEW.TARGET_TYPE <=> OLD.TARGET_TYPE) OR NOT (NEW.TARGET_CATEGORY_ID <=> OLD.TARGET_CATEGORY_ID) OR NOT (NEW.TARGET_PRODUCT_ID <=> OLD.TARGET_PRODUCT_ID) OR NOT (NEW.STACKABLE_YN <=> OLD.STACKABLE_YN) OR NOT (NEW.VALIDITY_TYPE <=> OLD.VALIDITY_TYPE) OR NOT (NEW.VALID_FROM <=> OLD.VALID_FROM) OR NOT (NEW.VALID_TO <=> OLD.VALID_TO) OR NOT (NEW.VALID_DAYS_AFTER_ISSUE <=> OLD.VALID_DAYS_AFTER_ISSUE)) THEN

    IF OLD.ISSUED_COUNT > 0 AND ((NOT (OLD.DISCOUNT_TYPE <=> NEW.DISCOUNT_TYPE)) OR (NOT (OLD.DISCOUNT_VALUE <=> NEW.DISCOUNT_VALUE))
       OR (NOT (OLD.MIN_ORDER_AMOUNT <=> NEW.MIN_ORDER_AMOUNT)) OR (NOT (OLD.MAX_DISCOUNT_AMOUNT <=> NEW.MAX_DISCOUNT_AMOUNT))
       OR (NOT (OLD.TARGET_TYPE <=> NEW.TARGET_TYPE)) OR (NOT (OLD.TARGET_CATEGORY_ID <=> NEW.TARGET_CATEGORY_ID)) OR (NOT (OLD.TARGET_PRODUCT_ID <=> NEW.TARGET_PRODUCT_ID))
       OR (NOT (OLD.STACKABLE_YN <=> NEW.STACKABLE_YN)) OR (NOT (OLD.VALIDITY_TYPE <=> NEW.VALIDITY_TYPE))
       OR (NOT (DATE_FORMAT(OLD.VALID_FROM, '%Y%m%d%H%i%s') <=> DATE_FORMAT(NEW.VALID_FROM, '%Y%m%d%H%i%s')))
       OR (NOT (DATE_FORMAT(OLD.VALID_TO, '%Y%m%d%H%i%s') <=> DATE_FORMAT(NEW.VALID_TO, '%Y%m%d%H%i%s')))
       OR (NOT (OLD.VALID_DAYS_AFTER_ISSUE <=> NEW.VALID_DAYS_AFTER_ISSUE))) THEN
        SET @err_msg = IFNULL(SUBSTRING('-20307 ' || ('TRG_COUPON_FREEZE 발급이 시작된 쿠폰의 핵심 정책은 못 바꿈 (새 쿠폰ID로 만들기). 쿠폰명·상태는 수정 가능'), 1, 128), '-20307 (메시지에 빈 값이 섞임)'); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @err_msg;
    END IF;

    END IF;
END//

DELIMITER ;
SET FOREIGN_KEY_CHECKS = 1;

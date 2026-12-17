SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs;
-- MySQL 트리거. 규칙 위반은 SIGNAL, 메시지 맨 앞에 오류 번호(-20xxx)와 규칙 이름
-- 이관 모드: 세션 변수 @load_mode = 1 (기존 데이터를 옮길 때만 규칙 건너뜀)
DELIMITER //

-- ── 상품: 카테고리
-- 카테고리코드는 URL이라 한 번 정하면 못 바꿈 (-20418). 이름은 바꿔도 됨
CREATE TRIGGER TRG_CATEGORY_CODE_LOCK BEFORE UPDATE ON CATEGORY
FOR EACH ROW
BEGIN
    IF IFNULL(@load_mode, 0) = 0 AND NOT (NEW.CATEGORY_CODE <=> OLD.CATEGORY_CODE) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = '-20418 TRG_CATEGORY_CODE_LOCK 카테고리코드는 주소(URL)라 바꾸지 않음 (이름만 바꾸거나, 새 카테고리를 만들고 이 카테고리는 사용여부 N)';
    END IF;
END//

-- 카테고리는 지우지 않고 사용여부 N (-20419): 예전 주소·통계가 그 코드를 가리킴
CREATE TRIGGER TRG_CATEGORY_NO_DELETE BEFORE DELETE ON CATEGORY
FOR EACH ROW
BEGIN
    IF IFNULL(@load_mode, 0) = 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = '-20419 TRG_CATEGORY_NO_DELETE 카테고리는 지우지 않음 (사용여부 N으로 숨김)';
    END IF;
END//

DELIMITER ;

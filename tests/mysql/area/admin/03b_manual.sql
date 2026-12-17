SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs;
-- 손으로 쓴 트리거·프로시저 (여러 행을 함께 보는 규칙은 행 단위 트리거에서 같은 표를 다시 읽어 검사, 상태는 세션 변수로)
--   sql/mysql/03_auto.sql 다음에 실행되어 같은 이름이 있으면 이 파일 것이 남음
SET SESSION sql_mode = CONCAT(@@SESSION.sql_mode, ',PIPES_AS_CONCAT');
DELIMITER //

DELIMITER ;


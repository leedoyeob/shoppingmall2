-- 구조 변경 전용 계정 (보안 기준서 10.1). 늘 잠겨 있고 deploy/migrate.sh가 도는 동안만 풀림.
-- 처음부터 만들어 두는 이유: migrate.sh로 바꾼 트리거는 이 계정 이름으로 만들어짐 → 백업을 새 서버에 되살려도 계정이 있어야 트리거가 돎
CREATE USER IF NOT EXISTS 'migrator'@'localhost' ACCOUNT LOCK;
GRANT SELECT, INSERT, UPDATE, DELETE, CREATE, ALTER, DROP, INDEX, REFERENCES, TRIGGER, CREATE VIEW, SHOW VIEW, CREATE ROUTINE, ALTER ROUTINE, EXECUTE, EVENT, LOCK TABLES ON `shop`.* TO 'migrator'@'localhost';

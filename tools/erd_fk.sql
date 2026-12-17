-- ERD 뷰어용 실제 FK 목록 (tools/erd_fk.tsv): 이름 TAB 표 TAB 칸들 TAB 참조 표 TAB 참조 칸들
-- 빌드한 shop DB에서 (bash tools/mysql_build.sh 뒤):
--   docker exec -i mysql84 mysql -uroot -proot -N -r shop < tools/erd_fk.sql > tools/erd_fk.tsv
SELECT CONCAT(k.CONSTRAINT_NAME, CHAR(9), k.TABLE_NAME, CHAR(9),
              GROUP_CONCAT(k.COLUMN_NAME ORDER BY k.ORDINAL_POSITION SEPARATOR ','), CHAR(9),
              MAX(k.REFERENCED_TABLE_NAME), CHAR(9),
              GROUP_CONCAT(k.REFERENCED_COLUMN_NAME ORDER BY k.ORDINAL_POSITION SEPARATOR ','))
  FROM information_schema.KEY_COLUMN_USAGE k
 WHERE k.TABLE_SCHEMA = DATABASE() AND k.REFERENCED_TABLE_NAME IS NOT NULL
 GROUP BY k.TABLE_NAME, k.CONSTRAINT_NAME
 ORDER BY k.TABLE_NAME, k.CONSTRAINT_NAME;

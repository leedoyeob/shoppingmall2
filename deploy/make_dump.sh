#!/bin/bash
# (내 PC) 배포용 DB 파일 다시 만들기: 설계를 바꿨거나 샘플 데이터를 바꿨을 때
#   결과: deploy/initdb/shop.sql.gz (스키마·트리거·프로시저·이벤트·샘플 데이터·상품 250개)
#         deploy/initdb/zz_demo_history.sql.gz (통계용 90일 이력, 넣는 날 기준이라 덤프와 따로 만듦)
#   시험용 DB shop은 건드리지 않고, 따로 shopdemo를 새로 만들어서 뜸
set -e
cd "$(dirname "$0")/.."
DB=shopdemo bash tests/mysql/run.sh > out/make_dump_run.log 2>&1 || { echo "DB 만들기 실패: out/make_dump_run.log"; exit 1; }
tail -3 out/make_dump_run.log
DB=shopdemo bash tools/load_catalog.sh
mkdir -p deploy/initdb
# 이 덤프에는 sql/migrations/ 내용이 이미 들어 있음 → 적용한 것으로 적어 둠 (deploy/migrate.sh가 다시 안 하게). 덤프에만 있는 표라 뜬 뒤 지움
{ echo "DROP TABLE IF EXISTS SCHEMA_MIGRATION; CREATE TABLE SCHEMA_MIGRATION (VERSION VARCHAR(100) NOT NULL PRIMARY KEY, APPLIED_AT DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP) COMMENT '적용한 DB 변경 파일 (deploy/migrate.sh)';"
  for f in sql/migrations/*.sql; do echo "INSERT INTO SCHEMA_MIGRATION (VERSION) VALUES ('$(basename "$f" .sql)');"; done; } | docker exec -i mysql84 mysql -uroot -proot --default-character-set=utf8mb4 shopdemo 2>/dev/null
docker exec mysql84 sh -c 'mysqldump -uroot -proot --single-transaction --routines --triggers --events --set-gtid-purged=OFF --default-character-set=utf8mb4 shopdemo 2>/dev/null' | gzip -9 > deploy/initdb/shop.sql.gz
docker exec mysql84 mysql -uroot -proot -e 'DROP TABLE shopdemo.SCHEMA_MIGRATION' 2>/dev/null
node tools/demo/history.mjs
ls -l deploy/initdb/

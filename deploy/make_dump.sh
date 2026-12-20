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
docker exec mysql84 sh -c 'mysqldump -uroot -proot --single-transaction --routines --triggers --events --set-gtid-purged=OFF --default-character-set=utf8mb4 shopdemo 2>/dev/null' | gzip -9 > deploy/initdb/shop.sql.gz
node tools/demo/history.mjs
ls -l deploy/initdb/

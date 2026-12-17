#!/bin/bash
# (내 PC에서) 서버에 넣을 DB 파일 만들기: DB를 처음 상태로 → 프로그램을 한 번 켜서 데모 비밀번호(bcrypt) 넣기 → 덤프
#   결과: deploy/initdb/shopweb.sql.gz (스키마·트리거·프로시저·이벤트·샘플 데이터)
set -e
cd "$(dirname "$0")/.."
bash web/db/setup.sh
bash web/run.sh
docker exec mysql84 sh -c 'mysqldump -uroot -proot --single-transaction --routines --triggers --events --set-gtid-purged=OFF --default-character-set=utf8mb4 shopweb 2>/dev/null' | gzip -9 > deploy/initdb/shopweb.sql.gz
ls -l deploy/initdb/shopweb.sql.gz

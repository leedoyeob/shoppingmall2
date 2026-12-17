#!/bin/bash
# 운영처럼 보이는 상품 250개(tests/mysql/catalog.sql)를 DB에 넣음. 이미 들어 있으면 건너뜀
#   SQL·그림 다시 만들기: node tools/catalog/gen.mjs   (DB를 새로 만든 뒤: bash tests/mysql/run.sh → bash tools/load_catalog.sh)
cd "$(dirname "$0")/.."
C=${C:-mysql84}; DB=${DB:-shop}; mkdir -p out
my() { docker exec -i $C mysql -uroot -proot --default-character-set=utf8mb4 --init-command="SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs" -N $DB 2>&1 | grep -v "Using a password"; }
if [ "$(echo "SELECT COUNT(*) FROM PRODUCT WHERE PRODUCT_ID = 1001;" | my)" != "0" ]; then echo "[catalog] 이미 들어 있음 (상품 1001~)"; exit 0; fi
[ -f tests/mysql/catalog.sql ] || node tools/catalog/gen.mjs
my < tests/mysql/catalog.sql > out/catalog.log
printf "[catalog] 오류 %s\n" "$(grep -c '^ERROR' out/catalog.log)"; grep '^ERROR' out/catalog.log | head -5 | cut -c1-240
echo "SELECT CONCAT('상품 ', COUNT(*), ' · 판매중 ', SUM(PRODUCT_STATUS = '판매중'), ' · 품절 ', SUM(PRODUCT_STATUS = '품절')) FROM PRODUCT WHERE PRODUCT_ID > 1000;
      SELECT CONCAT('옵션 ', COUNT(*)) FROM PRODUCT_OPTION WHERE PRODUCT_ID > 1000;
      SELECT CONCAT('사진 ', COUNT(*)) FROM PRODUCT_IMAGE WHERE PRODUCT_ID > 1000;" | my | sed 's/^/[catalog] /'

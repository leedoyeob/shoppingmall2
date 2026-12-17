#!/bin/bash
# 웹 쇼핑몰용 DB shopweb 만들기 (시험용 shop DB와 따로)
#   스키마(tools/mysql_build.sh) → 통합 시험 샘플 데이터 6묶음 → 웹 번호표(seed.sql) → 상품(catalog.sql) → 쿠폰·적립금(benefits.sql) → 약관·번호표·가입축하 쿠폰(features.sql)
#   비밀번호는 쇼핑몰 프로그램이 처음 켜질 때 넣음 (shop.demo-seed=true, 아래 README 참고)
# 사용법: bash web/db/setup.sh   (다시 실행하면 처음 상태로 돌아감)
cd "$(dirname "$0")/../.."
C=${C:-mysql84}; DB=shopweb
DB=$DB bash tools/mysql_build.sh | sed 's/^/[스키마] /'
my() { docker exec -i $C mysql -uroot -proot --default-character-set=utf8mb4 --init-command="SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs" --force -N $DB 2>&1 | grep -v "Using a password"; }
for f in admin_sample notify_codes delivery_codes master link_sample flow; do
  printf "[데이터] %-14s 오류 %s\n" $f "$(my < tests/mysql/$f.sql | grep -c '^ERROR')"
done
printf "[웹 준비] 오류 %s\n" "$(my < web/db/seed.sql | grep -c '^ERROR')"
my < web/db/catalog.sql > out/web_catalog.log; printf "[상품 카탈로그] 오류 %s\n" "$(grep -c '^ERROR' out/web_catalog.log)"; grep '^ERROR' out/web_catalog.log | head -3
my < web/db/benefits.sql > out/web_benefits.log; printf "[쿠폰·적립금] 오류 %s\n" "$(grep -c '^ERROR' out/web_benefits.log)"; grep '^ERROR' out/web_benefits.log | head -3
my < web/db/features.sql > out/web_features.log; printf "[회원·운영 기능] 오류 %s\n" "$(grep -c '^ERROR' out/web_features.log)"; grep '^ERROR' out/web_features.log | head -3

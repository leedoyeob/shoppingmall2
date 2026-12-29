#!/bin/bash
# MySQL 통합 시험: 스키마 → 기준·샘플 데이터 → 통계 새로 고침 → 매일 점검 → 잘못된 입력
#   데이터 tests/mysql/{admin_sample,notify_codes,delivery_codes,master,link_sample,flow}.sql · 점검 checks.sql · 시험 사례 negative_cases.sql
#   재고 통계 stock_stats.sql (맨 끝, 재고를 바꿈)
# 사용법: bash tests/mysql/run.sh   (단계마다 오류 수, 자세한 것은 out/)
#   다른 DB: DB=shop2 bash tests/mysql/run.sh
#   다른 날에 돌린 것처럼 (샘플·시험이 날짜가 지나도 맞는지, 2026-12-21): FAKE_NOW='2027-06-01 10:00:00' DB=shopdate bash tests/mysql/run.sh
#     → 데이터·점검·시험 파일마다 SET timestamp 로 NOW()·CURDATE()를 그 시각으로 (스키마 만들기는 그대로)
cd "$(dirname "$0")/../.."
C=${C:-mysql84}; DB=${DB:-shop}
bash tools/mysql_build.sh | sed 's/^/[스키마] /'
my() { { [ -n "$FAKE_NOW" ] && echo "SET timestamp = UNIX_TIMESTAMP('$FAKE_NOW');"; cat; } | docker exec -i $C mysql -uroot -proot --default-character-set=utf8mb4 --init-command="SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs" --force -N $DB 2>&1 | grep -v "Using a password"; }
for f in admin_sample notify_codes delivery_codes master link_sample flow; do
  my < tests/mysql/$f.sql > out/data_$f.log
  printf "[%s] 데이터 %-14s 오류 %s\n" "$( [ $(grep -c '^ERROR' out/data_$f.log) -eq 0 ] && echo 'OK  ' || echo 'FAIL')" "$f" "$(grep -c '^ERROR' out/data_$f.log)"
  grep '^ERROR' out/data_$f.log | head -5 | cut -c1-220 | sed 's/^/       /'
done
echo "CALL PR_REFRESH_STATS('시험');" | my > out/refresh.log; printf "[통계] 새로 고침 오류 %s\n" "$(grep -c '^ERROR' out/refresh.log)"
my < tests/mysql/checks.sql > out/checks.log; grep -c '^CHK' out/checks.log | sed 's/^/[점검] 점검 쿼리 /'; grep '^ERROR' out/checks.log | head -5 | cut -c1-200; grep -P '^CHK\|[^|]+\|[^|]+\|[1-9]' out/checks.log | cut -c1-200
perl tools/neg_build.pl tests/mysql/negative_cases.sql > tests/mysql/negative.sql 2> out/neg_build.log
my < tests/mysql/negative.sql > out/negative.log; grep -c '^RES' out/negative.log | sed 's/^/[잘못된 입력] 시험 /'; grep -c "|N$" out/negative.log | sed "s/^/[잘못된 입력] 다름 /"; grep "|N$" out/negative.log | cut -c1-200; grep '^ERROR' out/negative.log | head -3 | cut -c1-200
# 재고 통계 (2026-12-29): 맨 끝에 (재고를 바꾸므로 다른 시험 뒤에) 격리·정상전환·폐기를 넣고 새로 고친 MV_DAILY_STOCK 기대값
my < tests/mysql/stock_stats.sql > out/stock_stats.log; grep -c '^CHK' out/stock_stats.log | sed 's/^/[재고 통계] 시험 /'; grep -c "|N$" out/stock_stats.log | sed "s/^/[재고 통계] 다름 /"; grep "|N$" out/stock_stats.log | cut -c1-200; grep '^ERROR' out/stock_stats.log | head -3 | cut -c1-200

#!/bin/bash
# MySQL shop 스키마를 처음부터 만듦 (Docker 컨테이너 mysql84)
#   1) mmd → 01_tables.sql   2) 02_constraints.sql   3) 00_base.sql (시퀀스·공통 함수)
#   4) 트리거·프로시저: 03_triggers.sql → 03_auto.sql → 03b_manual.sql (같은 이름은 뒤의 것이 남음) → 03c_rules.sql (전환 뒤 새 규칙)
#   5) 04_stats_*.sql (통계 요약 표·뷰·새로 고침) → 06_ref_data.sql (기준 데이터)
#   mmd만 원본에서 다시 만들고(01_tables.sql), 나머지 sql/mysql/*.sql은 직접 고치는 원본
# 사용법: bash tools/mysql_build.sh   (오류는 out/mysql_build.log)
cd "$(dirname "$0")/.."
DB=${DB:-shop}; C=${C:-mysql84}; mkdir -p out
[ "$DB" = shop ] && rm -f backend/audit/anchor.txt   # DB를 새로 만들면 예전 봉인 지점은 안 맞음 (com.shop.admin.audit)
perl tools/mmd2mysql.pl mmd/관리통계.mmd mmd/회원.mmd mmd/상품.mmd mmd/주문.mmd mmd/결제.mmd mmd/배송.mmd mmd/알림.mmd > sql/mysql/01_tables.sql 2> out/mmd2mysql.log
docker exec $C mysql -uroot -proot -e "DROP DATABASE IF EXISTS $DB; CREATE DATABASE $DB; SET GLOBAL log_bin_trust_function_creators = 1;" 2>/dev/null
: > out/mysql_build.log
for f in 01_tables 02_constraints 00_base 03_triggers 03_auto 03b_manual 03c_rules 04_stats_base 04_stats_auto 04_stats_manual 06_ref_data; do
  [ -f sql/mysql/$f.sql ] || continue
  docker exec -i $C mysql -uroot -proot --default-character-set=utf8mb4 --init-command="SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs" --force $DB < sql/mysql/$f.sql 2>&1 | grep -v "Using a password" | sed "s|^|$f: |" >> out/mysql_build.log
done
docker exec $C mysql -uroot -proot -N $DB -e "SELECT CONCAT('표 ', COUNT(*)) FROM information_schema.TABLES WHERE TABLE_SCHEMA='$DB' AND TABLE_TYPE='BASE TABLE';
  SELECT CONCAT('뷰 ', COUNT(*)) FROM information_schema.VIEWS WHERE TABLE_SCHEMA='$DB';
  SELECT CONCAT('트리거 ', COUNT(*)) FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA='$DB';
  SELECT CONCAT('프로시저·함수 ', COUNT(*)) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA='$DB';" 2>/dev/null
echo "오류 $(grep -c 'ERROR' out/mysql_build.log)줄 (out/mysql_build.log)"

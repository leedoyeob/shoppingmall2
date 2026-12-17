#!/bin/bash
# 6단계: 스키마 → 샘플 → 대량 데이터 → 통계 새로 고침 → 매일 점검 → 중복 검사
# 사용법: bash tests/mysql/bulk_run.sh [회원 수] [상품 수] [주문 수]
cd "$(dirname "$0")/../.."
M=${1:-5000}; P=${2:-300}; O=${3:-10000}; C=${C:-mysql84}; DB=${DB:-shop}
my() { docker exec -i $C mysql -uroot -proot --default-character-set=utf8mb4 --init-command="SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs" --force -N $DB 2>&1 | grep -v "Using a password"; }
bash tools/mysql_build.sh > /dev/null
for f in admin_sample notify_codes delivery_codes master link_sample flow; do my < tests/mysql/$f.sql > /dev/null; done
my < tests/mysql/bulk.sql
start=$(date +%s); echo "CALL BULK_LOAD($M, $P, $O);" | my; echo "[대량] 회원 $M · 상품 $P (옵션 $((P*3))) · 주문 $O 넣는 데 $(( $(date +%s) - start ))초"
echo "SELECT CONCAT('ERR|', STEP, '|', CNT, '건|', MSG) FROM BULK_ERR ORDER BY STEP, CNT DESC;" | my
echo "SELECT CONCAT('CNT|', t, '|', n) FROM (SELECT 'MEMBER' t, COUNT(*) n FROM MEMBER UNION ALL SELECT 'PRODUCT_OPTION', COUNT(*) FROM PRODUCT_OPTION UNION ALL SELECT 'ORDERS', COUNT(*) FROM ORDERS
  UNION ALL SELECT 'ORDER_DETAIL', COUNT(*) FROM ORDER_DETAIL UNION ALL SELECT 'PAYMENT_DETAIL', COUNT(*) FROM PAYMENT_DETAIL UNION ALL SELECT 'PRODUCT_HISTORY', COUNT(*) FROM PRODUCT_HISTORY
  UNION ALL SELECT 'SHIPMENT', COUNT(*) FROM SHIPMENT UNION ALL SELECT 'ORDER_HISTORY', COUNT(*) FROM ORDER_HISTORY) x;" | my
start=$(date +%s); echo "CALL PR_REFRESH_STATS('대량');" | my; echo "[통계] 새로 고침 $(( $(date +%s) - start ))초"
my < tests/mysql/checks.sql > out/bulk_checks.log; echo "[점검] $(grep -c '^CHK' out/bulk_checks.log)개 중 0 아닌 것:"; grep -P '^CHK\|[^|]+\|[^|]+\|[1-9]' out/bulk_checks.log | cut -c1-200
my < tests/mysql/dup_scan.sql

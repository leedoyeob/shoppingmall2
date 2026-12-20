#!/bin/bash
# 데모 90일 이력 시험: 지금 DB(기본 shop = run.sh + load_catalog.sh 뒤)를 복사본에 덮고 이력 SQL을 넣어 봄. 원래 DB는 건드리지 않음
#   ① 생성기 실행 (tools/demo/history.mjs → out/zz_demo_history.sql)  ② 복사본에 적용 (오류 수·걸린 시간)
#   ③ 트리거가 원래와 똑같은지 (적재 중 잠깐 뺐다 되돌리는 것 5종)  ④ 매일 점검 checks.sql  ⑤ 통계 표 = 원본 뷰 (MV_* vs MV_*__SRC)
#   ⑥ 숫자 둘러보기 (주문 상태·등급·재고·기간)
# 사용법: bash tests/mysql/demo_history_check.sh   (KEEP=1 이면 복사본 DB를 남김)
cd "$(dirname "$0")/../.."
C=${C:-mysql84}; SRC=${DB:-shop}; T=${T:-shop_hist_test}
mkdir -p out
q()  { docker exec -i $C mysql -uroot -proot --default-character-set=utf8mb4 --init-command="SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs" -N "$@" 2>&1 | grep -v "Using a password"; }

node tools/demo/history.mjs | sed 's/^/[생성] /' || exit 1

echo "DROP DATABASE IF EXISTS $T; CREATE DATABASE $T;" | q
docker exec $C sh -c "mysqldump -uroot -proot --single-transaction --routines --triggers --events --set-gtid-purged=OFF --default-character-set=utf8mb4 $SRC 2>/dev/null" | q $T > out/hist_copy.log
start=$(date +%s)
q $T < out/zz_demo_history.sql > out/hist_apply.log
sec=$(( $(date +%s) - start )); err=$(grep -c '^ERROR' out/hist_apply.log)
printf "[%s] 적용 %s초, 오류 %s\n" "$( [ $err -eq 0 ] && echo 'OK  ' || echo 'FAIL')" "$sec" "$err"
grep '^ERROR' out/hist_apply.log | head -5 | cut -c1-220 | sed 's/^/       /'

diff=$(echo "SELECT COUNT(*) FROM information_schema.TRIGGERS a LEFT JOIN information_schema.TRIGGERS b ON b.TRIGGER_NAME = a.TRIGGER_NAME AND b.TRIGGER_SCHEMA = '$T'
 WHERE a.TRIGGER_SCHEMA = '$SRC' AND (b.TRIGGER_NAME IS NULL OR a.ACTION_ORDER <> b.ACTION_ORDER OR a.ACTION_STATEMENT <> b.ACTION_STATEMENT OR a.ACTION_TIMING <> b.ACTION_TIMING OR a.SQL_MODE <> b.SQL_MODE);" | q)
printf "[%s] 트리거 원래와 다른 것 %s\n" "$( [ "$diff" = 0 ] && echo 'OK  ' || echo 'FAIL')" "$diff"

q --force $T < tests/mysql/checks.sql > out/hist_checks.log
printf "[점검] 점검 쿼리 %s, 0이 아닌 것 (M4 2건은 샘플 회원 2·6, 이력 전부터 있던 것):\n" "$(grep -c '^CHK' out/hist_checks.log)"
grep '^ERROR' out/hist_checks.log | head -5 | cut -c1-200 | sed 's/^/       /'
grep -P '^CHK\|[^|]+\|[^|]+\|[1-9]' out/hist_checks.log | grep -v '^CHK|MC2|' | cut -c1-200 | sed 's/^/       /'

# 통계 표 = 원본 뷰: 양쪽에만 있는 행 수 (0이어야 함)
for mv in $(echo "SELECT TABLE_NAME FROM information_schema.TABLES WHERE TABLE_SCHEMA = '$T' AND TABLE_NAME LIKE 'MV\_%' AND TABLE_NAME NOT LIKE '%\_\_SRC' AND TABLE_TYPE = 'BASE TABLE' ORDER BY 1;" | q); do
  r=$(echo "SELECT (SELECT COUNT(*) FROM $mv), (SELECT COUNT(*) FROM (SELECT * FROM $mv EXCEPT SELECT * FROM ${mv}__SRC) x), (SELECT COUNT(*) FROM (SELECT * FROM ${mv}__SRC EXCEPT SELECT * FROM $mv) y);" | q $T)
  set -- $r
  printf "[%s] 통계 %-28s 행 %6s  표에만 %s  뷰에만 %s\n" "$( [ "$2" = 0 ] && [ "$3" = 0 ] && echo 'OK  ' || echo 'FAIL')" "$mv" "$1" "$2" "$3"
done

q -t --column-names $T > out/hist_summary.log <<'SQL'
SELECT ORDER_STATUS 주문상태, COUNT(*) 건수, MIN(DATE(ORDERED_AT)) 첫날, MAX(DATE(ORDERED_AT)) 끝날 FROM ORDERS WHERE ORDER_REQUEST_KEY LIKE 'HIST-%' GROUP BY 1 ORDER BY 2 DESC;
SELECT G.GRADE_NAME 등급, COUNT(*) 회원 FROM MEMBER M JOIN MEMBER_GRADE G ON G.GRADE_ID = M.GRADE_ID GROUP BY 1;
SELECT PAY_STATUS 결제상태, COUNT(*) 건수 FROM PAYMENT P JOIN ORDERS O ON O.ORDER_NO = P.ORDER_NO WHERE O.ORDER_REQUEST_KEY LIKE 'HIST-%' GROUP BY 1;
SELECT (SELECT COUNT(*) FROM PRODUCT_OPTION WHERE STOCK_QTY < 0) 음수재고옵션, (SELECT COUNT(*) FROM PRODUCT_HISTORY WHERE STOCK_AFTER < 0) 음수변동후재고,
       (SELECT COUNT(*) FROM ORDERS WHERE ORDERED_AT >= CURDATE()) 오늘이후주문, (SELECT MAX(SALES_DATE) FROM MV_DAILY_SALES) 통계끝날;
SELECT SALES_DATE 날짜, SUM(ORDER_COUNT) 주문, SUM(PAY_AMOUNT) 결제, SUM(REFUND_AMOUNT) 환불, SUM(NET_SALES) 순매출 FROM MV_DAILY_SALES GROUP BY 1 ORDER BY 1 DESC LIMIT 7;
SQL
sed 's/^/       /' out/hist_summary.log
[ -n "$KEEP" ] || echo "DROP DATABASE IF EXISTS $T;" | q
exit $(( err > 0 || diff != 0 ))

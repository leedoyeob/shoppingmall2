#!/bin/bash
# 100명 동시 구매 부하 시험 (2026-12-21). 백엔드가 local 프로필로 떠 있어야 함 (가짜 PG 승인 지연을 바꾸는 개발 API)
# 사용법: bash tests/api/load_smoke.sh [주소] [사람 수(기본 100)] [재고(기본 10)] [PG 승인 지연 ms(기본 300)]
#   재고 10개 옵션을 100명이 각자 주문 → 결제 100건을 한꺼번에 보냄 (PG 승인은 실제처럼 300ms 걸리게)
#   → 정확히 10명만 결제완료, 90명은 품절로 막힘. 막히는 자리는 둘:
#        결제 전 재고 확인(PAY_STOCK): 카드 승인 전이라 돈이 안 움직임, 주문은 그대로 (결제기한이 지나면 자동취소)
#        PG 승인 뒤 재고 잠금(PAY_SOLD_OUT): 승인취소 + 주문 품절취소
#   → 재고 0 (음수 아님), 재고 차감 합 -10, 결제완료 10건뿐, PG 대사로 돈이 남은 승인 없음 확인
#   → 처리량(건/초)과 응답 시간(중앙값·95%·최대)을 out/load_result.txt에 남김
# 회원 loadb001~ 은 처음 한 번만 가입하고 다음부터는 로그인만 함. 끝나면 PG 지연 0, 재고 처음 값으로
B=${1:-http://localhost:8081}; N=${2:-100}; S=${3:-10}; DELAY=${4:-300}
. "$(dirname "$0")/admin_login.sh"
. "$(dirname "$0")/sql_helper.sh"
OK=0; NG=0
xsrf() { awk '$6 == "XSRF-TOKEN" { print $7 }' "$1" | tail -1; }
call() {
  local j=$1 m=$2 p=$3 d=$4
  if [ -n "$d" ]; then printf '%s' "$d" > "$j.body"
    curl -s -b "$j" -c "$j" -X "$m" -H "Content-Type: application/json; charset=UTF-8" -H "X-XSRF-TOKEN: $(xsrf "$j")" --data-binary "@$j.body" -w '\n%{http_code}' "$B$p"
  else curl -s -b "$j" -c "$j" -X "$m" -H "X-XSRF-TOKEN: $(xsrf "$j")" -w '\n%{http_code}' "$B$p"; fi
}
same() { if [ "$2" = "$3" ]; then OK=$((OK+1)); echo "OK  $1 ($3)"; else NG=$((NG+1)); echo "NG  $1: 기대 [$2] 실제 [$3]"; fi; }
has() { if echo "$3" | grep -q -- "$2"; then OK=$((OK+1)); echo "OK  $1"; else NG=$((NG+1)); echo "NG  $1: [$2] 없음 ${3:0:300}"; fi; }
val() { echo "$1" | sed '$d' | grep -o "\"$2\":[^,}]*" | head -1 | cut -d: -f2- | tr -d '"'; }
W=$(mktemp -d)
member() {  # member 번호 → 로그인된 쿠키 $W/j번호 (없으면 가입)
  local j=$W/j$1 id phone c terms
  : > "$j"
  id=$(printf 'loadb%03d' "$1")
  call "$j" GET /api/auth/csrf > /dev/null
  if [ "$(call "$j" POST /api/auth/login '{"loginId":"'$id'","password":"shop-test-77"}' | tail -1)" = 200 ]; then return; fi
  phone="010-$(printf %04d $((RANDOM % 10000)))-$(printf %04d $((RANDOM % 10000)))"
  c=$(call "$j" POST /api/auth/phone/send '{"phone":"'$phone'"}' | grep -o '"devCode":"[0-9]*"' | grep -o '[0-9]\{6\}')
  call "$j" POST /api/auth/phone/verify '{"phone":"'$phone'","code":"'$c'"}' > /dev/null
  terms=$(curl -s "$B/api/terms/signup" | grep -o '"termsId":[0-9]*' | cut -d: -f2 | paste -sd, -)
  call "$j" POST /api/members '{"loginId":"'$id'","password":"shop-test-77","memberName":"부하시험","memberPhone":"'$phone'","agreedTermsIds":['$terms']}' > /dev/null
  call "$j" POST /api/auth/login '{"loginId":"'$id'","password":"shop-test-77"}' > /dev/null
}
P=1010; O=1
ITEMS='"items":[{"productId":'$P',"optionSeq":'$O',"quantity":1}],"usePoint":0'
ADDR='"receiver":{"name":"부하시험","phone":"010-7777-8888","zipcode":"06236","roadAddress":"서울 강남구 테헤란로 1"}'
RUN="L$(date +%H%M%S)$RANDOM"
order() {  # order 번호 → $W/o번호 에 주문번호
  local j=$W/j$1 s t f
  s=$(call "$j" POST /api/orders/sheet "{$ITEMS}")
  t=$(echo "$s" | sed '$d' | grep -o '"notice":{"termsId":[0-9]*' | grep -o '[0-9]*$')
  f=$(echo "$s" | sed '$d' | grep -o '"pricing":{[^}]*' | grep -o '"finalAmount":[0-9]*' | cut -d: -f2)
  val "$(call "$j" POST /api/orders "{$ITEMS,$ADDR,\"agreed\":true,\"termsId\":$t,\"requestKey\":\"$RUN-$1\",\"expectedFinalAmount\":$f}")" orderNo > "$W/o$1"
}
par() {  # par 함수 → 1..N을 20개씩 나눠 동시에
  local i
  for ((i = 1; i <= N; i++)); do "$1" "$i" & if ((i % 20 == 0)); then wait; fi; done; wait
}

JADM=$(mktemp); call "$JADM" GET /api/auth/csrf > /dev/null
alogin "$JADM" '{"adminId":"admin02","password":"admin1234!"}' > /dev/null
setstock() {
  local q=$1 un sid
  un=$(call "$JADM" GET /api/admin/stock/$P/$O | sed '$d' | grep -o '"unshippedQty":[0-9]*' | cut -d: -f2)
  sid=$(val "$(call "$JADM" POST /api/admin/stocktakes '{"memo":"부하 시험"}')" stocktakeId)
  call "$JADM" POST /api/admin/stocktakes/$sid/lines '{"productId":'$P',"optionSeq":'$O',"countedQty":'$((q + ${un:-0}))'}' > /dev/null
  call "$JADM" POST /api/admin/stocktakes/$sid/lines/1/adjust '{"reason":"부하 시험"}' > /dev/null
  call "$JADM" POST /api/admin/stocktakes/$sid/complete > /dev/null
}
call "$JADM" POST /api/admin/payments/recon/run > /dev/null   # 앞 시험이 남긴 PG 거래를 먼저 맞춰 둠
STOCK0=$(SQL "SELECT STOCK_QTY FROM PRODUCT_OPTION WHERE PRODUCT_ID = $P AND OPTION_SEQ = $O")
setstock "$S"
same "준비: 재고 $S개" "$S" "$(SQL "SELECT STOCK_QTY FROM PRODUCT_OPTION WHERE PRODUCT_ID = $P AND OPTION_SEQ = $O")"

par member
same "준비: $N명 로그인" "$N" "$(for ((i = 1; i <= N; i++)); do [ -n "$(xsrf "$W/j$i")" ] && echo x; done | wc -l | tr -d ' ')"
par order
NOS=$(for ((i = 1; i <= N; i++)); do cat "$W/o$i"; echo; done | grep -c '^[0-9]\{8\}-')
same "준비: $N명 모두 주문 접수 (재고 $S개인데 주문은 $N개, 주문 때는 재고를 빼지 않음)" "$N" "$NOS"
IN=$(for ((i = 1; i <= N; i++)); do printf "'%s'," "$(cat "$W/o$i")"; done); IN=${IN%,}

# 결제 N건을 한꺼번에
call "$JADM" POST "/api/dev/fake-pg/approve-delay?millis=$DELAY" > /dev/null
MS=$(node "$(dirname "$0")/load_burst.mjs" "$B" "$(cygpath -m "$W" 2>/dev/null || echo "$W")" "$N" "$RUN")
call "$JADM" POST "/api/dev/fake-pg/approve-delay?millis=0" > /dev/null

CODES=$(cat "$W"/p* | awk '{print $1}' | sort | uniq -c | awk '{printf "%s:%s ", $2, $1}' | sed 's/ $//')
same "결제 응답: 성공 $S · 품절로 막힘 $((N - S))" "200:$S 409:$((N - S))" "$CODES"
for ((i = 1; i <= N; i++)); do cat "$W/b$i"; echo; done | grep -o '"code":"[^"]*"' | cut -d'"' -f4 > "$W/codes"
EARLY=$(grep -cx PAY_STOCK "$W/codes"); LATE=$(grep -cx PAY_SOLD_OUT "$W/codes")
same "막힌 쪽은 품절 두 가지뿐 (결제 전 재고 확인 + PG 승인 뒤 잠금)" "$((N - S))" "$((EARLY + LATE))"
same "재고 0 (음수가 되지 않음)" 0 "$(SQL "SELECT STOCK_QTY FROM PRODUCT_OPTION WHERE PRODUCT_ID = $P AND OPTION_SEQ = $O")"
same "재고 차감 합 -$S (이 상품만, 사은품 줄 제외)" "-$S" "$(SQL "SELECT IFNULL(SUM(CHANGE_QTY), 0) FROM PRODUCT_HISTORY WHERE ORDER_NO IN ($IN) AND PRODUCT_ID = $P AND OPTION_SEQ = $O AND CHANGE_TYPE = '주문차감'")"
same "결제완료 $S건뿐 · 나머지는 미결제" "결제완료:$S 미결제:$((N - S))" "$(SQL "SELECT GROUP_CONCAT(CONCAT(PAY_STATUS, ':', C) ORDER BY PAY_STATUS SEPARATOR ' ') FROM (SELECT PAY_STATUS, COUNT(*) C FROM PAYMENT WHERE ORDER_NO IN ($IN) GROUP BY PAY_STATUS) X")"
same "주문: 상품준비중 $S · 승인 뒤 막힘 품절취소 $LATE · 결제 전 막힘 주문접수 $EARLY" "$(printf '상품준비중:%s 주문접수:%s 주문취소/품절취소:%s' $S $EARLY $LATE | sed 's/ [^ ]*:0//g; s/^[^ ]*:0 //')" "$(SQL "SELECT GROUP_CONCAT(CONCAT(K, ':', C) ORDER BY K SEPARATOR ' ') FROM (SELECT CONCAT(ORDER_STATUS, IF(CANCEL_TYPE IS NULL, '', CONCAT('/', CANCEL_TYPE))) K, COUNT(*) C FROM ORDERS WHERE ORDER_NO IN ($IN) GROUP BY K) X")"
same "PG 승인 뒤 막힌 $LATE건은 모두 승인취소로 기록" "$LATE" "$(SQL "SELECT COUNT(*) FROM PAYMENT_DETAIL D JOIN PAYMENT P ON P.PAYMENT_ID = D.PAYMENT_ID WHERE P.ORDER_NO IN ($IN) AND D.FAIL_REASON LIKE '%승인취소%'")"
same "결제 전에 막힌 $EARLY건은 카드 승인 없음 (돈이 안 움직임)" "0" "$(SQL "SELECT COUNT(*) FROM PAYMENT_DETAIL D JOIN PAYMENT P ON P.PAYMENT_ID = D.PAYMENT_ID JOIN ORDERS O ON O.ORDER_NO = P.ORDER_NO WHERE P.ORDER_NO IN ($IN) AND O.ORDER_STATUS = '주문접수' AND D.APPROVED_AT IS NOT NULL")"
same "승인 받은 뒤 진 사람은 모두 승인취소로 기록 (살아 있는 승인 = 이긴 $S건)" "$S" "$(SQL "SELECT COUNT(*) FROM PAYMENT_DETAIL D JOIN PAYMENT P ON P.PAYMENT_ID = D.PAYMENT_ID WHERE P.ORDER_NO IN ($IN) AND D.APPROVAL_STATUS = '승인'")"
R=$(call "$JADM" POST /api/admin/payments/recon/run)
has "PG 대사: 금액 불일치 0 (돈이 남은 승인 없음)" '"mismatched":0,' "$R"
has "PG 대사: 관리자 확인 0" '"needCheck":0,' "$R"

# 숫자
cat "$W"/p* | awk '{print $2}' | sort -n > "$W/times"
pct() { awk -v p="$1" '{a[NR]=$1} END {i=int((NR*p+99)/100); if(i<1)i=1; printf "%d", a[i]*1000}' "$W/times"; }
P50=$(pct 50); P95=$(pct 95); MAX=$(pct 100)
TPS=$(awk -v n="$N" -v ms="$MS" 'BEGIN {printf "%.1f", n * 1000 / ms}')
mkdir -p "$(dirname "$0")/../../out"
LINE="$(date '+%Y-%m-%d %H:%M') 사람 $N · 재고 $S · PG 승인 ${DELAY}ms → 결제 $N건 ${MS}ms (${TPS}건/초) · 응답 중앙값 ${P50}ms · 95% ${P95}ms · 최대 ${MAX}ms · 성공 $S · 결제 전 막힘 $EARLY · 승인 뒤 취소 $LATE"
echo "$LINE" | tee -a "$(dirname "$0")/../../out/load_result.txt"

call "$JADM" POST "/api/admin/payments/recon/run" > /dev/null
setstock "$STOCK0"
same "정리: 재고 처음 값" "$STOCK0" "$(SQL "SELECT STOCK_QTY FROM PRODUCT_OPTION WHERE PRODUCT_ID = $P AND OPTION_SEQ = $O")"
rm -rf "$W" "$JADM" "$JADM.body"
echo "----- 통과 $OK / 실패 $NG"
[ $NG -eq 0 ]

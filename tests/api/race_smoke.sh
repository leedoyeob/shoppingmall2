#!/bin/bash
# 마지막 재고 동시 결제 시험 (2026-12-21). 백엔드가 local 프로필로 떠 있어야 함 (가짜 PG 승인 지연을 바꾸는 개발 API를 씀)
# 사용법: bash tests/api/race_smoke.sh [주소]
# 재고 1개인 옵션을 회원 A·B가 각자 주문 → 가짜 PG 승인을 1.5초로 늦추고 두 결제를 동시에 보냄
#   → 둘 다 결제 직전 재고 확인을 통과하고 PG 승인도 받음 → 재고 잠금에서 한쪽만 성공
#   → 늦은 쪽: PG 승인취소(돈 돌려줌) + 주문 '품절취소' + 주문이력, 재고는 0 (음수 안 됨)
# 끝나면 PG 지연 0, 재고는 처음 값으로 되돌림
B=${1:-http://localhost:8081}
. "$(dirname "$0")/admin_login.sh"
. "$(dirname "$0")/sql_helper.sh"
OK=0; NG=0
xsrf() { awk '$6 == "XSRF-TOKEN" { print $7 }' "$1" | tail -1; }
call() {  # call 쿠키파일 방법 경로 [본문]
  local j=$1 m=$2 p=$3 d=$4
  if [ -n "$d" ]; then printf '%s' "$d" > "$j.body"
    curl -s -b "$j" -c "$j" -X "$m" -H "Content-Type: application/json; charset=UTF-8" -H "X-XSRF-TOKEN: $(xsrf "$j")" --data-binary "@$j.body" -w '\n%{http_code}' "$B$p"
  else curl -s -b "$j" -c "$j" -X "$m" -H "X-XSRF-TOKEN: $(xsrf "$j")" -w '\n%{http_code}' "$B$p"; fi
}
same() { if [ "$2" = "$3" ]; then OK=$((OK+1)); echo "OK  $1 ($3)"; else NG=$((NG+1)); echo "NG  $1: 기대 [$2] 실제 [$3]"; fi; }
has() { if echo "$3" | grep -q -- "$2"; then OK=$((OK+1)); echo "OK  $1"; else NG=$((NG+1)); echo "NG  $1: [$2] 없음 ${3:0:300}"; fi; }
val() { echo "$1" | sed '$d' | grep -o "\"$2\":[^,}]*" | head -1 | cut -d: -f2- | tr -d '"'; }
signup() {  # signup 쿠키파일 아이디 → 가입·로그인
  local j=$1 id=$2 phone code terms
  phone="010-$(printf %04d $((RANDOM % 10000)))-$(printf %04d $((RANDOM % 10000)))"
  call "$j" GET /api/auth/csrf > /dev/null
  code=$(call "$j" POST /api/auth/phone/send '{"phone":"'$phone'"}' | grep -o '"devCode":"[0-9]*"' | grep -o '[0-9]\{6\}')
  call "$j" POST /api/auth/phone/verify '{"phone":"'$phone'","code":"'$code'"}' > /dev/null
  terms=$(curl -s "$B/api/terms/signup" | grep -o '"termsId":[0-9]*' | cut -d: -f2 | paste -sd, -)
  call "$j" POST /api/members '{"loginId":"'$id'","password":"shop-test-77","memberName":"동시결제","memberPhone":"'$phone'","agreedTermsIds":['$terms']}' > /dev/null
  call "$j" POST /api/auth/login '{"loginId":"'$id'","password":"shop-test-77"}' > /dev/null
}

P=1010; O=1   # 스탠다드 워크 자켓 카멜 S
JADM=$(mktemp); call "$JADM" GET /api/auth/csrf > /dev/null
alogin "$JADM" '{"adminId":"admin02","password":"admin1234!"}' > /dev/null
setstock() {  # setstock 수량 → 재고 실사로 맞춤 (아직 안 보낸 수량은 창고에 있으므로 더해서 셈)
  local q=$1 un sid
  un=$(call "$JADM" GET /api/admin/stock/$P/$O | sed '$d' | grep -o '"unshippedQty":[0-9]*' | cut -d: -f2)
  sid=$(val "$(call "$JADM" POST /api/admin/stocktakes '{"memo":"동시 결제 시험"}')" stocktakeId)
  call "$JADM" POST /api/admin/stocktakes/$sid/lines '{"productId":'$P',"optionSeq":'$O',"countedQty":'$((q + ${un:-0}))'}' > /dev/null
  call "$JADM" POST /api/admin/stocktakes/$sid/lines/1/adjust '{"reason":"동시 결제 시험"}' > /dev/null
  call "$JADM" POST /api/admin/stocktakes/$sid/complete > /dev/null
}
STOCK0=$(SQL "SELECT STOCK_QTY FROM PRODUCT_OPTION WHERE PRODUCT_ID = $P AND OPTION_SEQ = $O")
setstock 1
same "준비: 재고 1개" 1 "$(SQL "SELECT STOCK_QTY FROM PRODUCT_OPTION WHERE PRODUCT_ID = $P AND OPTION_SEQ = $O")"

ID="r$(date +%H%M%S)$RANDOM"; ID=${ID:0:16}
JA=$(mktemp); JB=$(mktemp)
signup "$JA" "${ID}a"; signup "$JB" "${ID}b"
ITEMS='"items":[{"productId":'$P',"optionSeq":'$O',"quantity":1}],"usePoint":0'
ADDR='"receiver":{"name":"동시결제","phone":"010-7777-8888","zipcode":"06236","roadAddress":"서울 강남구 테헤란로 1"}'
order() {  # order 쿠키파일 키 → 주문번호 (주문할 때는 재고를 빼지 않음)
  local s t f
  s=$(call "$1" POST /api/orders/sheet "{$ITEMS}")
  t=$(echo "$s" | sed '$d' | grep -o '"notice":{"termsId":[0-9]*' | grep -o '[0-9]*$')
  f=$(echo "$s" | sed '$d' | grep -o '"pricing":{[^}]*' | grep -o '"finalAmount":[0-9]*' | cut -d: -f2)
  val "$(call "$1" POST /api/orders "{$ITEMS,$ADDR,\"agreed\":true,\"termsId\":$t,\"requestKey\":\"race-$2\",\"expectedFinalAmount\":$f}")" orderNo
}
NA=$(order "$JA" "${ID}a"); NB=$(order "$JB" "${ID}b")
same "두 사람 모두 주문 접수 (재고 1개인데 주문은 둘)" "주문접수|주문접수" "$(SQL "SELECT GROUP_CONCAT(ORDER_STATUS ORDER BY ORDER_NO SEPARATOR '|') FROM ORDERS WHERE ORDER_NO IN ('$NA', '$NB')")"

# PG 승인을 1.5초로 → 두 결제가 '재고 확인 통과 → PG 승인 대기' 구간에서 겹침
call "$JADM" POST "/api/dev/fake-pg/approve-delay?millis=1500" > /dev/null
OUT=$(mktemp -d)
pay() { call "$1" POST /api/orders/$2/pay '{"cardCompanyCode":"C03","installmentMonths":0,"idempotencyKey":"race-'$2'","simulateDecline":false}' > "$OUT/$3"; }
pay "$JA" "$NA" a & pay "$JB" "$NB" b & wait
call "$JADM" POST "/api/dev/fake-pg/approve-delay?millis=0" > /dev/null
RA=$(cat "$OUT/a"); RB=$(cat "$OUT/b")
CODES=$(printf '%s\n%s\n' "$(echo "$RA" | tail -1)" "$(echo "$RB" | tail -1)" | sort | paste -sd' ')
same "한 명만 성공, 한 명은 막힘" "200 409" "$CODES"
if [ "$(echo "$RA" | tail -1)" = 409 ]; then LOSE=$NA; WIN=$NB; RL=$RA; else LOSE=$NB; WIN=$NA; RL=$RB; fi
has "막힌 쪽: 품절 · 결제 취소 · 주문 취소 안내" 'PAY_SOLD_OUT.*결제를 취소했고 주문도 취소되었습니다' "$RL"
same "재고 0 (음수가 되지 않음)" 0 "$(SQL "SELECT STOCK_QTY FROM PRODUCT_OPTION WHERE PRODUCT_ID = $P AND OPTION_SEQ = $O")"
same "이긴 쪽: 상품준비중" "상품준비중" "$(SQL "SELECT ORDER_STATUS FROM ORDERS WHERE ORDER_NO = '$WIN'")"
same "자켓 재고 빠진 건 이긴 쪽 한 번 (사은품 줄 제외)" "$WIN|-1" "$(SQL "SELECT CONCAT(GROUP_CONCAT(ORDER_NO), '|', SUM(CHANGE_QTY)) FROM PRODUCT_HISTORY WHERE ORDER_NO IN ('$NA', '$NB') AND PRODUCT_ID = $P AND OPTION_SEQ = $O AND CHANGE_TYPE = '주문차감'")"
same "진 쪽: 주문취소 · 품절취소" "주문취소|품절취소" "$(SQL "SELECT CONCAT(ORDER_STATUS, '|', CANCEL_TYPE) FROM ORDERS WHERE ORDER_NO = '$LOSE'")"
same "진 쪽: 승인은 받았지만 실패로 기록 (승인취소)" "실패|시스템오류|1" "$(SQL "SELECT CONCAT(D.APPROVAL_STATUS, '|', D.FAIL_TYPE, '|', (D.FAIL_REASON LIKE '%승인취소%') + 0) FROM PAYMENT_DETAIL D JOIN PAYMENT P ON P.PAYMENT_ID = D.PAYMENT_ID WHERE P.ORDER_NO = '$LOSE'")"
same "진 쪽: 결제는 미결제로 남음 (돈 안 받음)" "미결제" "$(SQL "SELECT PAY_STATUS FROM PAYMENT WHERE ORDER_NO = '$LOSE'")"
same "진 쪽: 주문이력에 이유" "1" "$(SQL "SELECT COUNT(*) FROM ORDER_HISTORY WHERE ORDER_NO = '$LOSE' AND AFTER_VALUE = '주문취소' AND REASON LIKE '결제 중 품절%'")"

# 정리: 재고 처음 값으로 (이긴 쪽 주문은 보내지 않은 수량으로 셈)
setstock "$STOCK0"
same "정리: 재고 처음 값" "$STOCK0" "$(SQL "SELECT STOCK_QTY FROM PRODUCT_OPTION WHERE PRODUCT_ID = $P AND OPTION_SEQ = $O")"
rm -rf "$OUT" "$JA" "$JB" "$JADM" "$JA.body" "$JB.body" "$JADM.body"
echo "----- 통과 $OK / 실패 $NG"
[ $NG -eq 0 ]

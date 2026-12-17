#!/bin/bash
# 방문수령 주문·적립예정 행 시험 (2026-12-12). 백엔드가 local 프로필로 떠 있어야 함
# 사용법: bash tests/api/pickup_smoke.sh [주소]
# 방문수령: 주문서 배송비 0·이유 방문수령·도서산간 없음, 주소 없이 주문, 배송 1건(방문수령·주소 없음)
# 택배인데 주소 없음 → 400. 받는 방법이 이상함 → 400
# 적립예정: 결제하면 1행 (금액 = 적립예정금액, 지급예정일, 잔액 그대로), 다시 결제 요청해도 1행
B=${1:-http://localhost:8081}
OK=0; NG=0
SQL() { docker exec ${MYSQL_C:-mysql84} mysql -uroot -proot --default-character-set=utf8mb4 -N shop -e "$1" 2>&1 | grep -v "Using a password"; }
xsrf() { awk '$6 == "XSRF-TOKEN" { print $7 }' "$1" | tail -1; }
call() {
  local j=$1 m=$2 p=$3 d=$4
  if [ -n "$d" ]; then printf '%s' "$d" > "$j.body"
    curl -s -b "$j" -c "$j" -X "$m" -H "Content-Type: application/json; charset=UTF-8" -H "X-XSRF-TOKEN: $(xsrf "$j")" --data-binary "@$j.body" -w '\n%{http_code}' "$B$p"
  else curl -s -b "$j" -c "$j" -X "$m" -H "X-XSRF-TOKEN: $(xsrf "$j")" -w '\n%{http_code}' "$B$p"; fi
}
check() {
  local name=$1 want=$2 grepfor=$3 out=$4
  local code=$(echo "$out" | tail -1) body=$(echo "$out" | sed '$d')
  if [ "$code" = "$want" ] && echo "$body" | grep -q -- "$grepfor"; then OK=$((OK+1)); echo "OK  $name"
  else NG=$((NG+1)); echo "NG  $name  (상태 $code, 기대 $want/$grepfor) ${body:0:400}"; fi
}
same() { if [ "$2" = "$3" ]; then OK=$((OK+1)); echo "OK  $1 ($3)"; else NG=$((NG+1)); echo "NG  $1: 기대 [$2] 실제 [$3]"; fi; }
val() { echo "$1" | sed '$d' | grep -o "\"$2\":[^,}]*" | head -1 | cut -d: -f2- | tr -d '"'; }
pay() { call "$1" POST /api/orders/$2/pay '{"cardCompanyCode":"C03","installmentMonths":0,"idempotencyKey":"nt-'$2'","simulateDecline":false}' > /dev/null; }
dev() { echo "$1" | grep -o '"devCode":"[0-9]*"' | grep -o '[0-9]\{6\}'; }

ID="p$(date +%H%M%S)$RANDOM"; ID=${ID:0:16}
A=$(mktemp)
PHONE="010-$(printf %04d $((RANDOM % 10000)))-$(printf %04d $((RANDOM % 9000 + 1000)))"
call "$A" GET /api/auth/csrf > /dev/null
C=$(dev "$(call "$A" POST /api/auth/phone/send '{"phone":"'$PHONE'"}')"); call "$A" POST /api/auth/phone/verify '{"phone":"'$PHONE'","code":"'$C'"}' > /dev/null
TERMS=$(curl -s "$B/api/terms/signup" | grep -o '"termsId":[0-9]*' | cut -d: -f2 | paste -sd, -)
call "$A" POST /api/members '{"loginId":"'$ID'","password":"abcd1234","memberName":"방문시험","memberPhone":"'$PHONE'","agreedTermsIds":['$TERMS']}' > /dev/null
call "$A" POST /api/auth/login '{"loginId":"'$ID'","password":"abcd1234"}' > /dev/null
M=$(SQL "SELECT MEMBER_ID FROM MEMBER WHERE LOGIN_ID = '$ID'")

ITEMS='"items":[{"productId":101,"optionSeq":1,"quantity":1}],"usePoint":0'
# 제주 우편번호 + 택배 → 도서산간 붙음 / 방문수령 → 없음
check "택배 주문서 (제주)"       200 '"remoteAreaFee":[1-9]' "$(call "$A" POST /api/orders/sheet "{$ITEMS,\"zipcode\":\"63000\"}")"
S=$(call "$A" POST /api/orders/sheet "{$ITEMS,\"zipcode\":\"63000\",\"receiptMethod\":\"방문수령\"}")
check "방문수령 주문서: 배송비 0·이유" 200 '"deliveryFee":0,"freeShippingReason":"방문수령","remoteAreaFee":0' "$S"
check "받는 곳 안내 (창고)"      200 '"pickupPlace":"' "$S"
T=$(echo "$S" | sed '$d' | grep -o '"notice":{"termsId":[0-9]*' | grep -o '[0-9]*$')
F=$(echo "$S" | sed '$d' | grep -o '"pricing":{[^}]*' | grep -o '"finalAmount":[0-9]*' | cut -d: -f2)
EP=$(echo "$S" | sed '$d' | grep -o '"expectedPoint":[0-9]*' | head -1 | cut -d: -f2)

check "택배인데 주소 없음"       400 '우편번호' "$(call "$A" POST /api/orders "{$ITEMS,\"receiver\":{\"name\":\"방문시험\",\"phone\":\"010-5555-6666\",\"receiptMethod\":\"택배\"},\"agreed\":true,\"termsId\":$T,\"requestKey\":\"pk-$ID-0\",\"expectedFinalAmount\":$F}")"
check "받는 방법이 이상함"       400 '택배·방문수령' "$(call "$A" POST /api/orders "{$ITEMS,\"receiver\":{\"name\":\"방문시험\",\"phone\":\"010-5555-6666\",\"receiptMethod\":\"퀵\"},\"agreed\":true,\"termsId\":$T,\"requestKey\":\"pk-$ID-1\",\"expectedFinalAmount\":$F}")"
R=$(call "$A" POST /api/orders "{$ITEMS,\"receiver\":{\"name\":\"방문시험\",\"phone\":\"010-5555-6666\",\"zipcode\":\"\",\"roadAddress\":\"\",\"message\":\"토요일 오전\",\"receiptMethod\":\"방문수령\"},\"agreed\":true,\"termsId\":$T,\"requestKey\":\"pk-$ID-2\",\"expectedFinalAmount\":$F}")
check "방문수령 주문"            201 '"orderNo"' "$R"
NO=$(val "$R" orderNo)
same "주문: 방문수령·주소 없음·배송비 0" "방문수령|1|0|방문수령" "$(SQL "SELECT CONCAT(RECEIPT_METHOD, '|', ZIPCODE IS NULL AND ROAD_ADDRESS IS NULL, '|', DELIVERY_FEE + REMOTE_AREA_FEE, '|', FREE_SHIPPING_REASON) FROM ORDERS WHERE ORDER_NO = '$NO'")"
same "결제 전엔 적립예정 없음"   0 "$(SQL "SELECT COUNT(*) FROM POINT_HISTORY WHERE ORDER_NO = '$NO' AND POINT_TYPE = '적립예정'")"
TP=$(SQL "SELECT TOTAL_POINT FROM MEMBER WHERE MEMBER_ID = $M")
check "결제"                     200 '"orderNo"' "$(call "$A" POST /api/orders/$NO/pay '{"cardCompanyCode":"C03","installmentMonths":0,"idempotencyKey":"pk-'$NO'","simulateDecline":false}')"
same "배송: 방문수령·주소 없음"  "방문수령|1" "$(SQL "SELECT CONCAT(RECEIPT_METHOD, '|', ZIPCODE IS NULL) FROM SHIPMENT WHERE ORDER_NO = '$NO'")"
same "적립예정 1행 (금액·지급예정일·잔액 그대로)" "$EP|1|$TP" "$(SQL "SELECT CONCAT(POINT_AMOUNT, '|', PAY_SCHEDULED_DATE > NOW(), '|', BALANCE_AFTER) FROM POINT_HISTORY WHERE ORDER_NO = '$NO' AND POINT_TYPE = '적립예정'")"
same "회원 잔액 그대로"          "$TP" "$(SQL "SELECT TOTAL_POINT FROM MEMBER WHERE MEMBER_ID = $M")"
call "$A" POST /api/orders/$NO/pay '{"cardCompanyCode":"C03","installmentMonths":0,"idempotencyKey":"pk-'$NO'","simulateDecline":false}' > /dev/null
same "같은 결제 다시 → 1행"      1 "$(SQL "SELECT COUNT(*) FROM POINT_HISTORY WHERE ORDER_NO = '$NO' AND POINT_TYPE = '적립예정'")"
check "주문 상세 (주소 없음)"    200 '"zipcode":null' "$(call "$A" GET /api/orders/$NO)"

echo "----- 통과 $OK / 실패 $NG"
[ "$NG" = 0 ]

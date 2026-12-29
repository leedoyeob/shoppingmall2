#!/bin/bash
# 결제 vs 결제기한 자동취소가 겹칠 때 (C8, 2026-12-29). 백엔드가 local 프로필로 떠 있어야 함 (가짜 PG 승인 지연 개발 API를 씀)
# 사용법: bash tests/api/timeout_race_smoke.sh [주소]
#   ① 카드 결제가 PG 승인을 기다리는 동안 결제기한이 지나고 자동취소(PR_AUTO_CANCEL_UNPAID)가 돎
#      → 자동취소는 결제 행 잠금 뒤 '승인요청'을 보고 건너뜀 → 결제 완료 (돈 받고 주문이 취소되는 일 없음)
#   ② 기한이 이미 지난 주문: 결제는 PAY_EXPIRED로 막히고(PG까지 안 감) 자동취소가 취소함
#   자동취소는 DB 전체의 기한 지난 미결제 주문을 봄: 샘플에는 승인된 20261127-000005만 있어(건너뜀) 이 시험 주문만 바뀜
# 끝나면 PG 지연 0. 주문 1건이 결제돼 101-1 재고가 1 줄어듦 → tests/mysql/run.sh로 되돌림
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

J=$(mktemp); JADM=$(mktemp)
call "$JADM" GET /api/auth/csrf > /dev/null
alogin "$JADM" '{"adminId":"admin02","password":"admin1234!"}' > /dev/null
ID="tr$(date +%H%M%S)$RANDOM"; ID=${ID:0:16}
PHONE="010-$(printf %04d $((RANDOM % 10000)))-$(printf %04d $((RANDOM % 10000)))"
call "$J" GET /api/auth/csrf > /dev/null
CODE=$(call "$J" POST /api/auth/phone/send '{"phone":"'$PHONE'"}' | grep -o '"devCode":"[0-9]*"' | grep -o '[0-9]\{6\}')
call "$J" POST /api/auth/phone/verify '{"phone":"'$PHONE'","code":"'$CODE'"}' > /dev/null
TERMS=$(curl -s "$B/api/terms/signup" | grep -o '"termsId":[0-9]*' | cut -d: -f2 | paste -sd, -)
call "$J" POST /api/members '{"loginId":"'$ID'","password":"shop-test-77","memberName":"기한시험","memberPhone":"'$PHONE'","agreedTermsIds":['$TERMS']}' > /dev/null
call "$J" POST /api/auth/login '{"loginId":"'$ID'","password":"shop-test-77"}' > /dev/null
ITEMS='"items":[{"productId":101,"optionSeq":1,"quantity":1}],"usePoint":0'
ADDR='"receiver":{"name":"기한시험","phone":"010-7777-8888","zipcode":"06236","roadAddress":"서울 강남구 테헤란로 1"}'
order() {  # order 키 → 주문번호
  local s t f
  s=$(call "$J" POST /api/orders/sheet "{$ITEMS}")
  t=$(echo "$s" | sed '$d' | grep -o '"notice":{"termsId":[0-9]*' | grep -o '[0-9]*$')
  f=$(echo "$s" | sed '$d' | grep -o '"pricing":{[^}]*' | grep -o '"finalAmount":[0-9]*' | cut -d: -f2)
  val "$(call "$J" POST /api/orders "{$ITEMS,$ADDR,\"agreed\":true,\"termsId\":$t,\"requestKey\":\"tr-$1\",\"expectedFinalAmount\":$f}")" orderNo
}
autocancel() { SQL "CALL PR_AUTO_CANCEL_UNPAID(NULL, 1, @n); SELECT @n;" | tail -1; }   # (기준 시각 NULL = 지금, 주문마다 자기 트랜잭션)

# ── ① 승인 대기 중에 기한이 지나고 자동취소가 돎
N1=$(order "${ID}1")
same "① 주문 접수" "주문접수" "$(SQL "SELECT ORDER_STATUS FROM ORDERS WHERE ORDER_NO = '$N1'")"
call "$JADM" POST "/api/dev/fake-pg/approve-delay?millis=8000" > /dev/null
OUT=$(mktemp)
call "$J" POST /api/orders/$N1/pay '{"cardCompanyCode":"C03","installmentMonths":0,"idempotencyKey":"tr-'$N1'","simulateDecline":false}' > "$OUT" &
PAYPID=$!
for i in $(seq 25); do   # 결제 ①단계(승인요청 행)가 커밋될 때까지
  [ "$(SQL "SELECT COUNT(*) FROM PAYMENT_DETAIL D JOIN PAYMENT P ON P.PAYMENT_ID = D.PAYMENT_ID WHERE P.ORDER_NO = '$N1' AND D.APPROVAL_STATUS = '승인요청'")" = 1 ] && break
  sleep 0.2
done
# 기한 넘기기 → 자동취소 → 상태 읽기를 SQL 한 번에 (docker exec가 느려 여러 번 부르면 그새 PG 승인이 끝나 겹침을 못 봄, 12-29 전체 시험)
#   첫 칸 = 그 순간 아직 PG를 기다렸는지(승인요청), 둘째 = 기한이 지났는지, 셋째 = 자동취소 뒤 주문 상태
X1=$(SQL "UPDATE ORDERS SET ORDERED_AT = NOW() - INTERVAL 2 HOUR, PAYMENT_DUE_AT = NOW() - INTERVAL 1 MINUTE WHERE ORDER_NO = '$N1';
CALL PR_AUTO_CANCEL_UNPAID(NULL, 1, @n);
SELECT CONCAT((SELECT COUNT(*) FROM PAYMENT_DETAIL D JOIN PAYMENT P ON P.PAYMENT_ID = D.PAYMENT_ID WHERE P.ORDER_NO = '$N1' AND D.APPROVAL_STATUS = '승인요청'),
              '|', (PAYMENT_DUE_AT < NOW()) + 0, '|', ORDER_STATUS) FROM ORDERS WHERE ORDER_NO = '$N1';" | tail -1)
same "① PG 승인을 기다리는 동안 기한이 지나고 자동취소가 돌았지만 건너뜀 (승인요청 | 기한 지남 | 주문접수)" "1|1|주문접수" "$X1"
wait $PAYPID
call "$JADM" POST "/api/dev/fake-pg/approve-delay?millis=0" > /dev/null
R=$(cat "$OUT")
same "① 결제 응답 200" 200 "$(echo "$R" | tail -1)"
same "① 결제완료 · 상품준비중 (기한이 지났어도 이미 받은 승인은 마무리)" "결제완료|상품준비중" "$(SQL "SELECT CONCAT(P.PAY_STATUS, '|', O.ORDER_STATUS) FROM PAYMENT P JOIN ORDERS O ON O.ORDER_NO = P.ORDER_NO WHERE P.ORDER_NO = '$N1'")"
autocancel > /dev/null
same "① 결제 뒤 다시 자동취소가 돌아도 그대로" "상품준비중" "$(SQL "SELECT ORDER_STATUS FROM ORDERS WHERE ORDER_NO = '$N1'")"
same "① 재고는 한 번만 빠짐" "-1" "$(SQL "SELECT SUM(CHANGE_QTY) FROM PRODUCT_HISTORY WHERE ORDER_NO = '$N1' AND CHANGE_TYPE = '주문차감'")"

# ── ② 기한이 이미 지난 주문: 결제 막힘 → 자동취소
N2=$(order "${ID}2")
SQL "UPDATE ORDERS SET ORDERED_AT = NOW() - INTERVAL 2 HOUR, PAYMENT_DUE_AT = NOW() - INTERVAL 1 MINUTE WHERE ORDER_NO = '$N2'" > /dev/null
R=$(call "$J" POST /api/orders/$N2/pay '{"cardCompanyCode":"C03","installmentMonths":0,"idempotencyKey":"tr-'$N2'","simulateDecline":false}')
has "② 기한 지난 주문 결제 막힘" 'PAY_EXPIRED' "$R"
same "② PG까지 가지 않음 (결제 시도 행 없음)" 0 "$(SQL "SELECT COUNT(*) FROM PAYMENT_DETAIL D JOIN PAYMENT P ON P.PAYMENT_ID = D.PAYMENT_ID WHERE P.ORDER_NO = '$N2'")"
autocancel > /dev/null
same "② 자동취소: 주문취소 · 결제기한초과" "주문취소|결제기한초과" "$(SQL "SELECT CONCAT(ORDER_STATUS, '|', CANCEL_TYPE) FROM ORDERS WHERE ORDER_NO = '$N2'")"
same "② 주문이력에 자동취소" 1 "$(SQL "SELECT COUNT(*) FROM ORDER_HISTORY WHERE ORDER_NO = '$N2' AND AFTER_VALUE = '주문취소' AND REASON LIKE '결제기한초과%'")"

echo "통과 $OK / 실패 $NG"
rm -f "$J" "$J.body" "$JADM" "$JADM.body" "$OUT"
[ $NG -eq 0 ]

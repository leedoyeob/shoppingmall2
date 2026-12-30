#!/bin/bash
# 두 번 결제·두 번 환불 막기 + 로그인이 풀려도 기록이 남는지 (2026-12-30). 백엔드가 local 프로필로 떠 있어야 함
# 사용법: bash tests/api/pay_safety_smoke.sh [주소]
# 가짜 결제사가 '처리는 했는데 응답을 잃어버리는' 상황(/api/dev/fake-pg/lose-response)을 만들어 비회원 주문으로 확인:
#   ① 응답만 끊김 → 바로 조회해 결제완료  ② 조회도 안 됨 → 새 결제·취소를 막고 기다림 → 세션이 사라져도 정리 작업이 결제완료
#   ③ 다른 번호로 동시에 두 번 결제 → 한 번만  ④ 결제사에 없는 요청 → 실패로 풀려 다시 결제  ⑤ 환불 응답 끊김 → 한 번만 환불
#   ⑥ 남의 비회원 주문·풀린 세션으로 결제·취소·신청 못 함, 이상한 값도 500이 나지 않음
# 샘플 재고가 줄어든 채로 남음 → tests/mysql/run.sh로 되돌림
B=${1:-http://localhost:8081}
. "$(dirname "$0")/admin_login.sh"
G=$(mktemp); OK=0; NG=0
. "$(dirname "$0")/sql_helper.sh"   # SQL "…" (출력 잃어버림 다시 조회)
xsrf() { awk '$6 == "XSRF-TOKEN" { print $7 }' "$1" | tail -1; }
call() {  # call 쿠키파일 방법 경로 [본문]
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
same() {  # same 이름 기대값 실제값
  if [ "$2" = "$3" ]; then OK=$((OK+1)); echo "OK  $1 ($3)"; else NG=$((NG+1)); echo "NG  $1: 기대 [$2] 실제 [$3]"; fi
}
val() { echo "$1" | sed '$d' | grep -o "\"$2\":[^,}]*" | head -1 | cut -d: -f2- | tr -d '"'; }
devcode() { echo "$1" | grep -o '"devCode":"[0-9]*"' | grep -o '[0-9]\{6\}'; }
rnd() { printf %04d $((RANDOM % 10000)); }
RK="ps-$(date +%H%M%S)$RANDOM"
ADM=$(mktemp); call "$ADM" GET /api/auth/csrf > /dev/null
alogin "$ADM" '{"adminId":"admin02","password":"admin1234!"}' > /dev/null
lose() { call "$ADM" POST "/api/dev/fake-pg/lose-response?approve=$1&cancel=$2&lookup=$3" > /dev/null; }
recover() { call "$ADM" POST /api/dev/fake-pg/recover; }
pgcount() { call "$ADM" GET "/api/dev/fake-pg/count?orderNo=$1" | sed '$d' | grep -o '"approved":[0-9]*\|"canceled":[0-9]*' | sort | cut -d: -f2 | paste -sd'|' -; }   # 승인|취소
state() { SQL "SELECT CONCAT(O.ORDER_STATUS, '|', P.PAY_STATUS) FROM ORDERS O JOIN PAYMENT P ON P.ORDER_NO = O.ORDER_NO WHERE O.ORDER_NO = '$1'"; }
pay() { call "$1" POST /api/guest/orders/$2/pay '{"cardCompanyCode":"C03","installmentMonths":0,"idempotencyKey":"'$RK-$3'","simulateDecline":'${4:-false}'}'; }
N=0
guest_order() {  # guest_order 쿠키파일 → NO, PHONE (인증하고 바로구매 주문)
  local j=$1 s t f code it='"items":[{"productId":105,"optionSeq":1,"quantity":1}]'
  N=$((N+1)); PHONE="010-$(rnd)-$(rnd)"
  call "$j" GET /api/auth/csrf > /dev/null
  code=$(devcode "$(call "$j" POST /api/guest/phone/send '{"phone":"'$PHONE'"}')")
  call "$j" POST /api/guest/phone/verify '{"phone":"'$PHONE'","code":"'$code'"}' > /dev/null
  s=$(call "$j" POST /api/guest/orders/sheet "{$it,\"zipcode\":\"06236\"}")
  t=$(echo "$s" | sed '$d' | grep -o '"notice":{"termsId":[0-9]*' | grep -o '[0-9]*$')
  f=$(echo "$s" | sed '$d' | grep -o '"pricing":{[^}]*' | grep -o '"finalAmount":[0-9]*' | cut -d: -f2)
  NO=$(val "$(call "$j" POST /api/guest/orders "{$it,\"orderer\":{\"name\":\"결제안전\",\"phone\":\"$PHONE\",\"email\":\"guest@example.com\"},\"receiver\":{\"name\":\"결제안전\",\"phone\":\"010-7777-8888\",\"zipcode\":\"06236\",\"roadAddress\":\"서울 강남구 테헤란로 1\"},\"agreed\":true,\"termsId\":$t,\"requestKey\":\"$RK-o$N\",\"expectedFinalAmount\":$f}")" orderNo)
}
lose 0 0 0

# ① 승인 응답만 끊김 → 같은 번호로 조회 → 결제완료, 결제사 승인은 한 번
guest_order "$G"; A=$NO
lose 1 0 0
check "① 응답이 끊겨도 조회해서 결제완료" 200 '"paid":true' "$(pay "$G" $A a1)"
same "   결제사 승인 1번·취소 0번" "1|0" "$(pgcount $A)"
check "   같은 번호로 다시 보내도 그대로" 200 '"paid":true' "$(pay "$G" $A a1)"
check "   새 번호로 다시 눌러도 그대로" 200 '"paid":true' "$(pay "$G" $A a2)"
same "   여전히 승인 1번" "1|0" "$(pgcount $A)"

# ② 조회도 안 됨 → 기다림 → 세션이 사라져도 결제완료
guest_order "$G"; C=$NO; CP=$PHONE
lose 1 0 1
check "② 결과를 모르면 '확인 중'" 409 PAY_CHECKING "$(pay "$G" $C c1)"
same "   실패로 적지 않음" "승인요청" "$(SQL "SELECT APPROVAL_STATUS FROM PAYMENT_DETAIL WHERE IDEMPOTENCY_KEY = '$RK-c1'")"
check "   새 번호로 또 결제 못 함" 409 PAY_CHECKING "$(pay "$G" $C c2)"
check "   같은 번호는 확인 중이라고만 답함" 200 '"paid":false,"checking":true' "$(pay "$G" $C c1)"
check "   확인 중에는 주문 취소 못 함" 409 PAY_PENDING "$(call "$G" POST /api/guest/orders/$C/cancel)"
check "   주문 상세에 확인 중" 200 '"payChecking":true' "$(call "$G" GET /api/guest/orders/$C)"
: > "$G"; call "$G" GET /api/auth/csrf > /dev/null   # 세션이 풀림 (쿠키 사라짐 = 서버를 다시 켠 것과 같음)
check "   세션이 풀리면 결제 못 함" 401 GUEST_AUTH_REQUIRED "$(pay "$G" $C c3)"
same "   풀린 세션으로 만든 결제 기록 없음" 0 "$(SQL "SELECT COUNT(*) FROM PAYMENT_DETAIL WHERE IDEMPOTENCY_KEY = '$RK-c3'")"
check "   정리 작업이 결제사에 물어 마저 처리" 200 '"approved":1' "$(recover)"
same "   세션 없이도 결제완료" "상품준비중|결제완료" "$(state $C)"
same "   결제사 승인 1번·취소 0번" "1|0" "$(pgcount $C)"
CODE=$(devcode "$(call "$G" POST /api/guest/lookup/send '{"orderNo":"'$C'","phone":"'$CP'"}')")
check "   휴대폰 인증으로 다시 조회" 200 "$C" "$(call "$G" POST /api/guest/lookup/verify '{"orderNo":"'$C'","phone":"'$CP'","code":"'$CODE'"}')"
check "   결제 기록이 그대로 보임" 200 '"payStatus":"결제완료".*"payChecking":false' "$(call "$G" GET /api/guest/orders/$C)"

# ③ 창 두 개에서 동시에 결제 (번호가 다름)
guest_order "$G"; D=$NO
call "$ADM" POST "/api/dev/fake-pg/approve-delay?millis=1000" > /dev/null
T=$(mktemp -d); cp "$G" "$T/g2"
pay "$G" $D d1 > "$T/1" & pay "$T/g2" $D d2 > "$T/2" & wait
call "$ADM" POST "/api/dev/fake-pg/approve-delay?millis=0" > /dev/null
same "③ 동시에 두 번 → 하나만 성공" "200 409" "$(printf '%s\n%s\n' "$(tail -1 "$T/1")" "$(tail -1 "$T/2")" | sort | paste -sd' ')"
same "   결제사 승인 1번·취소 0번" "1|0" "$(pgcount $D)"
same "   결제완료" "상품준비중|결제완료" "$(state $D)"

# ④ 요청이 결제사에 없음 (거절 응답이 끊긴 것과 같음) → 실패로 풀리고 다시 결제
guest_order "$G"; E=$NO
check "④ 거절되면 다시 결제할 수 있음" 409 PAY_DECLINED "$(pay "$G" $E e1 true)"
PID=$(SQL "SELECT PAYMENT_ID FROM PAYMENT WHERE ORDER_NO = '$E'")
SQL "INSERT INTO PAYMENT_DETAIL (PAYMENT_ID, IDEMPOTENCY_KEY, PAY_PURPOSE, PAY_METHOD, PAY_AMOUNT, REQUEST_IP, APPROVAL_STATUS, PG_PROVIDER, CARD_COMPANY_CODE, INSTALLMENT_MONTHS, INTEREST_FREE_YN) SELECT PAYMENT_ID, '$RK-e2', PAY_PURPOSE, PAY_METHOD, PAY_AMOUNT, REQUEST_IP, '승인요청', PG_PROVIDER, CARD_COMPANY_CODE, INSTALLMENT_MONTHS, INTEREST_FREE_YN FROM PAYMENT_DETAIL WHERE IDEMPOTENCY_KEY = '$RK-e1'" > /dev/null
check "   서버가 꺼져 남은 요청: 새 결제 막힘" 409 PAY_CHECKING "$(pay "$G" $E e3)"
check "   정리 작업: 결제사에 없음 → 실패" 200 '"failed":1' "$(recover)"
same "   이유가 남음" "실패|시간초과" "$(SQL "SELECT CONCAT(APPROVAL_STATUS, '|', FAIL_TYPE) FROM PAYMENT_DETAIL WHERE IDEMPOTENCY_KEY = '$RK-e2'")"
check "   이제 다시 결제됨" 200 '"paid":true' "$(pay "$G" $E e4)"
same "   결제사 승인 1번" "1|0" "$(pgcount $E)"

# ⑤ 환불 응답 끊김
lose 0 1 1
R=$(call "$G" POST /api/guest/orders/$E/cancel-request '{"lines":[{"orderCode":1,"qty":1}],"reasonDetail":"시험"}')
check "⑤ 환불 결과를 모르면 완료라고 하지 않음" 200 '"refunded":false' "$R"
PC=$(SQL "SELECT C.PAYMENT_CANCEL_ID FROM PAYMENT_CANCEL C JOIN PAYMENT_DETAIL D ON D.PAYMENT_DETAIL_ID = C.PAYMENT_DETAIL_ID WHERE D.IDEMPOTENCY_KEY = '$RK-e4'")
same "   실패가 아니라 요청으로 남음" "요청" "$(SQL "SELECT CANCEL_STATUS FROM PAYMENT_CANCEL WHERE PAYMENT_CANCEL_ID = $PC")"
check "   관리자도 다시 환불 못 함" 409 REFUND_NOT_RETRYABLE "$(call "$ADM" POST /api/admin/refunds/$PC/retry)"
check "   정리 작업이 완료로 적음" 200 '"refunded":1' "$(recover)"
same "   환불 완료·결제취소" "완료|결제취소" "$(SQL "SELECT CONCAT(C.CANCEL_STATUS, '|', P.PAY_STATUS) FROM PAYMENT_CANCEL C JOIN PAYMENT_DETAIL D ON D.PAYMENT_DETAIL_ID = C.PAYMENT_DETAIL_ID JOIN PAYMENT P ON P.PAYMENT_ID = D.PAYMENT_ID WHERE C.PAYMENT_CANCEL_ID = $PC")"
same "   결제사 승인 1번·취소 1번" "1|1" "$(pgcount $E)"
recover > /dev/null
same "   정리를 또 돌려도 취소 1번" "1|1" "$(pgcount $E)"

# ⑥ 남의 비회원 주문 · 이상한 값 (자기 주문에 대해: 인증된 상태라 안쪽까지 들어감)
BEFORE=$NG; X=$(mktemp); guest_order "$X"; F=$NO
for p in pay pay/deposit pay/change-method pay/fake-deposit cancel cancel-request return-request confirm refund-account claims/1/withdraw claims/1/fee-pay inquiries; do
  R=$(call "$X" POST /api/guest/orders/$D/$p '{"cardCompanyCode":"C03","installmentMonths":0,"idempotencyKey":"'$RK'-x","method":"무통장입금","depositorName":"가","lines":[{"orderCode":1,"qty":1}],"type":"반품","reasonType":"단순변심","feeMethod":"환불금차감","bankCode":"004","accountNo":"1234567890","holderName":"가","title":"가","content":"가나다라마바사아자차"}')
  C2=$(echo "$R" | tail -1); case $C2 in 400|401|403|404) OK=$((OK+1));; *) NG=$((NG+1)); echo "NG  ⑥ 남의 주문 $p → $C2 ${R:0:200}";; esac
done
same "⑥ 다른 비회원이 남의 주문에 할 수 있는 일" 0 "$((NG - BEFORE))"
same "   남의 주문 그대로" "상품준비중|결제완료" "$(state $D)"
BADN=0; CNT=0
for p in pay pay/deposit cancel-request cancel-request/preview return-request return-request/preview refund-account refund-account/verify claims/999999999999/withdraw claims/1/fee-pay claims/-1/fee-pay inquiries; do
  for b in '{}' '[]' 'null' '{"lines":[null]}' '{"lines":[{"orderCode":99999,"qty":2147483647}],"type":"반품","reasonType":"x","feeMethod":"x"}' '{"cardCompanyCode":"없음","installmentMonths":0,"idempotencyKey":"'$RK'-b'$RANDOM'"}' '{"method":"가상계좌","bankCode":"ZZZ","depositorName":"가","idempotencyKey":"'$RK'-v'$RANDOM'"}' '{"bankCode":"000","accountNo":"abc","holderName":"가","code":"x","title":null,"content":"😀"}'; do
    R=$(call "$X" POST /api/guest/orders/$F/$p "$b"); CNT=$((CNT+1))
    case $(echo "$R" | tail -1) in 5*) BADN=$((BADN+1)); echo "    500: $p $b ${R:0:160}";; esac
  done
done
for b in '{}' 'null' '{"name":"가","phone":"x","zipcode":"1","roadAddress":"가"}'; do
  R=$(call "$X" PUT /api/guest/orders/$F/claims/1/pickup "$b"); CNT=$((CNT+1)); case $(echo "$R" | tail -1) in 5*) BADN=$((BADN+1)); echo "    500: pickup $b";; esac
done
same "   이상한 값 $CNT건 → 서버 오류" 0 "$BADN"

lose 0 0 0; rm -rf "$T" "$G" "$X" "$ADM" "$G.body" "$X.body" "$ADM.body"
echo "----- 통과 $OK / 실패 $NG"
[ $NG -eq 0 ]

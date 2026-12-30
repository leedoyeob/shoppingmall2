#!/bin/bash
# 남의 주문 접근 막힘 시험 (2026-12-21). 백엔드가 local 프로필로 떠 있어야 함
# 사용법: bash tests/api/idor_smoke.sh [주소]
# 회원 A가 결제까지 한 주문 하나 → 회원 B · 로그인 안 한 사람 · 비회원 조회 인증 없는 사람이
#   회원용(/api/orders/…) · 비회원용(/api/guest/orders/…) 주소를 모두 불러 봄 → 하나도 성공하면 안 됨
# → A의 주문 상태·결제·환불 계좌가 그대로인지 · A 본인은 여전히 볼 수 있는지
# 관리자 주소: 회원·로그인 안 한 사람은 401 · 처리 권한 없는 관리자(admin01)는 403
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
check() {
  local name=$1 want=$2 grepfor=$3 out=$4
  local code=$(echo "$out" | tail -1) body=$(echo "$out" | sed '$d')
  if [ "$code" = "$want" ] && echo "$body" | grep -q -- "$grepfor"; then OK=$((OK+1)); echo "OK  $name"
  else NG=$((NG+1)); echo "NG  $name  (상태 $code, 기대 $want/$grepfor) ${body:0:300}"; fi
}
denied() {  # denied 이름 출력 → 2xx가 아니면 통과 (막힌 이유는 404·401·403·400 등)
  local code=$(echo "$2" | tail -1)
  if [ "${code:0:1}" != "2" ]; then OK=$((OK+1)); echo "OK  $1 ($code)"
  else NG=$((NG+1)); echo "NG  $1: 성공해 버림 ($code) $(echo "$2" | sed '$d' | head -c 200)"; fi
}
same() { if [ "$2" = "$3" ]; then OK=$((OK+1)); echo "OK  $1 ($3)"; else NG=$((NG+1)); echo "NG  $1: 기대 [$2] 실제 [$3]"; fi; }
val() { echo "$1" | sed '$d' | grep -o "\"$2\":[^,}]*" | head -1 | cut -d: -f2- | tr -d '"'; }
signup() {  # signup 쿠키파일 아이디 → 가입·로그인
  local j=$1 id=$2 phone code terms
  phone="010-$(printf %04d $((RANDOM % 10000)))-$(printf %04d $((RANDOM % 10000)))"
  call "$j" GET /api/auth/csrf > /dev/null
  code=$(call "$j" POST /api/auth/phone/send '{"phone":"'$phone'"}' | grep -o '"devCode":"[0-9]*"' | grep -o '[0-9]\{6\}')
  call "$j" POST /api/auth/phone/verify '{"phone":"'$phone'","code":"'$code'"}' > /dev/null
  terms=$(curl -s "$B/api/terms/signup" | grep -o '"termsId":[0-9]*' | cut -d: -f2 | paste -sd, -)
  call "$j" POST /api/members '{"loginId":"'$id'","password":"shop-test-77","memberName":"접근시험","memberPhone":"'$phone'","agreedTermsIds":['$terms']}' > /dev/null
  call "$j" POST /api/auth/login '{"loginId":"'$id'","password":"shop-test-77"}' > /dev/null
}

ID="i$(date +%H%M%S)$RANDOM"; ID=${ID:0:16}
JA=$(mktemp); JB=$(mktemp); JG=$(mktemp); JL=$(mktemp)
signup "$JA" "${ID}a"; signup "$JB" "${ID}b"
call "$JG" GET /api/auth/csrf > /dev/null
call "$JL" GET /api/auth/csrf > /dev/null
alogin "$JL" '{"adminId":"admin01","password":"admin1234!"}' > /dev/null   # 주문 조회·배송 처리·통계 조회만

# A의 주문: 티셔츠 101 ×1, 카드 결제
ITEMS='"items":[{"productId":101,"optionSeq":1,"quantity":1}],"usePoint":0'
ADDR='"receiver":{"name":"접근시험","phone":"010-7777-8888","zipcode":"06236","roadAddress":"서울 강남구 테헤란로 1"}'
S=$(call "$JA" POST /api/orders/sheet "{$ITEMS}")
T=$(echo "$S" | sed '$d' | grep -o '"notice":{"termsId":[0-9]*' | grep -o '[0-9]*$')
F=$(echo "$S" | sed '$d' | grep -o '"pricing":{[^}]*' | grep -o '"finalAmount":[0-9]*' | cut -d: -f2)
R=$(call "$JA" POST /api/orders "{$ITEMS,$ADDR,\"agreed\":true,\"termsId\":$T,\"requestKey\":\"idor-$ID\",\"expectedFinalAmount\":$F}")
NO=$(val "$R" orderNo)
[ -z "$NO" ] && { echo "주문 못 만듦: $R"; exit 1; }
call "$JA" POST /api/orders/$NO/pay '{"cardCompanyCode":"C03","installmentMonths":0,"idempotencyKey":"idor-'$ID'","simulateDecline":false}' > /dev/null
same "A의 주문 결제됨 (바로 상품준비중)" "상품준비중" "$(SQL "SELECT ORDER_STATUS FROM ORDERS WHERE ORDER_NO = '$NO'")"
BEFORE=$(SQL "SELECT CONCAT_WS('|', ORDER_STATUS, FINAL_AMOUNT, (SELECT COUNT(*) FROM PAYMENT_CANCEL C JOIN PAYMENT_DETAIL D ON D.PAYMENT_DETAIL_ID = C.PAYMENT_DETAIL_ID JOIN PAYMENT P ON P.PAYMENT_ID = D.PAYMENT_ID WHERE P.ORDER_NO = '$NO'), (SELECT COUNT(*) FROM CLAIM L WHERE L.ORDER_NO = '$NO'), (SELECT COUNT(*) FROM REFUND_ACCOUNT A JOIN PAYMENT_CANCEL C ON C.PAYMENT_CANCEL_ID = A.PAYMENT_CANCEL_ID JOIN PAYMENT_DETAIL D ON D.PAYMENT_DETAIL_ID = C.PAYMENT_DETAIL_ID JOIN PAYMENT P ON P.PAYMENT_ID = D.PAYMENT_ID WHERE P.ORDER_NO = '$NO')) FROM ORDERS WHERE ORDER_NO = '$NO'")
# 조회가 실패하면 앞뒤 오류 문구가 같아 통과해 버림 → 값 다섯 개가 제대로 나왔는지 먼저 봄 (2026-12-30)
case "$BEFORE" in *ERROR*|"") same "  비교할 값 조회됨" "상태|금액|0|0|0" "$BEFORE";; *\|*\|*\|*\|*) same "  비교할 값 조회됨" 1 1;; *) same "  비교할 값 조회됨" "상태|금액|0|0|0" "$BEFORE";; esac

ACC='{"bankCode":"004","accountNo":"1234567890123","holderName":"접근시험"}'
CANCEL='{"lines":[{"orderCode":1,"quantity":1}],"reasonType":"단순변심","reason":"남의 주문 취소 시도"}'
RET='{"type":"반품","reasonType":"단순변심","reason":"x","lines":[{"orderCode":1,"quantity":1}]}'
for who in B G; do
  j=$([ $who = B ] && echo "$JB" || echo "$JG"); name=$([ $who = B ] && echo "회원 B" || echo "로그인 안 함")
  for pre in /api/orders /api/guest/orders; do
    denied "$name $pre 보기" "$(call "$j" GET $pre/$NO)"
    denied "$name $pre 교환 옵션" "$(call "$j" GET $pre/$NO/lines/1/exchange-options)"
    denied "$name $pre 결제" "$(call "$j" POST $pre/$NO/pay '{"cardCompanyCode":"C03","installmentMonths":0,"idempotencyKey":"x'$who$RANDOM'","simulateDecline":false}')"
    denied "$name $pre 결제수단 바꾸기" "$(call "$j" POST $pre/$NO/pay/change-method '{"method":"무통장입금"}')"
    denied "$name $pre 무통장 발급" "$(call "$j" POST $pre/$NO/pay/deposit '{"method":"무통장입금","depositorName":"x"}')"
    denied "$name $pre 가짜 입금" "$(call "$j" POST $pre/$NO/pay/fake-deposit '{}')"
    denied "$name $pre 취소" "$(call "$j" POST $pre/$NO/cancel "$CANCEL")"
    denied "$name $pre 취소 미리보기" "$(call "$j" POST $pre/$NO/cancel-request/preview "$CANCEL")"
    denied "$name $pre 취소 신청" "$(call "$j" POST $pre/$NO/cancel-request "$CANCEL")"
    denied "$name $pre 구매확정" "$(call "$j" POST $pre/$NO/confirm)"
    denied "$name $pre 반품 미리보기" "$(call "$j" POST $pre/$NO/return-request/preview "$RET")"
    denied "$name $pre 반품 신청" "$(call "$j" POST $pre/$NO/return-request "$RET")"
    denied "$name $pre 환불 계좌" "$(call "$j" POST $pre/$NO/refund-account "$ACC")"
    denied "$name $pre 환불 계좌 확인" "$(call "$j" POST $pre/$NO/refund-account/verify '{"code":"0000"}')"
    denied "$name $pre 신청 철회" "$(call "$j" POST $pre/$NO/claims/1/withdraw)"
  done
  denied "$name 남의 주문으로 문의" "$(call "$j" POST /api/inquiries '{"consultType":"주문","orderNo":"'$NO'","content":"남의 주문 문의"}')"
done
AFTER=$(SQL "SELECT CONCAT_WS('|', ORDER_STATUS, FINAL_AMOUNT, (SELECT COUNT(*) FROM PAYMENT_CANCEL C JOIN PAYMENT_DETAIL D ON D.PAYMENT_DETAIL_ID = C.PAYMENT_DETAIL_ID JOIN PAYMENT P ON P.PAYMENT_ID = D.PAYMENT_ID WHERE P.ORDER_NO = '$NO'), (SELECT COUNT(*) FROM CLAIM L WHERE L.ORDER_NO = '$NO'), (SELECT COUNT(*) FROM REFUND_ACCOUNT A JOIN PAYMENT_CANCEL C ON C.PAYMENT_CANCEL_ID = A.PAYMENT_CANCEL_ID JOIN PAYMENT_DETAIL D ON D.PAYMENT_DETAIL_ID = C.PAYMENT_DETAIL_ID JOIN PAYMENT P ON P.PAYMENT_ID = D.PAYMENT_ID WHERE P.ORDER_NO = '$NO')) FROM ORDERS WHERE ORDER_NO = '$NO'")
same "A의 주문 그대로 (상태|금액|결제취소|신청|환불계좌)" "$BEFORE" "$AFTER"
check "A 본인은 볼 수 있음" 200 "\"orderNo\":\"$NO\"" "$(call "$JA" GET /api/orders/$NO)"
check "B의 주문 목록엔 없음" 200 '' "$(call "$JB" GET /api/orders)"
same "  B 목록에 A 주문번호 없음" 0 "$(call "$JB" GET /api/orders | grep -c "$NO")"

# 관리자 주소
check "회원이 관리자 주문 보기" 401 LOGIN_REQUIRED "$(call "$JB" GET /api/admin/orders/$NO)"
check "로그인 안 하고 관리자 회원 목록" 401 LOGIN_REQUIRED "$(call "$JG" GET /api/admin/members)"
check "처리 권한 없는 관리자(admin01)가 쿠폰 만들기" 403 '' "$(call "$JL" POST /api/admin/coupons '{"couponName":"x"}')"
check "처리 권한 없는 관리자(admin01)가 회원 적립금" 403 '' "$(call "$JL" POST /api/admin/members/1/points '{"amount":1000,"reason":"x"}')"
check "처리 권한 없는 관리자(admin01)가 관리자 계정 보기" 403 '' "$(call "$JL" GET /api/admin/admins)"
check "admin01은 주문 조회는 됨" 200 "\"orderNo\":\"$NO\"" "$(call "$JL" GET /api/admin/orders/$NO)"

# CSRF: 토큰 없이 쓰기 요청
printf "%s" "$CANCEL" > "$JA.body"
check "CSRF 토큰 없이 A가 취소" 403 FORBIDDEN "$(curl -s -b "$JA" -X POST -H 'Content-Type: application/json; charset=UTF-8' --data-binary "@$JA.body" -w '\n%{http_code}' "$B/api/orders/$NO/cancel")"

# 정리: A 주문 취소 신청 (상품준비중이라 신청으로, 재고는 다음 시험의 reset_stock.sh가 되돌림)
call "$JA" POST /api/orders/$NO/cancel-request "$CANCEL" > /dev/null
rm -f "$JA"* "$JB"* "$JG"* "$JL"*
echo "----- 통과 $OK / 실패 $NG"
[ $NG -eq 0 ]

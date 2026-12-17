#!/bin/bash
# 간편결제·찜 API 흐름 시험 (2026-12-08). 백엔드가 local 프로필로 떠 있어야 함 (샘플 관리자 비밀번호 admin1234!)
# 사용법: bash tests/api/easypay_smoke.sh [주소]
# 간편결제: 값 확인(모르는 결제사·카드사 없음) → 거절 시험(실패 행) → 결제(카드 칸 비움) → 주문 상세 표시 → 결제 뒤 취소 환불
# 찜: 로그인 필요 → 찜·두 번 눌러도 한 행 → 번호·목록 → 판매 안 하는 상품 막음 → 풀기
B=${1:-http://localhost:8081}
A=$(mktemp); OK=0; NG=0
SQL() { docker exec ${MYSQL_C:-mysql84} mysql -uroot -proot --default-character-set=utf8mb4 -N shop -e "$1" 2>&1 | grep -v "Using a password"; }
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
ADDR='"receiver":{"name":"마이시험","phone":"010-7777-8888","zipcode":"06236","roadAddress":"서울 강남구 테헤란로 1"}'
order() {  # order 요청키 본문(items 등) → 주문번호 (결제 전)
  local s t f
  s=$(call "$A" POST /api/orders/sheet "{$2}")
  t=$(echo "$s" | sed '$d' | grep -o '"notice":{"termsId":[0-9]*' | grep -o '[0-9]*$')
  f=$(echo "$s" | sed '$d' | grep -o '"pricing":{[^}]*' | grep -o '"finalAmount":[0-9]*' | cut -d: -f2)
  val "$(call "$A" POST /api/orders "{$2,$ADDR,\"agreed\":true,\"termsId\":$t,\"requestKey\":\"mp-$ID-$1\",\"expectedFinalAmount\":$f}")" orderNo
}
pay() { call "$A" POST /api/orders/$1/pay '{"cardCompanyCode":"C03","installmentMonths":0,"idempotencyKey":"cf-'$ID'-'$1'","simulateDecline":false}' > /dev/null; }
signup() {  # signup 쿠키파일 아이디 → 가입·로그인
  local j=$1 id=$2 phone code terms
  phone="010-$(printf %04d $((RANDOM % 10000)))-$(printf %04d $((RANDOM % 10000)))"
  call "$j" GET /api/auth/csrf > /dev/null
  code=$(call "$j" POST /api/auth/phone/send '{"phone":"'$phone'"}' | grep -o '"devCode":"[0-9]*"' | grep -o '[0-9]\{6\}')
  call "$j" POST /api/auth/phone/verify '{"phone":"'$phone'","code":"'$code'"}' > /dev/null
  terms=$(curl -s "$B/api/terms/signup" | grep -o '"termsId":[0-9]*' | cut -d: -f2 | paste -sd, -)
  call "$j" POST /api/members '{"loginId":"'$id'","password":"abcd1234","memberName":"마이시험","memberPhone":"'$phone'","agreedTermsIds":['$terms']}' > /dev/null
  call "$j" POST /api/auth/login '{"loginId":"'$id'","password":"abcd1234"}' > /dev/null
}
TN() { echo "$1$(date +%H%M%S)$(printf %05d $RANDOM)"; }
MID() { SQL "SELECT MEMBER_ID FROM MEMBER WHERE LOGIN_ID = '$1'"; }
BAL() { SQL "SELECT IFNULL(SUM(POINT_AMOUNT), 0) FROM POINT_HISTORY WHERE MEMBER_ID = $1 AND POINT_TYPE <> '적립예정'"; }

ID="e$(date +%H%M%S)$RANDOM"; ID=${ID:0:20}
signup "$A" "$ID"; M=$(MID "$ID")
read P S <<< "$(SQL "SELECT O.PRODUCT_ID, O.OPTION_SEQ FROM PRODUCT_OPTION O JOIN PRODUCT P ON P.PRODUCT_ID = O.PRODUCT_ID
                     WHERE P.PRODUCT_STATUS = '판매중' AND P.SALE_TYPE = '판매' AND O.OPTION_STATUS = '판매중' AND O.STOCK_QTY > 5 ORDER BY O.PRODUCT_ID LIMIT 1")"
ITEMS='"items":[{"productId":'$P',"optionSeq":'$S',"quantity":1}]'',"usePoint":0'
PD() { SQL "SELECT CONCAT_WS('|', PAY_METHOD, IFNULL(EASY_PAY_PROVIDER, '-'), IFNULL(CARD_COMPANY_CODE, '-'), IFNULL(INSTALLMENT_MONTHS, '-'), IFNULL(INTEREST_FREE_YN, '-'), IFNULL(MASKED_CARD_NO, '-'), APPROVAL_STATUS)
             FROM PAYMENT_DETAIL D JOIN PAYMENT Y ON Y.PAYMENT_ID = D.PAYMENT_ID WHERE Y.ORDER_NO = '$1' AND D.PAY_PURPOSE = '주문결제' ORDER BY D.PAYMENT_DETAIL_ID"; }
EP() { echo '{"cardCompanyCode":'$1',"installmentMonths":0,"idempotencyKey":"ep-'$ID'-'$2'","simulateDecline":'$3',"easyPayProvider":'$4'}'; }

# ── 간편결제
NO=$(order 1 "$ITEMS")
check "주문 접수"                        200 '' "$(call "$A" GET /api/orders/$NO)"
check "모르는 간편결제사"                400 '쓸 수 없는 간편결제' "$(call "$A" POST /api/orders/$NO/pay "$(EP null x1 false '"페이코"')")"
check "카드사도 간편결제도 없음"         400 '카드사를 골라' "$(call "$A" POST /api/orders/$NO/pay "$(EP null x2 false null)")"
check "간편결제 거절 (시험)"             409 '간편결제 한도' "$(call "$A" POST /api/orders/$NO/pay "$(EP null p1 true '"네이버페이"')")"
same  "  실패 행: 간편결제·네이버페이·카드 칸 비움" '간편결제|네이버페이|-|-|-|-|실패' "$(PD $NO | head -1)"
check "카카오페이로 결제"                200 '"paid":true' "$(call "$A" POST /api/orders/$NO/pay "$(EP '"C01"' p2 false '"카카오페이"')")"
same  "  승인 행: 카드사를 보내도 간편결제면 비움" '간편결제|카카오페이|-|-|-|-|승인' "$(PD $NO | tail -1)"
same  "  결제완료"                       결제완료 "$(SQL "SELECT PAY_STATUS FROM PAYMENT WHERE ORDER_NO = '$NO'")"
check "주문 상세: 결제수단 간편결제·카카오페이" 200 '"payMethod":"간편결제","cardName":"카카오페이","maskedCardNo":null' "$(call "$A" GET /api/orders/$NO)"
check "결제 뒤 취소 → 환불"              200 '"refunded":true' "$(call "$A" POST /api/orders/$NO/cancel-request '{"lines":[{"orderCode":1,"qty":1}],"reasonDetail":"간편결제 취소 시험"}')"
same  "  결제취소"                       결제취소 "$(SQL "SELECT PAY_STATUS FROM PAYMENT WHERE ORDER_NO = '$NO'")"

NO2=$(order 2 "$ITEMS")
check "카드 결제는 그대로 (할부 3개월)"  200 '"paid":true' "$(call "$A" POST /api/orders/$NO2/pay '{"cardCompanyCode":"C02","installmentMonths":3,"idempotencyKey":"ep-'$ID'-c1","simulateDecline":false}')"
same  "  카드 행: 간편결제사 비움·할부 3"  '카드|-|C02|3|N' "$(PD $NO2 | cut -d'|' -f1-5)"
check "토스페이 (이미 결제된 주문)"      200 '"paid":true' "$(call "$A" POST /api/orders/$NO2/pay "$(EP null t1 false '"토스페이"')")"
same  "  새 결제 행 안 생김"             1 "$(PD $NO2 | wc -l | tr -d ' ')"

# ── 찜
N=$(mktemp); call "$N" GET /api/auth/csrf > /dev/null
check "비로그인 찜 막음"                 401 LOGIN_REQUIRED "$(call "$N" PUT /api/wishes/$P)"
check "처음엔 찜 없음"                   200 '^\[\]$' "$(call "$A" GET /api/wishes/ids)"
check "찜"                               200 '"wished":true' "$(call "$A" PUT /api/wishes/$P)"
check "다시 눌러도 찜"                   200 '"wished":true' "$(call "$A" PUT /api/wishes/$P)"
same  "  한 행"                          1 "$(SQL "SELECT COUNT(*) FROM INTEREST WHERE MEMBER_ID = $M AND INTEREST_TYPE = '찜'")"
same  "  만든사람"                       "member:$M" "$(SQL "SELECT CREATED_BY FROM INTEREST WHERE MEMBER_ID = $M AND INTEREST_TYPE = '찜'")"
check "찜 번호"                          200 "^\[$P\]$" "$(call "$A" GET /api/wishes/ids)"
check "찜 목록 (상품 카드)"              200 "\"productId\":$P,\"productName\"" "$(call "$A" GET /api/wishes)"
check "없는 상품"                        404 PRODUCT_NOT_FOUND "$(call "$A" PUT /api/wishes/99999999)"
STOP=$(SQL "SELECT PRODUCT_ID FROM PRODUCT WHERE PRODUCT_STATUS = '판매중지' LIMIT 1")
if [ -n "$STOP" ]; then check "판매중지 상품" 404 PRODUCT_NOT_FOUND "$(call "$A" PUT /api/wishes/$STOP)"; fi
check "찜 풀기"                          200 '"wished":false' "$(call "$A" DELETE /api/wishes/$P)"
check "  목록 비었음"                    200 '^\[\]$' "$(call "$A" GET /api/wishes)"
check "없는 찜 풀기도 괜찮음"            200 '"wished":false' "$(call "$A" DELETE /api/wishes/$P)"

rm -f "$A" "$A.body" "$N" "$N.body"
echo "== $OK 통과, $NG 실패"
[ $NG -eq 0 ]

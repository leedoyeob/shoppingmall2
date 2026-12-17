#!/bin/bash
# 반품·교환 더하기 시험 (2026-12-12): 사진 첨부·사진 보기 권한, 배송비 따로 결제(승인 전 결제·철회/거절 때 돌려줌), 회수지 바꾸기·다시 회수
# 사용법: bash tests/api/return_extra_smoke.sh [주소]. 백엔드가 local 프로필로 떠 있어야 함 (샘플 관리자 비밀번호 admin1234!)
# 샘플 재고가 줄어든 채로 남음 (보낸 주문) → tests/mysql/run.sh로 되돌림
B=${1:-http://localhost:8081}
. "$(dirname "$0")/admin_login.sh"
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
ADDR='"receiver":{"name":"반품시험","phone":"010-7777-9999","zipcode":"06236","roadAddress":"서울 강남구 테헤란로 1"}'
order() {  # order 요청키 본문(items 등) → 주문번호 (결제 전)
  local s t f
  s=$(call "$A" POST /api/orders/sheet "{$2}")
  t=$(echo "$s" | sed '$d' | grep -o '"notice":{"termsId":[0-9]*' | grep -o '[0-9]*$')
  f=$(echo "$s" | sed '$d' | grep -o '"pricing":{[^}]*' | grep -o '"finalAmount":[0-9]*' | cut -d: -f2)
  val "$(call "$A" POST /api/orders "{$2,$ADDR,\"agreed\":true,\"termsId\":$t,\"requestKey\":\"rx-$ID-$1\",\"expectedFinalAmount\":$f}")" orderNo
}
pay() { call "$A" POST /api/orders/$1/pay '{"cardCompanyCode":"C03","installmentMonths":0,"idempotencyKey":"ax-'$ID'-'$1'","simulateDecline":false}' > /dev/null; }
stock() { SQL "SELECT STOCK_QTY FROM PRODUCT_OPTION WHERE PRODUCT_ID = $1 AND OPTION_SEQ = 1"; }
fresh() { local j=$(mktemp); call "$j" GET /api/auth/csrf > /dev/null; echo "$j"; }
PNG=$(mktemp --suffix=.png)
printf '\x89PNG\r\n\x1a\n\x00\x00\x00\rIHDR\x00\x00\x00\x01\x00\x00\x00\x01\x08\x06\x00\x00\x00\x1f\x15\xc4\x89\x00\x00\x00\rIDATx\x9cc\xf8\x0f\x00\x00\x01\x01\x00\x05\x18\xd8N\x00\x00\x00\x00IEND\xaeB`\x82' > "$PNG"
upload() {  # upload 쿠키 주문번호 → 상태코드·본문
  curl -s -b "$1" -c "$1" -H "X-XSRF-TOKEN: $(xsrf "$1")" -F "file=@$(cygpath -m "$PNG" 2>/dev/null || echo "$PNG");type=image/png" -w '\n%{http_code}' "$B/api/orders/$2/claim-photos"
}
FEE='{"cardCompanyCode":"C03","installmentMonths":0,"idempotencyKey":"'
PICK='{"name":"경비실","phone":"010-3333-4444","zipcode":"06236","roadAddress":"서울 강남구 테헤란로 9","addressDetail":"1층","memo":"경비실에 맡김"}'

call "$A" GET /api/auth/csrf > /dev/null
ID="x$(date +%H%M%S)$RANDOM"; ID=${ID:0:20}; PHONE="010-$(printf %04d $((RANDOM % 10000)))-$(printf %04d $((RANDOM % 10000)))"
CODE=$(call "$A" POST /api/auth/phone/send '{"phone":"'$PHONE'"}' | grep -o '"devCode":"[0-9]*"' | grep -o '[0-9]\{6\}')
call "$A" POST /api/auth/phone/verify '{"phone":"'$PHONE'","code":"'$CODE'"}' > /dev/null
TERMS=$(curl -s "$B/api/terms/signup" | grep -o '"termsId":[0-9]*' | cut -d: -f2 | paste -sd, -)
call "$A" POST /api/members '{"loginId":"'$ID'","password":"abcd1234","memberName":"반품시험","memberPhone":"'$PHONE'","agreedTermsIds":['$TERMS']}' > /dev/null
call "$A" POST /api/auth/login '{"loginId":"'$ID'","password":"abcd1234"}' > /dev/null
J2=$(mktemp); call "$J2" GET /api/auth/csrf > /dev/null
alogin "$J2" '{"adminId":"admin02","password":"admin1234!"}' > /dev/null
claim() { SQL "SELECT $2 FROM CLAIM WHERE CLAIM_ID = $1"; }
TN() { echo "$1$(date +%H%M%S)$(printf %05d $RANDOM)"; }

# ── 주문 → 결제 → 보내고 받음
NO=$(order 1 '"items":[{"productId":101,"optionSeq":1,"quantity":3}],"usePoint":0')
pay "$NO"
B0=$(val "$(call "$J2" POST /api/admin/orders/$NO/boxes '{"lines":[{"orderCode":1,"qty":3}]}')" dispatchId)
call "$J2" PUT /api/admin/boxes/$B0/tracking '{"carrierCode":"04","trackingNo":"'$(TN 6)'"}' > /dev/null
call "$J2" POST /api/admin/boxes/$B0/ship > /dev/null; call "$J2" POST /api/admin/boxes/$B0/deliver > /dev/null
PAY0=$(SQL "SELECT PAY_STATUS FROM PAYMENT WHERE ORDER_NO = '$NO'")

# ── 사진
U=$(upload "$A" "$NO"); check "사진 올리기" 201 '"url":"/api/files/claims/' "$U"
URL=$(val "$U" url)
check "올린 세션은 봄"          200 '' "$(curl -s -b "$A" -o /dev/null -w '\n%{http_code}' "$B$URL")"
check "다른 사람은 못 봄"       404 '' "$(curl -s -b "$(fresh)" -w '\n%{http_code}' "$B$URL")"
check "남의 사진 주소는 못 붙임" 400 'CLAIM_PHOTO' "$(call "$A" POST /api/orders/$NO/return-request '{"type":"반품","reasonType":"단순변심","feeMethod":"별도결제","lines":[{"orderCode":1,"qty":1}],"photos":["/api/files/claims/00000000-0000-0000-0000-000000000000.png"]}')"

# ── 배송비 따로 결제 (반품)
P=$(call "$A" POST /api/orders/$NO/return-request/preview '{"type":"반품","reasonType":"단순변심","feeMethod":"별도결제","lines":[{"orderCode":1,"qty":1}]}')
check "미리보기: 따로 결제면 환불금에서 안 뺌" 200 '"feeMethod":"별도결제"' "$P"
same "환불 예상 = 상품 몫" "$(echo "$P" | grep -o '"refund":[0-9]*' | head -1 | cut -d: -f2)" "$(val "$P" refundAmount)"
R=$(call "$A" POST /api/orders/$NO/return-request '{"type":"반품","reasonType":"단순변심","feeMethod":"별도결제","lines":[{"orderCode":1,"qty":1}],"photos":["'$URL'"]}')
check "반품 신청 (사진·따로 결제)" 200 '"claimIds":\[' "$R"
C1=$(echo "$R" | sed '$d' | grep -o '"claimIds":\[[0-9]*' | grep -o '[0-9]*$')
same "신청: 따로 결제·사진" "별도결제|$URL" "$(claim $C1 "CONCAT(RETURN_FEE_METHOD, '|', PHOTO_URL_1)")"
check "관리자는 사진을 봄"      200 '' "$(curl -s -b "$J2" -o /dev/null -w '\n%{http_code}' "$B$URL")"
check "결제 전엔 승인 못 함"    409 'FEE_UNPAID' "$(call "$J2" POST /api/admin/claims/$C1/approve)"
check "주문 상세: 결제 전"      200 '"feeMethod":"별도결제".*"feePaid":0' "$(call "$A" GET /api/orders/$NO)"
check "배송비 결제 거절 시험"   409 'PAY_DECLINED' "$(call "$A" POST /api/orders/$NO/claims/$C1/fee-pay "${FEE}fx-$C1-0\",\"simulateDecline\":true}")"
check "배송비 결제"             200 '"fee":3000,"paid":3000' "$(call "$A" POST /api/orders/$NO/claims/$C1/fee-pay "${FEE}fx-$C1-1\",\"simulateDecline\":false}")"
check "같은 요청 다시 → 한 번만" 200 '"paid":3000' "$(call "$A" POST /api/orders/$NO/claims/$C1/fee-pay "${FEE}fx-$C1-1\",\"simulateDecline\":false}")"
same "결제상세: 반품배송비 승인 1건" "1|3000" "$(SQL "SELECT CONCAT(COUNT(*), '|', SUM(PAY_AMOUNT)) FROM PAYMENT_DETAIL WHERE CLAIM_ID = $C1 AND PAY_PURPOSE = '반품배송비' AND APPROVAL_STATUS = '승인'")"
same "주문 결제상태는 그대로"   "$PAY0" "$(SQL "SELECT PAY_STATUS FROM PAYMENT WHERE ORDER_NO = '$NO'")"

# ── 회수지
check "승인 전엔 회수지 못 바꿈" 409 'PICKUP_STATE' "$(call "$A" PUT /api/orders/$NO/claims/$C1/pickup "$PICK")"
check "결제 뒤 승인"            204 '' "$(call "$J2" POST /api/admin/claims/$C1/approve)"
check "회수 상자 전엔 못 바꿈"  409 'PICKUP_NO_BOX' "$(call "$A" PUT /api/orders/$NO/claims/$C1/pickup "$PICK")"
P1=$(val "$(call "$J2" POST /api/admin/claims/$C1/pickup)" dispatchId)
check "제주로 바꾸기는 고객센터" 409 'PICKUP_REMOTE' "$(call "$A" PUT /api/orders/$NO/claims/$C1/pickup "${PICK/06236/63000}")"
check "회수지 바꾸기"           204 '' "$(call "$A" PUT /api/orders/$NO/claims/$C1/pickup "$PICK")"
same "회수 상자에 회수지"       "경비실|06236|경비실에 맡김" "$(SQL "SELECT CONCAT(PICKUP_NAME, '|', PICKUP_ZIPCODE, '|', PICKUP_MEMO) FROM DISPATCH WHERE DISPATCH_ID = $P1")"
check "주문 상세: 회수지·상자 상태" 200 '"pickupStatus":"배송준비중","pickupAddress":"경비실' "$(call "$A" GET /api/orders/$NO)"
call "$J2" POST /api/admin/boxes/$P1/cancel > /dev/null
P2=$(val "$(call "$J2" POST /api/admin/claims/$C1/pickup)" dispatchId)
same "다시 회수: 바꾼 회수지를 이어 씀" "경비실|서울 강남구 테헤란로 9" "$(SQL "SELECT CONCAT(PICKUP_NAME, '|', PICKUP_ROAD_ADDRESS) FROM DISPATCH WHERE DISPATCH_ID = $P2")"

# ── 철회 → 배송비 돌려줌
check "철회"                     204 '' "$(call "$A" POST /api/orders/$NO/claims/$C1/withdraw)"
same "배송비 승인취소 완료 (이유)" "완료|3000|1" "$(SQL "SELECT CONCAT(C.CANCEL_STATUS, '|', C.CANCEL_AMOUNT, '|', C.CANCEL_REASON LIKE '%철회%') FROM PAYMENT_CANCEL C JOIN PAYMENT_DETAIL D ON D.PAYMENT_DETAIL_ID = C.PAYMENT_DETAIL_ID WHERE D.CLAIM_ID = $C1")"
check "주문 상세: 낸 배송비 0"   200 '"feePaid":0' "$(call "$A" GET /api/orders/$NO)"
same "주문 결제상태는 그대로 (배송비 환불은 따로)" "$PAY0" "$(SQL "SELECT PAY_STATUS FROM PAYMENT WHERE ORDER_NO = '$NO'")"
check "끝난 신청엔 결제 못 함"   409 'FEE_STATE' "$(call "$A" POST /api/orders/$NO/claims/$C1/fee-pay "${FEE}fx-$C1-2\",\"simulateDecline\":false}")"

# ── 교환 + 따로 결제 → 거절 → 돌려줌
R=$(call "$A" POST /api/orders/$NO/return-request '{"type":"교환","reasonType":"단순변심","feeMethod":"별도결제","lines":[{"orderCode":1,"qty":1,"exchangeOptionSeq":1}]}')
C2=$(echo "$R" | sed '$d' | grep -o '"claimIds":\[[0-9]*' | grep -o '[0-9]*$')
same "교환: 따로 결제 (왕복 6,000)" "별도결제|6000" "$(claim $C2 "CONCAT(RETURN_FEE_METHOD, '|', RETURN_FEE + REMOTE_RETURN_FEE)")"
check "교환 배송비 결제"         200 '"fee":6000,"paid":6000' "$(call "$A" POST /api/orders/$NO/claims/$C2/fee-pay "${FEE}fx-$C2-1\",\"simulateDecline\":false}")"
same "결제용도 교환배송비"       "교환배송비" "$(SQL "SELECT PAY_PURPOSE FROM PAYMENT_DETAIL WHERE CLAIM_ID = $C2 AND APPROVAL_STATUS = '승인'")"
check "거절"                     204 '' "$(call "$J2" POST /api/admin/claims/$C2/reject '{"reason":"시험 거절"}')"
same "거절 → 교환 배송비 돌려줌" "완료|6000" "$(SQL "SELECT CONCAT(C.CANCEL_STATUS, '|', C.CANCEL_AMOUNT) FROM PAYMENT_CANCEL C JOIN PAYMENT_DETAIL D ON D.PAYMENT_DETAIL_ID = C.PAYMENT_DETAIL_ID WHERE D.CLAIM_ID = $C2")"

echo "----- 통과 $OK / 실패 $NG"
[ "$NG" = 0 ]

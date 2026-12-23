#!/bin/bash
# 비회원 주문·조회 API 흐름 시험 (2026-12-08). 백엔드가 local 프로필로 떠 있어야 함 (샘플 관리자 비밀번호 admin1234!)
# 사용법: bash tests/api/guest_smoke.sh [주소]
# 주문 A: 비회원 장바구니 → 휴대폰 인증 없이 주문 막음 → 인증 → 쿠폰·적립금 막음 → 주문 (비회원·인증이력·등급 없음·장바구니 줄 지움)
#         → 같은 요청 다시 → 결제 → 다른 브라우저는 조회 인증 필요 → 틀린 번호 막음 → 인증 → 상세 → 부분 취소 → 배송 → 구매확정 (적립 없음)
# 주문 B: 바로구매 → 결제 전 취소.  인증 5번 틀림 → 실패 이력.  회원으로 로그인한 채 비회원 주문 막음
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
PHONE="010-$(rnd)-$(rnd)"
RK="gs-$(date +%H%M%S)$RANDOM"
ADDR='"receiver":{"name":"비회원시험","phone":"010-7777-8888","zipcode":"06236","roadAddress":"서울 강남구 테헤란로 1"}'
ORDERER='"orderer":{"name":"비회원시험","phone":"'$PHONE'","email":"guest@example.com"}'
TN() { echo "$1$(date +%H%M%S)$(printf %05d $RANDOM)"; }

call "$G" GET /api/auth/csrf > /dev/null
J2=$(mktemp); call "$J2" GET /api/auth/csrf > /dev/null
alogin "$J2" '{"adminId":"admin02","password":"admin1234!"}' > /dev/null

# ── 주문서
R=$(call "$G" POST /api/cart/items '{"items":[{"productId":101,"optionSeq":1,"quantity":2},{"productId":105,"optionSeq":1,"quantity":1}]}')
C1=$(echo "$R" | sed '$d' | grep -o '"cartId":[0-9]*' | cut -d: -f2 | paste -sd, -)
same "비회원 장바구니 두 줄" 2 "$(echo "$C1" | tr ',' '\n' | grep -c .)"
S=$(call "$G" POST /api/guest/orders/sheet '{"cartIds":['$C1'],"zipcode":"06236"}')
check "비회원 주문서 (쿠폰·배송지·등급 할인 없음)" 200 '"addresses":\[\]' "$S"
check "  등급 할인 0"           200 '"gradeDiscount":0'  "$S"
check "  적립 예정 0"           200 '"expectedPoint":0'  "$S"
T=$(echo "$S" | sed '$d' | grep -o '"notice":{"termsId":[0-9]*' | grep -o '[0-9]*$')
F=$(echo "$S" | sed '$d' | grep -o '"pricing":{[^}]*' | grep -o '"finalAmount":[0-9]*' | cut -d: -f2)
check "남의 장바구니 줄은 못 씀" 409 ORDER_CART_CHANGED "$(call "$J2" POST /api/guest/orders/sheet '{"cartIds":['$C1'],"zipcode":"06236"}')"

BODY='{"cartIds":['$C1'],'$ORDERER','$ADDR',"agreed":true,"termsId":'$T',"requestKey":"'$RK'-a","expectedFinalAmount":'$F'}'
check "휴대폰 인증 없이 주문"    400 PHONE_NOT_VERIFIED "$(call "$G" POST /api/guest/orders "$BODY")"
CODE=$(devcode "$(call "$G" POST /api/guest/phone/send '{"phone":"'$PHONE'"}')")
check "인증번호 틀림"            400 PHONE_CODE_WRONG "$(call "$G" POST /api/guest/phone/verify '{"phone":"'$PHONE'","code":"000000"}')"
check "인증번호 맞음"            200 '"verified":true' "$(call "$G" POST /api/guest/phone/verify '{"phone":"'$PHONE'","code":"'$CODE'"}')"
check "인증한 번호와 다른 번호로 주문" 400 PHONE_NOT_VERIFIED "$(call "$G" POST /api/guest/orders "${BODY/$PHONE/010-1111-2222}")"
check "동의 없이 주문"           400 ORDER_AGREE "$(call "$G" POST /api/guest/orders "${BODY/\"agreed\":true/\"agreed\":false}")"

R=$(call "$G" POST /api/guest/orders "$BODY")
check "비회원 주문"              201 '"orderNo"' "$R"
NA=$(val "$R" orderNo)
check "  guestId는 화면에 안 감" 201 '^[^g]*$' "$(echo "$R" | sed 's/"orderNo":"[^"]*"//')"
GID=$(SQL "SELECT GUEST_ID FROM ORDERS WHERE ORDER_NO = '$NA'")
same "  주문 주인 = 비회원 (회원 없음)" "NULL" "$(SQL "SELECT IFNULL(MEMBER_ID, 'NULL') FROM ORDERS WHERE ORDER_NO = '$NA'")"
same "  비회원 행 (주문진행·인증 Y·번호·파기예정 5년)" "주문진행|Y|$PHONE|1" \
  "$(SQL "SELECT CONCAT_WS('|', GUEST_STATUS, PHONE_VERIFIED_YN, GUEST_PHONE, DATE(PRIVACY_PURGE_DATE) = CURDATE() + INTERVAL 5 YEAR) FROM GUEST WHERE GUEST_ID = $GID")"
same "  인증이력 주문전 성공 1행" "주문전|Y|2" "$(SQL "SELECT CONCAT_WS('|', AUTH_PURPOSE, SUCCESS_YN, ATTEMPT_COUNT) FROM GUEST_PHONE_AUTH WHERE GUEST_ID = $GID")"
same "  등급·할인율·적립률 비움, 적립 예정 0" "NULL|NULL|NULL|0" \
  "$(SQL "SELECT CONCAT_WS('|', IFNULL(GRADE_NAME,'NULL'), IFNULL(GRADE_DISCOUNT_RATE,'NULL'), IFNULL(POINT_RATE,'NULL'), EXPECTED_POINT) FROM ORDERS WHERE ORDER_NO = '$NA'")"
same "  만든사람 GUEST"          "GUEST" "$(SQL "SELECT CREATED_BY FROM ORDERS WHERE ORDER_NO = '$NA'")"
check "  장바구니 줄 지움"       200 '"items":\[\]' "$(call "$G" GET /api/cart)"
check "같은 요청 다시 → 같은 주문" 201 "\"orderNo\":\"$NA\"" "$(call "$G" POST /api/guest/orders "$BODY")"
same "  주문 하나만"             1 "$(SQL "SELECT COUNT(*) FROM ORDERS WHERE ORDER_REQUEST_KEY = '$RK-a'")"

# ── 방금 주문한 브라우저: 바로 상세·결제
check "주문한 브라우저는 바로 상세" 200 "\"orderNo\":\"$NA\"" "$(call "$G" GET /api/guest/orders/$NA)"
check "결제"                     200 '"paid":true' "$(call "$G" POST /api/guest/orders/$NA/pay '{"cardCompanyCode":"C03","installmentMonths":0,"idempotencyKey":"'$RK'-pa","simulateDecline":false}')"
same "  결제완료·상품준비중"      "결제완료|상품준비중" "$(SQL "SELECT CONCAT(P.PAY_STATUS, '|', O.ORDER_STATUS) FROM ORDERS O JOIN PAYMENT P ON P.ORDER_NO = O.ORDER_NO WHERE O.ORDER_NO = '$NA'")"
same "  적립금 사용·적립 이력 없음" 0 "$(SQL "SELECT COUNT(*) FROM POINT_HISTORY WHERE ORDER_NO = '$NA'")"

# ── 다른 브라우저: 조회 인증
L=$(mktemp); call "$L" GET /api/auth/csrf > /dev/null
check "인증 없이 상세"            401 GUEST_AUTH_REQUIRED "$(call "$L" GET /api/guest/orders/$NA)"
check "인증 없이 결제·취소"       401 GUEST_AUTH_REQUIRED "$(call "$L" POST /api/guest/orders/$NA/cancel)"
check "틀린 휴대폰"               400 GUEST_LOOKUP_MISMATCH "$(call "$L" POST /api/guest/lookup/send '{"orderNo":"'$NA'","phone":"010-1111-2222"}')"
check "없는 주문번호"             400 GUEST_LOOKUP_MISMATCH "$(call "$L" POST /api/guest/lookup/send '{"orderNo":"20000101-000000","phone":"'$PHONE'"}')"
MO=$(SQL "SELECT ORDER_NO FROM ORDERS WHERE MEMBER_ID IS NOT NULL LIMIT 1")
check "회원 주문은 비회원 조회 안 됨" 400 GUEST_LOOKUP_MISMATCH "$(call "$L" POST /api/guest/lookup/send '{"orderNo":"'$MO'","phone":"'$PHONE'"}')"
CODE=$(devcode "$(call "$L" POST /api/guest/lookup/send '{"orderNo":"'$NA'","phone":"'$PHONE'"}')")
same "조회 인증번호 받음"         6 "${#CODE}"
check "다른 주문번호로 확인"       400 GUEST_LOOKUP_MISMATCH "$(call "$L" POST /api/guest/lookup/verify '{"orderNo":"'$MO'","phone":"'$PHONE'","code":"'$CODE'"}')"
check "조회 인증 틀림"            400 PHONE_CODE_WRONG "$(call "$L" POST /api/guest/lookup/verify '{"orderNo":"'$NA'","phone":"'$PHONE'","code":"000000"}')"
check "조회 인증 맞음"            200 "\"orderNo\":\"$NA\"" "$(call "$L" POST /api/guest/lookup/verify '{"orderNo":"'$NA'","phone":"'$PHONE'","code":"'$CODE'"}')"
same "  인증이력 주문조회 성공 (틀린 1 + 맞힌 1)" "주문조회|Y|2" \
  "$(SQL "SELECT CONCAT_WS('|', AUTH_PURPOSE, SUCCESS_YN, ATTEMPT_COUNT) FROM GUEST_PHONE_AUTH WHERE GUEST_ID = $GID AND AUTH_PURPOSE = '주문조회'")"
check "상세"                      200 '"payStatus":"결제완료"' "$(call "$L" GET /api/guest/orders/$NA)"
R=$(call "$L" GET /api/guest/orders/$NA)
check "받는 사람은 일부만 (보안 기준서 6.8)" 200 '"receiverName":"비\*\*\*험","receiverPhone":"010-\*\*\*\*-8888","zipcode":"\*\*\*\*\*","roadAddress":"서울 강남구 \*\*\*"' "$R"
same "  원래 값은 응답 어디에도 없음 (쇼핑몰 반품 주소는 빼고 봄)" 0 "$(echo "$R" | sed 's/"returnAddress":"[^"]*"//' | grep -c '비회원시험\|010-7777-8888\|테헤란로\|06236')"
check "다른 주문은 여전히 막힘"   401 GUEST_AUTH_REQUIRED "$(call "$L" GET /api/guest/orders/$MO)"
check "회원 주소로는 못 봄"       401 '' "$(call "$L" GET /api/orders/$NA)"

# ── 발송 전 일부 취소 (101 1개)
check "취소 미리보기"             200 '"refundAmount"' "$(call "$L" POST /api/guest/orders/$NA/cancel-request/preview '{"lines":[{"orderCode":1,"qty":1}]}')"
check "일부 취소"                 200 '"refundAmount"' "$(call "$L" POST /api/guest/orders/$NA/cancel-request '{"lines":[{"orderCode":1,"qty":1}]}')"
same "  취소 수량 1, 고친사람 GUEST" "1|GUEST" "$(SQL "SELECT CONCAT(CANCELED_QTY, '|', UPDATED_BY) FROM ORDER_DETAIL WHERE ORDER_NO = '$NA' AND ORDER_CODE = 1")"

# ── 배송 → 받기 전 구매확정 막음 → 받음 → 반품 미리보기 → 구매확정 (적립 없음)
LINES=$(SQL "SELECT CONCAT('[', GROUP_CONCAT(CONCAT('{\"orderCode\":', ORDER_CODE, ',\"qty\":', QUANTITY - CANCELED_QTY, '}')), ']') FROM ORDER_DETAIL WHERE ORDER_NO = '$NA' AND QUANTITY > CANCELED_QTY")
LEFT=$(SQL "SELECT MIN(ORDER_CODE) FROM ORDER_DETAIL WHERE ORDER_NO = '$NA' AND QUANTITY > CANCELED_QTY")
BX=$(val "$(call "$J2" POST /api/admin/orders/$NA/boxes "{\"lines\":$LINES}")" dispatchId)
call "$J2" PUT /api/admin/boxes/$BX/tracking '{"carrierCode":"04","trackingNo":"'$(TN 8)'"}' > /dev/null
call "$J2" POST /api/admin/boxes/$BX/ship > /dev/null
check "받기 전 구매확정"          409 '' "$(call "$L" POST /api/guest/orders/$NA/confirm)"
call "$J2" POST /api/admin/boxes/$BX/deliver > /dev/null
check "반품 미리보기"             200 '"refundAmount"' "$(call "$L" POST /api/guest/orders/$NA/return-request/preview '{"type":"반품","reasonType":"단순변심","feeMethod":"환불금차감","lines":[{"orderCode":'$LEFT',"qty":1}]}')"
check "교환 옵션"                 200 '\[' "$(call "$L" GET "/api/guest/orders/$NA/lines/$LEFT/exchange-options?qty=1")"
check "구매확정"                  200 '"earnedPoint":0' "$(call "$L" POST /api/guest/orders/$NA/confirm)"
same "  주문 구매확정, 적립 이력 없음" "구매확정|0" "$(SQL "SELECT CONCAT(ORDER_STATUS, '|', (SELECT COUNT(*) FROM POINT_HISTORY WHERE ORDER_NO = '$NA')) FROM ORDERS WHERE ORDER_NO = '$NA'")"
check "조회 끝내기"               204 '' "$(call "$L" POST /api/guest/lookup/end)"
check "  끝낸 뒤 상세 막힘"       401 GUEST_AUTH_REQUIRED "$(call "$L" GET /api/guest/orders/$NA)"

# ── 주문 B: 바로구매 → 결제 전 취소 (같은 번호로 새 인증)
CODE=$(devcode "$(call "$G" POST /api/guest/phone/send '{"phone":"'$PHONE'"}')")
call "$G" POST /api/guest/phone/verify '{"phone":"'$PHONE'","code":"'$CODE'"}' > /dev/null
S=$(call "$G" POST /api/guest/orders/sheet '{"items":[{"productId":105,"optionSeq":1,"quantity":1}],"zipcode":"06236"}')
F=$(echo "$S" | sed '$d' | grep -o '"pricing":{[^}]*' | grep -o '"finalAmount":[0-9]*' | cut -d: -f2)
BODYB='{"items":[{"productId":105,"optionSeq":1,"quantity":1}],'$ORDERER','$ADDR',"agreed":true,"termsId":'$T',"requestKey":"'$RK'-b","expectedFinalAmount":'$F'}'
R=$(call "$G" POST /api/guest/orders "$BODYB"); NB=$(val "$R" orderNo)
check "바로구매 비회원 주문"      201 '"orderNo"' "$R"
same "  주문마다 비회원 따로"     2 "$(SQL "SELECT COUNT(DISTINCT O.GUEST_ID) FROM ORDERS O JOIN GUEST G ON G.GUEST_ID = O.GUEST_ID WHERE G.GUEST_PHONE = '$PHONE'")"
check "결제 전 취소"              204 '' "$(call "$G" POST /api/guest/orders/$NB/cancel)"
same "  주문취소"                 "주문취소" "$(SQL "SELECT ORDER_STATUS FROM ORDERS WHERE ORDER_NO = '$NB'")"
check "앞 주문(A)은 이 브라우저에서 계속 보임" 200 "\"orderNo\":\"$NA\"" "$(call "$G" GET /api/guest/orders/$NA)"

# ── 인증 5번 틀림 → 실패 이력 1행
F5=$(mktemp); call "$F5" GET /api/auth/csrf > /dev/null
call "$F5" POST /api/guest/lookup/send '{"orderNo":"'$NA'","phone":"'$PHONE'"}' > /dev/null
for i in 1 2 3 4; do call "$F5" POST /api/guest/lookup/verify '{"orderNo":"'$NA'","phone":"'$PHONE'","code":"000000"}' > /dev/null; done
check "5번째 틀림 → 다시 받기"     400 PHONE_CODE_EXPIRED "$(call "$F5" POST /api/guest/lookup/verify '{"orderNo":"'$NA'","phone":"'$PHONE'","code":"000000"}')"
same "  인증이력 주문조회 실패 1행 (5회)" "N|5|NULL" \
  "$(SQL "SELECT CONCAT_WS('|', SUCCESS_YN, ATTEMPT_COUNT, IFNULL(VERIFIED_AT, 'NULL')) FROM GUEST_PHONE_AUTH WHERE GUEST_ID = $GID AND AUTH_PURPOSE = '주문조회' AND SUCCESS_YN = 'N'")"
check "  실패 뒤에는 처음부터"     400 PHONE_NOT_SENT "$(call "$F5" POST /api/guest/lookup/verify '{"orderNo":"'$NA'","phone":"'$PHONE'","code":"000000"}')"

# ── 회원으로 로그인한 채
M=$(mktemp); call "$M" GET /api/auth/csrf > /dev/null
MP="010-$(rnd)-$(rnd)"; MID="g$(date +%H%M%S)$RANDOM"; MID=${MID:0:20}
CODE=$(devcode "$(call "$M" POST /api/auth/phone/send '{"phone":"'$MP'"}')")
call "$M" POST /api/auth/phone/verify '{"phone":"'$MP'","code":"'$CODE'"}' > /dev/null
TERMS=$(curl -s "$B/api/terms/signup" | grep -o '"termsId":[0-9]*' | cut -d: -f2 | paste -sd, -)
call "$M" POST /api/members '{"loginId":"'$MID'","password":"shop-test-77","memberName":"회원시험","memberPhone":"'$MP'","agreedTermsIds":['$TERMS']}' > /dev/null
call "$M" POST /api/auth/login '{"loginId":"'$MID'","password":"shop-test-77"}' > /dev/null
check "회원 로그인 상태로 비회원 주문서" 409 GUEST_LOGGED_IN "$(call "$M" POST /api/guest/orders/sheet '{"items":[{"productId":105,"optionSeq":1,"quantity":1}]}')"
check "회원은 비회원 주문을 회원 주소로 못 봄" 404 '' "$(call "$M" GET /api/orders/$NA)"

echo "== 통과 $OK / 실패 $NG"
rm -f "$G" "$G.body" "$J2" "$J2.body" "$L" "$L.body" "$F5" "$F5.body" "$M" "$M.body"
[ "$NG" = 0 ]

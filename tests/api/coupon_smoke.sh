#!/bin/bash
# 쿠폰 API 흐름 시험 (2026-12-03). 백엔드가 local 프로필로 떠 있어야 함
# 사용법: bash tests/api/coupon_smoke.sh [주소]
# 샘플 쿠폰: 1 가입축하 10% (전체, 2만원 이상, 같이 쓰기 N, 받은 날부터 7일) / 2 옥스퍼드 셔츠 3천원 (상품 105, 같이 쓰기 Y, 관리자 발급)
# 결제가 되면 샘플 재고가 실제로 줄어듦 (105·101 1개씩). tests/mysql/run.sh로 DB를 다시 만들면 원래대로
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
cpn() { echo "$1" | sed '$d' | grep -o "\"memberCouponId\":[0-9]*,\"couponName\":\"$2" | grep -o '^"memberCouponId":[0-9]*' | cut -d: -f2; }
ADDR='"receiver":{"name":"쿠폰시험","phone":"010-7777-8888","zipcode":"06236","roadAddress":"서울 강남구 테헤란로 1"}'

call "$A" GET /api/auth/csrf > /dev/null
ID="k$(date +%H%M%S)$RANDOM"; ID=${ID:0:20}; PHONE="010-$(printf %04d $((RANDOM % 10000)))-$(printf %04d $((RANDOM % 10000)))"
CODE=$(call "$A" POST /api/auth/phone/send '{"phone":"'$PHONE'"}' | grep -o '"devCode":"[0-9]*"' | grep -o '[0-9]\{6\}')
call "$A" POST /api/auth/phone/verify '{"phone":"'$PHONE'","code":"'$CODE'"}' > /dev/null
TERMS=$(curl -s "$B/api/terms/signup" | grep -o '"termsId":[0-9]*' | cut -d: -f2 | paste -sd, -)
call "$A" POST /api/members '{"loginId":"'$ID'","password":"abcd1234","memberName":"쿠폰시험","memberPhone":"'$PHONE'","agreedTermsIds":['$TERMS']}' > /dev/null
MID=$(val "$(call "$A" POST /api/auth/login '{"loginId":"'$ID'","password":"abcd1234"}')" memberId)
same "가입 축하 쿠폰 자동 발급 (사용가능, 7일)" "사용가능	7" "$(SQL "SELECT HOLD_STATUS, DATEDIFF(EXPIRES_AT, ISSUED_AT) FROM MEMBER_COUPON WHERE MEMBER_ID = $MID AND COUPON_ID = 1")"
same "발급 이력" 1 "$(SQL "SELECT COUNT(*) FROM COUPON_HISTORY H JOIN MEMBER_COUPON M ON M.MEMBER_COUPON_ID = H.MEMBER_COUPON_ID WHERE M.MEMBER_ID = $MID")"
SQL "SET @admin_id = 'admin01'; INSERT INTO MEMBER_COUPON (MEMBER_ID, COUPON_ID, ISSUE_PATH, ISSUED_ADMIN_ID, HOLD_STATUS, ISSUED_AT, EXPIRES_AT) VALUES ($MID, 2, '관리자수동', 'admin01', '사용가능', NOW(), '2026-12-31 23:59:00')"

S=$(call "$A" POST /api/orders/sheet '{"items":[{"productId":105,"optionSeq":1,"quantity":1},{"productId":101,"optionSeq":1,"quantity":1}]}')
check "주문서에 내 쿠폰 2장" 200 '"coupons":\[{.*"couponName":"가입축하 10%".*"couponName":"옥스퍼드 셔츠 3천원"' "$S"
W=$(cpn "$S" "가입축하"); SH=$(cpn "$S" "옥스퍼드")
check "셔츠 쿠폰은 셔츠 줄에만"            200 '"couponName":"옥스퍼드 셔츠 3천원"[^}]*"lineKeys":\["105-1"\]' "$S"
check "같이 쓸 수 없는 쿠폰 두 장"          200 '"couponError":"'"'"'가입축하 10%'"'"'은 다른 쿠폰과 같이' "$(call "$A" POST /api/orders/sheet '{"items":[{"productId":105,"optionSeq":1,"quantity":1},{"productId":101,"optionSeq":1,"quantity":1}],"orderCouponId":'$W',"lineCoupons":[{"productId":105,"optionSeq":1,"memberCouponId":'$SH'}]}')"
check "최소 주문금액 미달 (15,000 < 20,000)" 200 '"couponError":"[^"]*20,000원 이상' "$(call "$A" POST /api/orders/sheet '{"items":[{"productId":101,"optionSeq":1,"quantity":1}],"orderCouponId":'$W'}')"
check "셔츠 쿠폰을 티셔츠 줄에"            200 '"couponError":"[^"]*쓸 수 없는 쿠폰' "$(call "$A" POST /api/orders/sheet '{"items":[{"productId":101,"optionSeq":1,"quantity":2}],"lineCoupons":[{"productId":101,"optionSeq":1,"memberCouponId":'$SH'}]}')"
check "상품 쿠폰을 주문 쿠폰 자리에"        200 '"couponError":"[^"]*상품 쿠폰입니다' "$(call "$A" POST /api/orders/sheet '{"items":[{"productId":105,"optionSeq":1,"quantity":1}],"orderCouponId":'$SH'}')"

# 셔츠 쿠폰 주문 → 결제 → 사용완료
P='"items":[{"productId":105,"optionSeq":1,"quantity":1},{"productId":101,"optionSeq":1,"quantity":1}],"lineCoupons":[{"productId":105,"optionSeq":1,"memberCouponId":'$SH'}]'
S=$(call "$A" POST /api/orders/sheet "{$P}")
check "셔츠 쿠폰 적용: 54,000 − 3,000 = 51,000 (무료배송)" 200 '"couponDiscount":3000.*"finalAmount":51000' "$S"
TID=$(echo "$S" | sed '$d' | grep -o '"notice":{"termsId":[0-9]*' | grep -o '[0-9]*$')
C=$(call "$A" POST /api/orders "{$P,$ADDR,\"usePoint\":0,\"agreed\":true,\"termsId\":$TID,\"requestKey\":\"cp-$ID-1\",\"expectedFinalAmount\":51000}")
check "주문 접수" 201 '"finalAmount":51000' "$C"
NO=$(val "$C" orderNo)
same "줄에 쿠폰·상품쿠폰할인, 주문 쿠폰할인 합계" "3000	3000	$SH" "$(SQL "SELECT O.COUPON_DISCOUNT, D.PRODUCT_COUPON_DISCOUNT, D.MEMBER_COUPON_ID FROM ORDERS O JOIN ORDER_DETAIL D ON D.ORDER_NO = O.ORDER_NO AND D.PRODUCT_ID = 105 WHERE O.ORDER_NO = '$NO'")"
same "쿠폰 예약중 (결제기한까지)" "예약중	$NO	1" "$(SQL "SELECT M.HOLD_STATUS, M.RESERVED_ORDER_NO, M.RESERVED_UNTIL = O.PAYMENT_DUE_AT FROM MEMBER_COUPON M JOIN ORDERS O ON O.ORDER_NO = M.RESERVED_ORDER_NO WHERE M.MEMBER_COUPON_ID = $SH")"
check "예약된 쿠폰은 다른 주문서에 안 보임" 200 '"couponError":"쓸 수 없는 쿠폰' "$(call "$A" POST /api/orders/sheet "{$P}")"
check "결제" 200 '"paid":true' "$(call "$A" POST /api/orders/$NO/pay '{"cardCompanyCode":"C03","installmentMonths":0,"idempotencyKey":"cp-'$ID'-p1","simulateDecline":false}')"
same "쿠폰 사용완료" "사용완료	1" "$(SQL "SELECT HOLD_STATUS, USED_AT IS NOT NULL FROM MEMBER_COUPON WHERE MEMBER_COUPON_ID = $SH")"
same "쿠폰 이력: 발급·예약·사용" "발급,예약,사용" "$(SQL "SELECT GROUP_CONCAT(HISTORY_TYPE ORDER BY COUPON_HISTORY_ID) FROM COUPON_HISTORY WHERE MEMBER_COUPON_ID = $SH")"

# 가입 쿠폰 10% 주문 → 결제 전 취소 → 쿠폰 다시 사용가능
P2='"items":[{"productId":101,"optionSeq":1,"quantity":2}],"orderCouponId":'$W
S=$(call "$A" POST /api/orders/sheet "{$P2}")
check "10% 쿠폰: 30,000 − 3,000 + 배송비 3,000 = 30,000" 200 '"couponDiscount":3000.*"deliveryFee":3000.*"finalAmount":30000' "$S"
C=$(call "$A" POST /api/orders "{$P2,$ADDR,\"usePoint\":0,\"agreed\":true,\"termsId\":$TID,\"requestKey\":\"cp-$ID-2\",\"expectedFinalAmount\":30000}")
check "주문 접수 (주문 쿠폰)" 201 '"finalAmount":30000' "$C"
NO2=$(val "$C" orderNo)
same "주문쿠폰ID · 줄마다 나눈 쿠폰 합계" "$W	3000" "$(SQL "SELECT O.ORDER_COUPON_ID, SUM(D.ITEM_COUPON_DISCOUNT) FROM ORDERS O JOIN ORDER_DETAIL D ON D.ORDER_NO = O.ORDER_NO WHERE O.ORDER_NO = '$NO2' GROUP BY O.ORDER_COUPON_ID")"
check "같은 쿠폰으로 다른 주문"          409 ORDER_COUPON "$(call "$A" POST /api/orders "{$P2,$ADDR,\"usePoint\":0,\"agreed\":true,\"termsId\":$TID,\"requestKey\":\"cp-$ID-3\",\"expectedFinalAmount\":30000}")"
check "결제 전 취소" 204 '' "$(call "$A" POST /api/orders/$NO2/cancel)"
same "취소하면 쿠폰이 바로 돌아옴" "사용가능	" "$(SQL "SELECT HOLD_STATUS, IFNULL(RESERVED_ORDER_NO, '') FROM MEMBER_COUPON WHERE MEMBER_COUPON_ID = $W")"
check "돌아온 쿠폰을 다시 씀"            200 '"couponDiscount":3000' "$(call "$A" POST /api/orders/sheet "{$P2}")"

rm -f "$A" "$A.body"
echo "결과: 통과 $OK, 실패 $NG"
[ "$NG" = 0 ]

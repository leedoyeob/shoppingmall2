#!/bin/bash
# 결제 뒤 발송 전 취소 API 흐름 시험 (2026-12-03). 백엔드가 local 프로필로 떠 있어야 함
# 사용법: bash tests/api/cancel_smoke.sh [주소]
# 주문: 셔츠 105 ×1 (상품쿠폰 3천원) + 티셔츠 101 ×2, 적립금 5,000 → 세 번에 나눠 전부 취소
# 결제·취소로 샘플 재고가 움직이지만 다 취소하면 원래 수량으로 돌아옴 (발송 막힘 시험의 1개는 줄어든 채로 남음)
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
ADDR='"receiver":{"name":"취소시험","phone":"010-7777-9999","zipcode":"06236","roadAddress":"서울 강남구 테헤란로 1"}'
order() {  # order 요청키 본문(items 등) → 주문번호 (결제 전)
  local s t f
  s=$(call "$A" POST /api/orders/sheet "{$2}")
  t=$(echo "$s" | sed '$d' | grep -o '"notice":{"termsId":[0-9]*' | grep -o '[0-9]*$')
  f=$(echo "$s" | sed '$d' | grep -o '"pricing":{[^}]*' | grep -o '"finalAmount":[0-9]*' | cut -d: -f2)
  val "$(call "$A" POST /api/orders "{$2,$ADDR,\"agreed\":true,\"termsId\":$t,\"requestKey\":\"cx-$ID-$1\",\"expectedFinalAmount\":$f}")" orderNo
}
pay() { call "$A" POST /api/orders/$1/pay '{"cardCompanyCode":"C03","installmentMonths":0,"idempotencyKey":"cx-'$ID'-'$1'","simulateDecline":false}' > /dev/null; }
stock() { SQL "SELECT STOCK_QTY FROM PRODUCT_OPTION WHERE PRODUCT_ID = $1 AND OPTION_SEQ = 1"; }

call "$A" GET /api/auth/csrf > /dev/null
ID="x$(date +%H%M%S)$RANDOM"; ID=${ID:0:20}; PHONE="010-$(printf %04d $((RANDOM % 10000)))-$(printf %04d $((RANDOM % 10000)))"
CODE=$(call "$A" POST /api/auth/phone/send '{"phone":"'$PHONE'"}' | grep -o '"devCode":"[0-9]*"' | grep -o '[0-9]\{6\}')
call "$A" POST /api/auth/phone/verify '{"phone":"'$PHONE'","code":"'$CODE'"}' > /dev/null
TERMS=$(curl -s "$B/api/terms/signup" | grep -o '"termsId":[0-9]*' | cut -d: -f2 | paste -sd, -)
call "$A" POST /api/members '{"loginId":"'$ID'","password":"abcd1234","memberName":"취소시험","memberPhone":"'$PHONE'","agreedTermsIds":['$TERMS']}' > /dev/null
MID=$(val "$(call "$A" POST /api/auth/login '{"loginId":"'$ID'","password":"abcd1234"}')" memberId)
SQL "INSERT INTO POINT_HISTORY (MEMBER_ID, POINT_TYPE, POINT_AMOUNT, BALANCE_AFTER, EXPIRE_DATE, REASON, OCCURRED_AT) VALUES ($MID, '적립', 10000, 10000, NOW() + INTERVAL 1 YEAR, '취소 시험 적립', NOW())"
SQL "SET @admin_id = 'admin01'; INSERT INTO MEMBER_COUPON (MEMBER_ID, COUPON_ID, ISSUE_PATH, ISSUED_ADMIN_ID, HOLD_STATUS, ISSUED_AT, EXPIRES_AT) VALUES ($MID, 2, '관리자수동', 'admin01', '사용가능', NOW(), '2026-12-31 23:59:00')"
SH=$(SQL "SELECT MEMBER_COUPON_ID FROM MEMBER_COUPON WHERE MEMBER_ID = $MID AND COUPON_ID = 2")
S105=$(stock 105); S101=$(stock 101)

# ── 결제 전 주문은 이 길로 취소하지 않음
NO0=$(order 0 '"items":[{"productId":101,"optionSeq":1,"quantity":1}],"usePoint":0')
check "결제 전 주문 → 결제 뒤 취소 막음" 409 '결제 전 주문' "$(call "$A" POST /api/orders/$NO0/cancel-request/preview '{"lines":[{"orderCode":1,"qty":1}]}')"
call "$A" POST /api/orders/$NO0/cancel > /dev/null

# ── 주문 + 결제
NO=$(order 1 '"items":[{"productId":105,"optionSeq":1,"quantity":1},{"productId":101,"optionSeq":1,"quantity":2}],"lineCoupons":[{"productId":105,"optionSeq":1,"memberCouponId":'$SH'}],"usePoint":5000')
pay "$NO"
same "결제완료·상품준비중" "상품준비중	결제완료" "$(SQL "SELECT O.ORDER_STATUS, P.PAY_STATUS FROM ORDERS O JOIN PAYMENT P ON P.ORDER_NO = O.ORDER_NO WHERE O.ORDER_NO = '$NO'")"
D=$(call "$A" GET /api/orders/$NO)
check "상세: 줄마다 취소 가능 수량" 200 '"cancelable":{"1":1,"2":2}' "$D"

# ① 티셔츠 1개
P2=$(SQL "SELECT FLOOR(ITEM_PAY_AMOUNT / 2), FLOOR(ITEM_USED_POINT / 2) FROM ORDER_DETAIL WHERE ORDER_NO = '$NO' AND ORDER_CODE = 2")
R1=$(echo "$P2" | cut -f1); PT1=$(echo "$P2" | cut -f2)
check "미리보기: 티셔츠 1개 (남은 54,000 → 배송비 차감 없음)" 200 "\"shippingDeduction\":0,\"refundAmount\":$R1,\"restoredPoint\":$PT1" "$(call "$A" POST /api/orders/$NO/cancel-request/preview '{"lines":[{"orderCode":2,"qty":1}]}')"
check "취소: 티셔츠 1개" 200 '"refunded":true' "$(call "$A" POST /api/orders/$NO/cancel-request '{"lines":[{"orderCode":2,"qty":1}],"reasonDetail":"사이즈를 잘못 골랐어요"}')"
same "신청 완료 · 줄 부분취소 · 결제 부분취소" "완료	1	부분취소	부분취소	상품준비중" "$(SQL "SELECT C.CLAIM_STATUS, D.CANCELED_QTY, D.ITEM_STATUS, P.PAY_STATUS, O.ORDER_STATUS FROM CLAIM C JOIN ORDER_DETAIL D ON D.ORDER_NO = C.ORDER_NO AND D.ORDER_CODE = C.ORDER_CODE JOIN ORDERS O ON O.ORDER_NO = C.ORDER_NO JOIN PAYMENT P ON P.ORDER_NO = C.ORDER_NO WHERE C.ORDER_NO = '$NO'")"
same "카드 승인취소 완료 (금액·PG취소번호)" "완료	$R1	1" "$(SQL "SELECT PC.CANCEL_STATUS, PC.CANCEL_AMOUNT, PC.PG_CANCEL_TID LIKE 'FAKEC-%' FROM PAYMENT_CANCEL PC JOIN CLAIM C ON C.CLAIM_ID = PC.CLAIM_ID WHERE C.ORDER_NO = '$NO'")"
same "재고 되돌림 (티셔츠: 결제 −2, 취소 +1)" "$((S101 - 1))" "$(stock 101)"
same "적립금 복원" "$PT1" "$(SQL "SELECT SUM(POINT_AMOUNT) FROM POINT_HISTORY WHERE ORDER_NO = '$NO' AND POINT_TYPE = '복원'")"
check "남은 수량보다 많이 취소" 409 '1개까지' "$(call "$A" POST /api/orders/$NO/cancel-request '{"lines":[{"orderCode":2,"qty":2}]}')"

# ② 셔츠 (상품쿠폰 줄) → 남은 15,000 < 50,000 → 기본 배송비 3,000 차감, 쿠폰 되돌림
R2=$(SQL "SELECT ITEM_PAY_AMOUNT - 3000 FROM ORDER_DETAIL WHERE ORDER_NO = '$NO' AND ORDER_CODE = 1")
check "미리보기: 셔츠 (무료배송 기준 아래 → 3,000 차감, 쿠폰 1장 되돌림)" 200 "\"shippingDeduction\":3000,\"refundAmount\":$R2,.*\"couponBack\":1" "$(call "$A" POST /api/orders/$NO/cancel-request/preview '{"lines":[{"orderCode":1,"qty":1}]}')"
check "취소: 셔츠" 200 '"couponBack":1' "$(call "$A" POST /api/orders/$NO/cancel-request '{"lines":[{"orderCode":1,"qty":1}]}')"
same "셔츠 줄 취소 · 쿠폰돌려줌 Y" "취소	Y	3000" "$(SQL "SELECT D.ITEM_STATUS, C.COUPON_RESTORE_YN, C.SHIPPING_DEDUCTION FROM CLAIM C JOIN ORDER_DETAIL D ON D.ORDER_NO = C.ORDER_NO AND D.ORDER_CODE = C.ORDER_CODE WHERE C.ORDER_NO = '$NO' AND C.ORDER_CODE = 1")"
same "상품쿠폰 다시 사용가능" "사용가능" "$(SQL "SELECT HOLD_STATUS FROM MEMBER_COUPON WHERE MEMBER_COUPON_ID = $SH")"
same "쿠폰 이력: 발급·예약·사용·사용취소" "발급,예약,사용,사용취소" "$(SQL "SELECT GROUP_CONCAT(HISTORY_TYPE ORDER BY COUPON_HISTORY_ID) FROM COUPON_HISTORY WHERE MEMBER_COUPON_ID = $SH")"

# ③ 남은 티셔츠 1개 → 주문 전체 취소: 앞서 뺀 배송비 3,000 돌려줌
check "취소: 마지막 1개 (전체 취소, 뺀 배송비 돌려줌)" 200 '"fullCancel":true,"shippingRefund":3000' "$(call "$A" POST /api/orders/$NO/cancel-request '{"lines":[{"orderCode":2,"qty":1}]}')"
same "주문취소(고객취소) · 결제취소" "주문취소	고객취소	결제취소" "$(SQL "SELECT O.ORDER_STATUS, O.CANCEL_TYPE, P.PAY_STATUS FROM ORDERS O JOIN PAYMENT P ON P.ORDER_NO = O.ORDER_NO WHERE O.ORDER_NO = '$NO'")"
same "돌려준 돈 합계 = 결제금액" "1" "$(SQL "SELECT SUM(PC.CANCEL_AMOUNT) = MAX(O.FINAL_AMOUNT) FROM PAYMENT_CANCEL PC JOIN CLAIM C ON C.CLAIM_ID = PC.CLAIM_ID JOIN ORDERS O ON O.ORDER_NO = C.ORDER_NO WHERE C.ORDER_NO = '$NO' AND PC.CANCEL_STATUS = '완료'")"
same "돌려준 적립금 합계 = 쓴 적립금, 잔액 10,000" "5000	10000" "$(SQL "SELECT (SELECT SUM(POINT_AMOUNT) FROM POINT_HISTORY WHERE ORDER_NO = '$NO' AND POINT_TYPE = '복원'), TOTAL_POINT FROM MEMBER WHERE MEMBER_ID = $MID")"
same "전체 취소해도 배송 행은 남음 (점검 C20)" 1 "$(SQL "SELECT COUNT(*) FROM SHIPMENT WHERE ORDER_NO = '$NO'")"
same "재고 원래대로 (셔츠·티셔츠)" "$S105 $S101" "$(stock 105) $(stock 101)"
same "주문이력: 신청 접수·완료 4건씩 (사은품 포함), 줄상태 4건, 주문상태 1건" "4	4	4	1" "$(SQL "SELECT SUM(HISTORY_TYPE = '취소교환반품상태' AND AFTER_VALUE = '접수'), SUM(HISTORY_TYPE = '취소교환반품상태' AND AFTER_VALUE = '완료'), SUM(HISTORY_TYPE = '주문상세상태'), SUM(HISTORY_TYPE = '주문상태' AND AFTER_VALUE = '주문취소') FROM ORDER_HISTORY WHERE ORDER_NO = '$NO'")"
check "이미 취소된 주문" 409 '이미 취소된 주문' "$(call "$A" POST /api/orders/$NO/cancel-request '{"lines":[{"orderCode":2,"qty":1}]}')"
check "상세: 취소 기록 3건, 환불 완료" 200 '"claims":\[{.*"refundStatus":"완료".*"refundStatus":"완료".*"refundStatus":"완료"' "$(call "$A" GET /api/orders/$NO)"

# ── 발송 준비가 시작된 줄은 바로 취소 못 함
NO3=$(order 3 '"items":[{"productId":101,"optionSeq":1,"quantity":1}],"usePoint":0')
pay "$NO3"
SQL "INSERT INTO DISPATCH (SHIPMENT_ID, SHIPMENT_TYPE, DELIVERY_METHOD, SHIPMENT_STATUS) SELECT SHIPMENT_ID, '출고', '계약택배', '배송준비중' FROM SHIPMENT WHERE ORDER_NO = '$NO3';
     INSERT INTO DISPATCH_ITEM (DISPATCH_ID, ORDER_NO, ORDER_CODE, QUANTITY) SELECT MAX(DISPATCH_ID), '$NO3', 1, 1 FROM DISPATCH D JOIN SHIPMENT S ON S.SHIPMENT_ID = D.SHIPMENT_ID WHERE S.ORDER_NO = '$NO3'"
check "상자에 담긴 줄 → 고객센터 안내" 409 'CANCEL_SHIPPED' "$(call "$A" POST /api/orders/$NO3/cancel-request '{"lines":[{"orderCode":1,"qty":1}]}')"

rm -f "$A" "$A.body"
echo "결과: 통과 $OK, 실패 $NG"
[ "$NG" = 0 ]

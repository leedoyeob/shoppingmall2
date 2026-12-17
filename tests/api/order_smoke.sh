#!/bin/bash
# 주문·결제(가짜 PG) API 흐름 시험 (2026-12-03). 백엔드가 local 프로필로 떠 있어야 함
# 사용법: bash tests/api/order_smoke.sh [주소]   (기본 http://localhost:8081)
# 결제가 되면 샘플 재고가 실제로 줄어듦 (101 티셔츠, 103 양말, 105 셔츠 1~2개씩). 개발 DB는 tests/mysql/run.sh로 다시 만들 수 있음
# 시험 회원 1명을 가입시키고 적립금 60,000원을 넣음 (DB에 직접: 적립 이벤트 대신)
B=${1:-http://localhost:8081}
A=$(mktemp); N=$(mktemp); OK=0; NG=0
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
RECV='"receiver":{"name":"주문시험","phone":"01055556666","zipcode":"63100","roadAddress":"제주특별자치도 제주시 첨단로 1","addressDetail":"101호","message":"문 앞"}'

call "$A" GET /api/auth/csrf > /dev/null; call "$N" GET /api/auth/csrf > /dev/null
check "로그인 안 하면 주문서 못 봄"     401 LOGIN_REQUIRED "$(call "$N" POST /api/orders/sheet '{"items":[{"productId":101,"optionSeq":1,"quantity":1}]}')"

# 회원 가입·로그인
ID="o$(date +%H%M%S)$RANDOM"; ID=${ID:0:20}; PHONE="010-$(printf %04d $((RANDOM % 10000)))-$(printf %04d $((RANDOM % 10000)))"
CODE=$(call "$A" POST /api/auth/phone/send '{"phone":"'$PHONE'"}' | grep -o '"devCode":"[0-9]*"' | grep -o '[0-9]\{6\}')
call "$A" POST /api/auth/phone/verify '{"phone":"'$PHONE'","code":"'$CODE'"}' > /dev/null
TERMS=$(curl -s "$B/api/terms/signup" | grep -o '"termsId":[0-9]*' | cut -d: -f2 | paste -sd, -)
call "$A" POST /api/members '{"loginId":"'$ID'","password":"abcd1234","memberName":"주문시험","memberPhone":"'$PHONE'","memberEmail":"'$ID'@example.com","agreedTermsIds":['$TERMS']}' > /dev/null
ME=$(call "$A" POST /api/auth/login '{"loginId":"'$ID'","password":"abcd1234"}')
MID=$(val "$ME" memberId)
check "로그인" 200 gradeName "$ME"
SQL "INSERT INTO POINT_HISTORY (MEMBER_ID, POINT_TYPE, POINT_AMOUNT, BALANCE_AFTER, EXPIRE_DATE, REASON, OCCURRED_AT) VALUES ($MID, '적립', 60000, 60000, NOW() + INTERVAL 1 YEAR, '주문 시험 적립', NOW())"
STOCK101=$(SQL "SELECT STOCK_QTY FROM PRODUCT_OPTION WHERE PRODUCT_ID = 101 AND OPTION_SEQ = 1")

# 장바구니 → 주문서 (제주 + 적립금 1,000)
V=$(call "$A" POST /api/cart/items '{"items":[{"productId":101,"optionSeq":1,"quantity":2},{"productId":103,"optionSeq":1,"quantity":1}]}')
IDS=$(echo "$V" | sed '$d' | grep -o '"cartId":[0-9]*' | cut -d: -f2 | paste -sd, -)
S=$(call "$A" POST /api/orders/sheet '{"cartIds":['$IDS'],"zipcode":"63100","usePoint":1000}')
check "주문서: 장바구니 2줄"            200 '"entryPath":"장바구니"' "$S"
check "주문서: 적립금 잔액 60,000"       200 '"pointBalance":60000' "$S"
check "주문서: 제주 추가 배송비 3,000"    200 '"remoteAreaFee":3000' "$S"
check "주문서: 35,000 − 1,000 + 3,000 + 3,000 = 40,000" 200 '"finalAmount":40000' "$S"
TERMS_ID=$(echo "$S" | sed '$d' | grep -o '"notice":{"termsId":[0-9]*' | grep -o '[0-9]*$')
KEY="smoke-$ID-1"
BODY='{"cartIds":['$IDS'],'$RECV',"usePoint":1000,"agreed":true,"termsId":'$TERMS_ID',"requestKey":"'$KEY'","expectedFinalAmount":'
check "화면 금액이 다르면 막음"          409 ORDER_PRICE_CHANGED "$(call "$A" POST /api/orders "${BODY}39000}")"
check "동의 안 하면 막음"               400 ORDER_AGREE "$(call "$A" POST /api/orders "${BODY/\"agreed\":true/\"agreed\":false}40000}")"
check "적립금을 잔액보다 많이"           409 ORDER_POINT "$(call "$A" POST /api/orders "${BODY/\"usePoint\":1000/\"usePoint\":70000}40000}")"
C=$(call "$A" POST /api/orders "${BODY}40000}")
check "주문 접수"                     201 '"paid":false' "$C"
NO=$(val "$C" orderNo)
check "같은 요청 다시 → 같은 주문"       201 "\"orderNo\":\"$NO\"" "$(call "$A" POST /api/orders "${BODY}40000}")"
same "주문 1건만" 1 "$(SQL "SELECT COUNT(*) FROM ORDERS WHERE ORDER_REQUEST_KEY = '$KEY'")"
same "주문 상태·결제 상태" "주문접수	미결제" "$(SQL "SELECT O.ORDER_STATUS, P.PAY_STATUS FROM ORDERS O JOIN PAYMENT P ON P.ORDER_NO = O.ORDER_NO WHERE O.ORDER_NO = '$NO'")"
same "주문자 연락처는 암호문 + 검색값 64자" "enc:v1:	64" "$(SQL "SELECT LEFT(ORDERER_PHONE_ENC, 7), LENGTH(ORDERER_PHONE_HASH) FROM ORDERS WHERE ORDER_NO = '$NO'")"
same "주문할 때 재고는 안 뺌" "$STOCK101" "$(SQL "SELECT STOCK_QTY FROM PRODUCT_OPTION WHERE PRODUCT_ID = 101 AND OPTION_SEQ = 1")"

# 결제: 거절 → 성공 → 다시 눌러도 한 번
check "카드 거절 (시험)"               409 PAY_DECLINED "$(call "$A" POST /api/orders/$NO/pay '{"cardCompanyCode":"C01","installmentMonths":0,"idempotencyKey":"'$KEY'-p1","simulateDecline":true}')"
same "거절 기록 (한도초과)" "실패	한도초과" "$(SQL "SELECT D.APPROVAL_STATUS, D.FAIL_TYPE FROM PAYMENT_DETAIL D JOIN PAYMENT P ON P.PAYMENT_ID = D.PAYMENT_ID WHERE P.ORDER_NO = '$NO'")"
check "결제"                         200 '"paid":true' "$(call "$A" POST /api/orders/$NO/pay '{"cardCompanyCode":"C02","installmentMonths":3,"idempotencyKey":"'$KEY'-p2","simulateDecline":false}')"
check "같은 결제 요청 다시"             200 '"paid":true' "$(call "$A" POST /api/orders/$NO/pay '{"cardCompanyCode":"C02","installmentMonths":3,"idempotencyKey":"'$KEY'-p2","simulateDecline":false}')"
check "새 결제 요청 → 이미 결제됨"       200 '"paid":true' "$(call "$A" POST /api/orders/$NO/pay '{"cardCompanyCode":"C02","installmentMonths":0,"idempotencyKey":"'$KEY'-p3","simulateDecline":false}')"
same "결제 시도 2건 (실패 1, 승인 1)" "2	1" "$(SQL "SELECT COUNT(*), SUM(D.APPROVAL_STATUS = '승인') FROM PAYMENT_DETAIL D JOIN PAYMENT P ON P.PAYMENT_ID = D.PAYMENT_ID WHERE P.ORDER_NO = '$NO'")"
same "결제완료 + 상품준비중" "상품준비중	결제완료" "$(SQL "SELECT O.ORDER_STATUS, P.PAY_STATUS FROM ORDERS O JOIN PAYMENT P ON P.ORDER_NO = O.ORDER_NO WHERE O.ORDER_NO = '$NO'")"
same "재고 2개 빠짐" "$((STOCK101 - 2))" "$(SQL "SELECT STOCK_QTY FROM PRODUCT_OPTION WHERE PRODUCT_ID = 101 AND OPTION_SEQ = 1")"
same "주문차감 이력 2줄" 2 "$(SQL "SELECT COUNT(*) FROM PRODUCT_HISTORY WHERE ORDER_NO = '$NO' AND CHANGE_TYPE = '주문차감'")"
same "배송 1건 (받는 곳 = 주문)" "1	63100" "$(SQL "SELECT COUNT(*), MAX(ZIPCODE) FROM SHIPMENT WHERE ORDER_NO = '$NO'")"
same "적립금 사용 −1,000, 잔액 59,000" "-1000	59000	59000" "$(SQL "SELECT H.POINT_AMOUNT, H.BALANCE_AFTER, M.TOTAL_POINT FROM POINT_HISTORY H JOIN MEMBER M ON M.MEMBER_ID = H.MEMBER_ID WHERE H.ORDER_NO = '$NO' AND H.POINT_TYPE = '사용'")"
same "적립금 차감 내역 합계" 1000 "$(SQL "SELECT SUM(U.DEDUCT_AMOUNT) FROM POINT_USE_DETAIL U JOIN POINT_HISTORY H ON H.POINT_HISTORY_ID = U.USE_POINT_HISTORY_ID WHERE H.ORDER_NO = '$NO'")"
same "주문이력 (주문접수 → 상품준비중) 1줄" 1 "$(SQL "SELECT COUNT(*) FROM ORDER_HISTORY WHERE ORDER_NO = '$NO' AND AFTER_VALUE = '상품준비중'")"
check "주문한 줄은 장바구니에서 빠짐"     200 '"count":0' "$(call "$A" GET /api/cart/count)"
check "주문내역"                      200 "\"orderNo\":\"$NO\"" "$(call "$A" GET /api/orders)"
check "주문 상세 (카드·약속 발송일)"     200 '"cardName":"KB국민카드".*"installmentMonths":3' "$(call "$A" GET /api/orders/$NO)"
check "없는 주문"                     404 NOT_FOUND "$(call "$A" GET /api/orders/20991231-999999)"
check "로그인 안 하면 주문내역 못 봄"     401 LOGIN_REQUIRED "$(call "$N" GET /api/orders/$NO)"

# 0원 주문: 적립금으로 전부 (54,000 ≥ 50,000 이라 배송비 무료) → PG 없이 바로 결제완료
Z=$(call "$A" POST /api/orders '{"items":[{"productId":105,"optionSeq":1,"quantity":1},{"productId":101,"optionSeq":1,"quantity":1}],"receiver":{"name":"주문시험","phone":"010-5555-6666","zipcode":"06236","roadAddress":"서울 강남구 테헤란로 1","addressDetail":"","message":""},"usePoint":54000,"agreed":true,"termsId":'$TERMS_ID',"requestKey":"'$KEY'-zero","expectedFinalAmount":0}')
check "0원 주문 → 바로 결제완료"         201 '"paid":true' "$Z"
ZNO=$(val "$Z" orderNo)
same "0원 주문: 바로구매·배송 생성·잔액 5,000" "바로구매	1	5000" "$(SQL "SELECT O.ENTRY_PATH, (SELECT COUNT(*) FROM SHIPMENT S WHERE S.ORDER_NO = O.ORDER_NO), M.TOTAL_POINT FROM ORDERS O JOIN MEMBER M ON M.MEMBER_ID = O.MEMBER_ID WHERE O.ORDER_NO = '$ZNO'")"

# 결제 전 품절 → PG에 가지 않고 막음 → 고객 취소
Q=$(call "$A" POST /api/orders '{"items":[{"productId":103,"optionSeq":1,"quantity":1}],"receiver":{"name":"주문시험","phone":"010-5555-6666","zipcode":"06236","roadAddress":"서울 강남구 테헤란로 1"},"usePoint":0,"agreed":true,"termsId":'$TERMS_ID',"requestKey":"'$KEY'-so","expectedFinalAmount":8000}')
check "양말 1개 주문 (5,000 + 배송비 3,000)" 201 '"finalAmount":8000' "$Q"
QNO=$(val "$Q" orderNo)
SQL "UPDATE PRODUCT_OPTION SET OPTION_STATUS = '품절' WHERE PRODUCT_ID = 103 AND OPTION_SEQ = 1"
check "결제 직전 품절 → 결제 안 함"       409 PAY_STOCK "$(call "$A" POST /api/orders/$QNO/pay '{"cardCompanyCode":"C01","installmentMonths":0,"idempotencyKey":"'$KEY'-so-p","simulateDecline":false}')"
SQL "UPDATE PRODUCT_OPTION SET OPTION_STATUS = '판매중' WHERE PRODUCT_ID = 103 AND OPTION_SEQ = 1"
same "PG에 가지 않아 결제 시도 0건" 0 "$(SQL "SELECT COUNT(*) FROM PAYMENT_DETAIL D JOIN PAYMENT P ON P.PAYMENT_ID = D.PAYMENT_ID WHERE P.ORDER_NO = '$QNO'")"
check "결제 전 고객 취소"              204 '' "$(call "$A" POST /api/orders/$QNO/cancel)"
same "주문취소·고객취소·이력" "주문취소	고객취소	1" "$(SQL "SELECT ORDER_STATUS, CANCEL_TYPE, (SELECT COUNT(*) FROM ORDER_HISTORY H WHERE H.ORDER_NO = O.ORDER_NO AND H.ACTOR = '고객') FROM ORDERS O WHERE ORDER_NO = '$QNO'")"
check "취소한 주문은 결제 못 함"         409 ORDER_CANCELED "$(call "$A" POST /api/orders/$QNO/pay '{"cardCompanyCode":"C01","installmentMonths":0,"idempotencyKey":"'$KEY'-so-p2","simulateDecline":false}')"
check "결제한 주문은 이 방법으로 취소 못 함" 409 ORDER_PAID "$(call "$A" POST /api/orders/$NO/cancel)"

rm -f "$A" "$A.body" "$N" "$N.body"
echo "결과: 통과 $OK, 실패 $NG"
[ "$NG" = 0 ]

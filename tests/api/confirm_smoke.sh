#!/bin/bash
# 구매확정 API 흐름 시험 (2026-12-08). 백엔드가 local 프로필로 떠 있어야 함 (샘플 관리자 비밀번호 admin1234!)
# 사용법: bash tests/api/confirm_smoke.sh [주소]
# 주문 A: 티셔츠 101 ×2 + 셔츠 105 ×1 → 받기 전 막음 → 받음 → 반품 신청 중 막음 → 철회 → 남의 주문 막음 → 구매확정·적립 → 다시 못 함 · 반품 못 함
# 주문 B: 101 ×2 중 1개를 발송 전 취소 → 남은 수량 몫만 적립
# 주문 C: 7일 기준으로는 아직 → 개발용으로 0일 기준 자동 처리 → 자동 구매확정 (처리 주체 시스템)
# 샘플 재고가 줄어든 채로 남음 → tests/mysql/run.sh로 되돌림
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
ADDR='"receiver":{"name":"확정시험","phone":"010-7777-8888","zipcode":"06236","roadAddress":"서울 강남구 테헤란로 1"}'
order() {  # order 요청키 본문(items 등) → 주문번호 (결제 전)
  local s t f
  s=$(call "$A" POST /api/orders/sheet "{$2}")
  t=$(echo "$s" | sed '$d' | grep -o '"notice":{"termsId":[0-9]*' | grep -o '[0-9]*$')
  f=$(echo "$s" | sed '$d' | grep -o '"pricing":{[^}]*' | grep -o '"finalAmount":[0-9]*' | cut -d: -f2)
  val "$(call "$A" POST /api/orders "{$2,$ADDR,\"agreed\":true,\"termsId\":$t,\"requestKey\":\"cf-$ID-$1\",\"expectedFinalAmount\":$f}")" orderNo
}
pay() { call "$A" POST /api/orders/$1/pay '{"cardCompanyCode":"C03","installmentMonths":0,"idempotencyKey":"cf-'$ID'-'$1'","simulateDecline":false}' > /dev/null; }
signup() {  # signup 쿠키파일 아이디 → 가입·로그인
  local j=$1 id=$2 phone code terms
  phone="010-$(printf %04d $((RANDOM % 10000)))-$(printf %04d $((RANDOM % 10000)))"
  call "$j" GET /api/auth/csrf > /dev/null
  code=$(call "$j" POST /api/auth/phone/send '{"phone":"'$phone'"}' | grep -o '"devCode":"[0-9]*"' | grep -o '[0-9]\{6\}')
  call "$j" POST /api/auth/phone/verify '{"phone":"'$phone'","code":"'$code'"}' > /dev/null
  terms=$(curl -s "$B/api/terms/signup" | grep -o '"termsId":[0-9]*' | cut -d: -f2 | paste -sd, -)
  call "$j" POST /api/members '{"loginId":"'$id'","password":"abcd1234","memberName":"확정시험","memberPhone":"'$phone'","agreedTermsIds":['$terms']}' > /dev/null
  call "$j" POST /api/auth/login '{"loginId":"'$id'","password":"abcd1234"}' > /dev/null
}
TN() { echo "$1$(date +%H%M%S)$(printf %05d $RANDOM)"; }
deliver() {  # deliver 주문번호 줄들(JSON) → 한 상자로 보내고 받음
  local b
  b=$(val "$(call "$J2" POST /api/admin/orders/$1/boxes "{\"lines\":$2}")" dispatchId)
  call "$J2" PUT /api/admin/boxes/$b/tracking '{"carrierCode":"04","trackingNo":"'$(TN 8)'"}' > /dev/null
  call "$J2" POST /api/admin/boxes/$b/ship > /dev/null
  call "$J2" POST /api/admin/boxes/$b/deliver > /dev/null
  echo "$b"
}
MID() { SQL "SELECT MEMBER_ID FROM MEMBER WHERE LOGIN_ID = '$1'"; }
BAL() { SQL "SELECT IFNULL(SUM(POINT_AMOUNT), 0) FROM POINT_HISTORY WHERE MEMBER_ID = $1 AND POINT_TYPE <> '적립예정'"; }

ID="c$(date +%H%M%S)$RANDOM"; ID=${ID:0:20}
signup "$A" "$ID"; M=$(MID "$ID")
J2=$(mktemp); call "$J2" GET /api/auth/csrf > /dev/null
alogin "$J2" '{"adminId":"admin02","password":"admin1234!"}' > /dev/null

# ── 주문 A
NO=$(order 1 '"items":[{"productId":101,"optionSeq":1,"quantity":2},{"productId":105,"optionSeq":1,"quantity":1}],"usePoint":0')
pay "$NO"
EARN=$(SQL "SELECT SUM(ITEM_POINT) FROM ORDER_DETAIL WHERE ORDER_NO = '$NO'")
check "받기 전에는 구매확정 못 함" 409 '모두 받은 뒤' "$(call "$A" POST /api/orders/$NO/confirm)"
check "받기 전 상세: 누를 수 없음" 200 '"confirm":{"confirmable":false' "$(call "$A" GET /api/orders/$NO)"
deliver "$NO" '[{"orderCode":1,"qty":2},{"orderCode":2,"qty":1}]' > /dev/null
same "주문 배송완료" "배송완료" "$(SQL "SELECT ORDER_STATUS FROM ORDERS WHERE ORDER_NO = '$NO'")"
D=$(call "$A" GET /api/orders/$NO)
check "받은 뒤 상세: 누를 수 있음 · 적립 예정 · 자동 확정 예정" 200 "\"confirm\":{\"confirmable\":true,\"why\":null,\"earnPoint\":$EARN,\"autoAt\":\"" "$D"
AUTO=$(echo "$D" | grep -o '"autoAt":"[^"]*"' | cut -d'"' -f4 | cut -c1-16)
same "자동 확정 = 받은 때 + 7일" "$(SQL "SELECT DATE_FORMAT(MAX(DELIVERED_AT) + INTERVAL 7 DAY, '%Y-%m-%dT%H:%i') FROM DISPATCH S JOIN SHIPMENT H ON H.SHIPMENT_ID = S.SHIPMENT_ID WHERE H.ORDER_NO = '$NO'")" "$AUTO"

R=$(call "$A" POST /api/orders/$NO/return-request '{"type":"반품","reasonType":"단순변심","feeMethod":"환불금차감","lines":[{"orderCode":1,"qty":1}]}')
C1=$(echo "$R" | grep -o '"claimIds":\[[0-9]*' | grep -o '[0-9]*$')
check "반품 신청 중에는 구매확정 못 함" 409 '진행 중인 반품' "$(call "$A" POST /api/orders/$NO/confirm)"
check "반품 신청 중 상세: 이유 보여 줌" 200 '"confirmable":false,"why":"진행 중인 반품' "$(call "$A" GET /api/orders/$NO)"
call "$A" POST /api/orders/$NO/claims/$C1/withdraw > /dev/null
check "철회하면 다시 누를 수 있음" 200 '"confirmable":true' "$(call "$A" GET /api/orders/$NO)"

O=$(mktemp); signup "$O" "o${ID:1}"
check "남의 주문은 구매확정 못 함" 404 '주문을 찾을 수 없' "$(call "$O" POST /api/orders/$NO/confirm)"
check "로그인 안 하면 못 함" 401 '' "$(J=$(mktemp); call "$J" GET /api/auth/csrf > /dev/null; call "$J" POST /api/orders/$NO/confirm)"

B0=$(BAL "$M")
R=$(call "$A" POST /api/orders/$NO/confirm)
check "구매확정 → 적립 안내" 200 "\"earnedPoint\":$EARN,\"expireDate\":\"$(SQL "SELECT CURDATE() + INTERVAL 365 DAY")\".*적립금" "$R"
same "주문: 구매확정 · 확정일시" "구매확정	1" "$(SQL "SELECT ORDER_STATUS, CONFIRMED_AT IS NOT NULL FROM ORDERS WHERE ORDER_NO = '$NO'")"
same "줄 3개 모두 줄구매확정일시 (상품 2 + 5만원 이상 사은품 1)" 3 "$(SQL "SELECT COUNT(*) FROM ORDER_DETAIL WHERE ORDER_NO = '$NO' AND ITEM_CONFIRMED_AT IS NOT NULL")"
same "주문이력: 배송완료 → 구매확정 (고객)" "배송완료	구매확정	고객	고객 구매확정" "$(SQL "SELECT BEFORE_VALUE, AFTER_VALUE, ACTOR, REASON FROM ORDER_HISTORY WHERE ORDER_NO = '$NO' AND AFTER_VALUE = '구매확정'")"
same "적립금내역: 적립 1행 · 잔액 · 만료 1년" "적립	$EARN	$((B0 + EARN))	1" "$(SQL "SELECT POINT_TYPE, POINT_AMOUNT, BALANCE_AFTER, EXPIRE_DATE = CURDATE() + INTERVAL 365 DAY FROM POINT_HISTORY WHERE ORDER_NO = '$NO' AND POINT_TYPE = '적립'")"
same "회원 잔액 늘어남" $((B0 + EARN)) "$(BAL "$M")"
check "확정 뒤 상세: 확정일시 · 받은 적립금, 반품 신청 없음" 200 "\"returns\":{\"returnable\":{}.*\"confirmedAt\":\"[0-9-]*T.*\"earnedPoint\":$EARN" "$(call "$A" GET /api/orders/$NO)"
check "다시 누르면 막음" 409 '이미 구매확정' "$(call "$A" POST /api/orders/$NO/confirm)"
same "두 번 눌러도 적립은 1행" 1 "$(SQL "SELECT COUNT(*) FROM POINT_HISTORY WHERE ORDER_NO = '$NO' AND POINT_TYPE = '적립'")"
check "확정 뒤 반품 신청 못 함" 409 '구매확정한 주문은' "$(call "$A" POST /api/orders/$NO/return-request/preview '{"type":"반품","reasonType":"단순변심","lines":[{"orderCode":1,"qty":1}]}')"

# ── 주문 B: 1개는 발송 전 취소 → 남은 1개 몫만 적립
NB=$(order 2 '"items":[{"productId":101,"optionSeq":1,"quantity":2}],"usePoint":0')
pay "$NB"
call "$A" POST /api/orders/$NB/cancel-request '{"lines":[{"orderCode":1,"qty":1}]}' > /dev/null
same "1개 취소됨" 1 "$(SQL "SELECT CANCELED_QTY FROM ORDER_DETAIL WHERE ORDER_NO = '$NB'")"
deliver "$NB" '[{"orderCode":1,"qty":1}]' > /dev/null
HALF=$(SQL "SELECT FLOOR(ITEM_POINT * 1 / 2) FROM ORDER_DETAIL WHERE ORDER_NO = '$NB'")
check "B 상세: 남은 수량 몫만 적립 예정" 200 "\"earnPoint\":$HALF," "$(call "$A" GET /api/orders/$NB)"
check "B 구매확정 → 남은 몫 적립" 200 "\"earnedPoint\":$HALF," "$(call "$A" POST /api/orders/$NB/confirm)"
same "B 적립금내역" "$HALF" "$(SQL "SELECT POINT_AMOUNT FROM POINT_HISTORY WHERE ORDER_NO = '$NB' AND POINT_TYPE = '적립'")"

# ── 주문 C: 자동 구매확정
NC=$(order 3 '"items":[{"productId":105,"optionSeq":1,"quantity":1}],"usePoint":0')
pay "$NC"
deliver "$NC" '[{"orderCode":1,"qty":1}]' > /dev/null
EC=$(SQL "SELECT ITEM_POINT FROM ORDER_DETAIL WHERE ORDER_NO = '$NC'")
check "아직 7일 안 지남 → 자동 대상 아님" 200 '"confirmed":' "$(call "$A" POST /api/dev/jobs/auto-confirm)"
same "C는 아직 배송완료" "배송완료" "$(SQL "SELECT ORDER_STATUS FROM ORDERS WHERE ORDER_NO = '$NC'")"
check "0일 기준으로 자동 구매확정 돌림 (보낸 상자의 날짜는 DB가 잠가서 못 되돌림)" 200 '"confirmed":[1-9]' "$(call "$A" POST "/api/dev/jobs/auto-confirm?days=0")"
same "C 구매확정 · 주문이력 처리 주체 시스템" "구매확정	시스템" "$(SQL "SELECT O.ORDER_STATUS, H.ACTOR FROM ORDERS O JOIN ORDER_HISTORY H ON H.ORDER_NO = O.ORDER_NO AND H.AFTER_VALUE = '구매확정' WHERE O.ORDER_NO = '$NC'")"
same "C 자동 적립" "$EC	SYSTEM" "$(SQL "SELECT POINT_AMOUNT, CREATED_BY FROM POINT_HISTORY WHERE ORDER_NO = '$NC' AND POINT_TYPE = '적립'")"
check "다시 돌려도 C는 그대로" 200 '"confirmed":' "$(call "$A" POST /api/dev/jobs/auto-confirm)"
same "C 적립은 1행" 1 "$(SQL "SELECT COUNT(*) FROM POINT_HISTORY WHERE ORDER_NO = '$NC' AND POINT_TYPE = '적립'")"

# ── 적립 잔액이 처음부터 끝까지 맞는지 (DB 점검과 같은 기준)
same "회원 적립금 잔액 = 마지막 행 잔액" "$(BAL "$M")" "$(SQL "SELECT BALANCE_AFTER FROM POINT_HISTORY WHERE MEMBER_ID = $M AND POINT_TYPE <> '적립예정' ORDER BY POINT_HISTORY_ID DESC LIMIT 1")"

echo "결과: 통과 $OK, 실패 $NG"

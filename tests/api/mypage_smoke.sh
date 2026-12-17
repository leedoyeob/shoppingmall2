#!/bin/bash
# 마이페이지 API 흐름 시험 (배송지·적립금) (2026-12-08). 백엔드가 local 프로필로 떠 있어야 함 (샘플 관리자 비밀번호 admin1234!)
# 사용법: bash tests/api/mypage_smoke.sh [주소]
# 배송지: 없음 → 첫 배송지는 기본 → 둘째를 기본으로 → 기본 하나만 → 고침 → 남의 배송지 막음 → 기본 지우면 남은 것이 기본 → 10곳 넘게 막음 → 값 확인 → 주문서에 보임
# 적립금: 주문·결제 → 적립 예정 → 받음 → 구매확정 → 남은 금액·내역·만료일 → 적립금 쓰는 주문 → 사용 내역·적립 건 남은 금액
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

ADR='{"alias":"집","receiverName":"마이시험","receiverPhone":"01012345678","zipcode":"06236","baseAddress":"서울 강남구 테헤란로 1","detailAddress":"101호"}'
ADR2='{"alias":"회사","receiverName":"마이시험","receiverPhone":"010-2222-3333","receiverTel":"02-123-4567","zipcode":"04524","baseAddress":"서울 중구 세종대로 110","makeDefault":true}'
ids() { echo "$1" | sed '$d' | grep -o '"addressId":[0-9]*' | cut -d: -f2; }

# ── 배송지
check "처음엔 없음"                 200 '^\[\]$' "$(call "$A" GET /api/mypage/addresses)"
R=$(call "$A" POST /api/mypage/addresses "$ADR"); A1=$(ids "$R")
check "첫 배송지 → 기본"            200 '"isDefault":true,"alias":"집"' "$R"
check "  휴대폰 모양 맞춤"          200 '"receiverPhone":"010-1234-5678"' "$R"
R=$(call "$A" POST /api/mypage/addresses "$ADR2"); A2=$(ids "$R" | head -1)
check "둘째를 기본으로 (기본이 맨 앞)" 200 '^\[{"addressId":'$A2',"isDefault":true' "$R"
same "  기본은 하나"               1 "$(SQL "SELECT COUNT(*) FROM ADDRESS_BOOK WHERE MEMBER_ID = $M AND DEFAULT_YN = 'Y'")"
check "기본 바꾸기"                 200 '^\[{"addressId":'$A1',"isDefault":true' "$(call "$A" POST /api/mypage/addresses/$A1/default)"
check "고치기"                      200 '"alias":"본가"' "$(call "$A" PUT /api/mypage/addresses/$A1 "${ADR/집/본가}")"
check "  고쳐도 기본 그대로"        200 '"isDefault":true,"alias":"본가"' "$(call "$A" GET /api/mypage/addresses)"
check "우편번호 4자리"              400 '우편번호' "$(call "$A" POST /api/mypage/addresses "${ADR/06236/0623}")"
check "휴대폰 모양 틀림"            400 PHONE_FORMAT "$(call "$A" POST /api/mypage/addresses "${ADR/01012345678/12345}")"
check "전화번호에 글자"             400 '숫자와' "$(call "$A" POST /api/mypage/addresses "${ADR2/02-123-4567/02-abc}")"
check "받는 분 없음"                400 '받는 분' "$(call "$A" POST /api/mypage/addresses "${ADR/\"receiverName\":\"마이시험\"/\"receiverName\":\" \"}")"
O=$(mktemp); signup "$O" "o${ID:1}"
check "남의 배송지 고치기"          404 '' "$(call "$O" PUT /api/mypage/addresses/$A1 "$ADR")"
check "남의 배송지 지우기"          404 '' "$(call "$O" DELETE /api/mypage/addresses/$A1)"
check "남의 배송지를 기본으로"      404 '' "$(call "$O" POST /api/mypage/addresses/$A1/default)"
check "  남의 목록엔 안 보임"       200 '^\[\]$' "$(call "$O" GET /api/mypage/addresses)"
check "기본 지우기 → 남은 것이 기본" 200 '^\[{"addressId":'$A2',"isDefault":true' "$(call "$A" DELETE /api/mypage/addresses/$A1)"
for i in 2 3 4 5 6 7 8 9 10; do call "$A" POST /api/mypage/addresses "${ADR/집/집$i}" > /dev/null; done
same "10곳 저장"                    10 "$(SQL "SELECT COUNT(*) FROM ADDRESS_BOOK WHERE MEMBER_ID = $M")"
check "11번째는 막음"               409 ADDRESS_FULL "$(call "$A" POST /api/mypage/addresses "$ADR")"
check "주문서에 저장 배송지"        200 '"addresses":\[{"addressId":'$A2 "$(call "$A" POST /api/orders/sheet '{"items":[{"productId":105,"optionSeq":1,"quantity":1}]}')"
check "로그인 없이"                 401 '' "$(curl -s -w '\n%{http_code}' $B/api/mypage/addresses)"

# ── 적립금
check "처음 적립금 0"               200 '"summary":{"balance":0,"pending":0,"expiringSoon":0,"nextExpireDate":null},"soonDays":30,"history":\[\]' "$(call "$A" GET /api/mypage/points)"
NO=$(order 1 '"items":[{"productId":101,"optionSeq":1,"quantity":2}],"usePoint":0')
pay "$NO"
EARN=$(SQL "SELECT SUM(ITEM_POINT) FROM ORDER_DETAIL WHERE ORDER_NO = '$NO'")
check "결제 뒤: 적립 예정"          200 "\"balance\":0,\"pending\":$EARN," "$(call "$A" GET /api/mypage/points)"
deliver "$NO" '[{"orderCode":1,"qty":2}]' > /dev/null
call "$A" POST /api/orders/$NO/confirm > /dev/null
EXP=$(SQL "SELECT CURDATE() + INTERVAL 365 DAY")
P=$(call "$A" GET /api/mypage/points)
check "구매확정 뒤: 남은 금액"      200 "\"balance\":$EARN,\"pending\":0," "$P"
check "  내역 적립 1행 (만료일·남은 금액)" 200 "\"history\":\[{\"pointHistoryId\":[0-9]*,\"occurredAt\":\"[^\"]*\",\"pointType\":\"적립\",\"pointAmount\":$EARN,\"balanceAfter\":$EARN,\"reason\":\"[^\"]*\",\"orderNo\":\"$NO\",\"expireDate\":\"$EXP\",\"remain\":$EARN}\]" "$P"
check "  다음 만료일"              200 "\"nextExpireDate\":\"$EXP\"" "$P"
NO2=$(order 2 '"items":[{"productId":105,"optionSeq":1,"quantity":1}],"usePoint":'$EARN)
pay "$NO2"
P=$(call "$A" GET /api/mypage/points)
check "적립금 쓴 뒤: 남은 금액 0"   200 '"balance":0,' "$P"
check "  사용 내역이 맨 앞"         200 "\"history\":\[{\"pointHistoryId\":[0-9]*,\"occurredAt\":\"[^\"]*\",\"pointType\":\"사용\",\"pointAmount\":-$EARN,\"balanceAfter\":0,\"reason\":\"[^\"]*\",\"orderNo\":\"$NO2\",\"expireDate\":null,\"remain\":null}" "$P"
check "  적립 건 남은 금액 0"       200 "\"pointType\":\"적립\",[^}]*\"remain\":0}" "$P"
check "  다음 만료일 없음 (다 씀)"  200 '"nextExpireDate":null' "$P"
check "남의 적립금은 0"             200 '"balance":0,"pending":0' "$(call "$O" GET /api/mypage/points)"

echo "== 통과 $OK / 실패 $NG"
rm -f "$A" "$A.body" "$J2" "$J2.body" "$O" "$O.body"
[ "$NG" = 0 ]

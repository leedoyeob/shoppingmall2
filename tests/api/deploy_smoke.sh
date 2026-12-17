#!/bin/bash
# 공개 데모(deploy/) 점검: 화면·API가 한 주소로 열리는지, 데모 계정으로 주문·결제하고 관리자가 그 주문을 보는지 (2026-12-17)
# DB를 직접 보지 않아서 서버에 올린 뒤에도 그대로 돌릴 수 있음. 주문이 1건 생김 (매일 초기화로 지워짐)
# 사용법: bash tests/api/deploy_smoke.sh https://내도메인     (내 PC에서 deploy를 띄웠으면 http://localhost:8088)
B=${1:?주소를 넣어 주세요 (예: https://3-35-10-20.sslip.io)}
B=${B%/}
C=$(mktemp); A=$(mktemp); OK=0; NG=0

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
val() { echo "$1" | sed '$d' | grep -o "\"$2\":[^,}]*" | head -1 | cut -d: -f2- | tr -d '"'; }
page() { curl -s -o /dev/null -w '%{http_code} %{content_type}' "$B$1"; }

# 1. 화면: 어느 주소든 React index.html (새로 고침해도 404가 아님)
for p in / /shop /products/1001 /login /mypage/orders /admin/login; do
  r=$(page "$p"); if [[ "$r" == 200\ text/html* ]]; then OK=$((OK+1)); echo "OK  화면 $p"; else NG=$((NG+1)); echo "NG  화면 $p ($r)"; fi
done
check "데모 안내 켜짐"                 200 '"enabled":true' "$(call "$C" GET /api/demo)"
check "상품 목록"                      200 '"productId"' "$(call "$C" GET '/api/products?size=4')"

# 2. 데모 고객: 로그인 → 장바구니 → 주문서 → 주문 → 카드 결제 (가짜 PG)
call "$C" GET /api/auth/csrf > /dev/null
check "데모 고객 로그인 (user1)"        200 '"memberName"' "$(call "$C" POST /api/auth/login '{"loginId":"user1","password":"user1234"}')"
V=$(call "$C" POST /api/cart/items '{"items":[{"productId":101,"optionSeq":1,"quantity":1}]}')
check "장바구니 담기"                   201 '"cartId"' "$V"
IDS=$(echo "$V" | sed '$d' | grep -o '"cartId":[0-9]*' | cut -d: -f2 | paste -sd, -)
S=$(call "$C" POST /api/orders/sheet '{"cartIds":['$IDS'],"zipcode":"06236","usePoint":0}')
check "주문서"                         200 '"finalAmount"' "$S"
AMT=$(val "$S" finalAmount); TERMS=$(echo "$S" | sed '$d' | grep -o '"notice":{"termsId":[0-9]*' | grep -o '[0-9]*$')
KEY="deploy-$(date +%s)"
RECV='"receiver":{"name":"데모점검","phone":"01055556666","zipcode":"06236","roadAddress":"서울특별시 강남구 테헤란로 1","addressDetail":"101호","message":"문 앞"}'
O=$(call "$C" POST /api/orders '{"cartIds":['$IDS'],'"$RECV"',"usePoint":0,"agreed":true,"termsId":'$TERMS',"requestKey":"'$KEY'","expectedFinalAmount":'$AMT'}')
check "주문 접수"                      201 '"orderNo"' "$O"
NO=$(val "$O" orderNo)
check "카드 결제"                      200 '"paid":true' "$(call "$C" POST /api/orders/$NO/pay '{"cardCompanyCode":"C02","installmentMonths":0,"idempotencyKey":"'$KEY'-p","simulateDecline":false}')"
check "내 주문에 보임"                  200 "$NO" "$(call "$C" GET /api/orders)"

# 3. 데모 관리자: 비밀번호 → 2차 인증(화면에 보여 주는 번호) → 방금 주문
call "$A" GET /api/auth/csrf > /dev/null
L=$(call "$A" POST /api/admin/auth/login '{"adminId":"admin02","password":"admin1234!"}')
CODE=$(echo "$L" | sed '$d' | grep -o '"devCode":"[0-9]*"' | cut -d'"' -f4)
check "관리자 비밀번호 단계 (인증번호를 보여 줌)" 200 '"devCode"' "$L"
check "관리자 2차 인증"                 200 '"adminId"' "$(call "$A" POST /api/admin/auth/otp "{\"code\":\"$CODE\"}")"
check "관리자: 방금 주문 = 상품준비중"     200 '상품준비중' "$(call "$A" GET /api/admin/orders/$NO)"
check "관리자: 대시보드 통계"            200 '' "$(call "$A" GET /api/admin/stats/overview)"

echo "----- 통과 $OK / 실패 $NG   (주문 $NO)"
rm -f "$C" "$C.body" "$A" "$A.body"
[ $NG -eq 0 ]

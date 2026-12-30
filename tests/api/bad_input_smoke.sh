#!/bin/bash
# 잘못된 입력 시험 (2026-12-30): 이상한 값을 보내도 500이 아니라 400으로 답하는지. 백엔드가 local 프로필로 떠 있어야 함
#   전에는 아주 큰 쪽 번호(음수 OFFSET), 목록 안의 null, 빠진 고를 값, 파일이 아닌 요청이 서버 오류(500)였음
# 사용법: bash tests/api/bad_input_smoke.sh [주소]
B=${1:-http://localhost:8081}
. "$(dirname "$0")/admin_login.sh"
A=$(mktemp); J=$(mktemp); OK=0; NG=0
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
BIG=2147483647
call "$A" GET /api/auth/csrf > /dev/null; call "$J" GET /api/auth/csrf > /dev/null

echo "── 손님"
check "후기: 아주 큰 쪽" 200 '"items":\[\]' "$(call "$A" GET "/api/products/101/reviews?page=$BIG")"
check "상품문의: 아주 큰 쪽" 200 '"rows":\[\]' "$(call "$A" GET "/api/products/101/qna?page=$BIG")"
check "장바구니: 목록 안 null" 400 '"code":"VALIDATION"' "$(call "$A" POST /api/cart/items '{"items":[null]}')"
check "결제 알림: 본문 null" 400 '"code":"VALIDATION"' "$(call "$A" POST /api/pg/webhook 'null')"

echo "── 관리자"
alogin "$J" '{"adminId":"admin02","password":"admin1234!"}' > /dev/null
for p in products stock receipts nonsale stocktakes members coupons reviews inquiries notifications logs orders; do
  check "관리자 $p: 아주 큰 쪽" 200 '"rows":\[\]' "$(call "$J" GET "/api/admin/$p?page=$BIG")"
done
check "기록: 있을 수 없는 날짜" 400 '"code":"VALIDATION"' "$(call "$J" GET "/api/admin/logs?from=-1000-01-01")"
check "기록: 날짜 자리에 글자" 400 '"code":"BAD_REQUEST"' "$(call "$J" GET "/api/admin/logs?from=abc")"
check "상품 상태: 값 빠짐" 400 '"code":"VALIDATION"' "$(call "$J" POST /api/admin/products/101/status '{}')"
check "옵션: 값 빠짐" 400 '"code":"VALIDATION"' "$(call "$J" PUT /api/admin/products/101/options/1 '{}')"
check "사진: 파일이 아닌 요청" 400 '"code":"BAD_REQUEST"' "$(call "$J" POST /api/admin/products/101/images '{}')"
check "지역 배송비: 값 빠짐" 400 '"code":"AREA_TYPE"' "$(call "$J" POST /api/admin/settings/shipping/areas '{}')"
check "등급: 상태 빠짐" 400 '"code":"GRADE_STATUS"' "$(call "$J" POST /api/admin/settings/grades '{"gradeName":"시험","gradeLevel":5}')"
check "검수: 결과 빠짐" 400 '"code":"INSPECT_RESULT"' "$(call "$J" POST /api/admin/claims/1/inspect '{"grade":"A","restockQty":1,"quarantineQty":0}')"
rm -f "$A" "$A.body" "$J" "$J.body"
echo "== $OK 통과, $NG 실패"

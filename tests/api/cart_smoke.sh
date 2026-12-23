#!/bin/bash
# 장바구니 API 흐름 시험 (2026-12-03). 백엔드가 local 프로필로 떠 있어야 함
# 사용법: bash tests/api/cart_smoke.sh [주소]   (기본 http://localhost:8081)
# 샘플 상품: 105 옥스퍼드 셔츠 (옵션 1 블루 L 재고 9, 옵션 4 블루 M 품절), 107 비매품
# 시험이 끝나면 만든 장바구니 줄을 지움 (회원 1명은 가입되어 남음)
B=${1:-http://localhost:8081}
A=$(mktemp); G2=$(mktemp); OK=0; NG=0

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
cartid() { echo "$1" | sed '$d' | grep -o '"cartId":[0-9]*,"productId":'"$2"',"optionSeq":'"$3" | grep -o '^"cartId":[0-9]*' | cut -d: -f2; }

call "$A" GET /api/auth/csrf > /dev/null; call "$G2" GET /api/auth/csrf > /dev/null

bash "$(dirname "$0")/reset_stock.sh" "$B"   # 시험 상품 재고를 출발점으로 (다른 시험이 주문·취소에 씀)

check "빈 장바구니"                 200 '"items":\[\]'  "$(call "$A" GET /api/cart)"
check "비회원으로 담기"              201 '"quantity":2.*"orderable":true' "$(call "$A" POST /api/cart/items '{"items":[{"productId":105,"optionSeq":1,"quantity":2}]}')"
grep -q GUEST_CART "$A" && { OK=$((OK+1)); echo "OK  비회원 쿠키 생김"; } || { NG=$((NG+1)); echo "NG  비회원 쿠키 없음"; }
check "같은 옵션 다시 담기 → 한 줄"   201 '"quantity":5'   "$(call "$A" POST /api/cart/items '{"items":[{"productId":105,"optionSeq":1,"quantity":3}]}')"
check "재고(9) 넘게 담기"            409 CART_STOCK      "$(call "$A" POST /api/cart/items '{"items":[{"productId":105,"optionSeq":1,"quantity":5}]}')"
check "품절 옵션 담기"              409 CART_NOT_BUYABLE "$(call "$A" POST /api/cart/items '{"items":[{"productId":105,"optionSeq":4,"quantity":1}]}')"
check "비매품 담기"                 409 CART_NOT_BUYABLE "$(call "$A" POST /api/cart/items '{"items":[{"productId":107,"optionSeq":1,"quantity":1}]}')"
check "수량 0"                    400 CART_QTY        "$(call "$A" POST /api/cart/items '{"items":[{"productId":105,"optionSeq":1,"quantity":0}]}')"
V=$(call "$A" POST /api/cart/items '{"items":[{"productId":103,"optionSeq":1,"quantity":1}]}')
check "두 상품: 상품금액·배송비"      201 '"productAmount":200000\|"productAmount":200000' "$V"
check "합계 39,000×5 + 5,000 = 200,000 → 기준금액충족" 201 '"freeShippingReason":"기준금액충족"' "$V"
C105=$(cartid "$V" 105 1); C103=$(cartid "$V" 103 1)
check "수량 1로 줄이기 → 유료 배송"   200 '"deliveryFee":3000' "$(call "$A" PATCH /api/cart/items/$C105 '{"quantity":1}')"
check "무료까지 남은 금액"            200 '"remainForFree":6000' "$(call "$A" GET /api/cart)"
check "재고 넘게 고치기"             409 CART_STOCK      "$(call "$A" PATCH /api/cart/items/$C105 '{"quantity":10}')"
check "한 줄 선택 해제 → 금액 빠짐"   200 '"productAmount":5000' "$(call "$A" PATCH /api/cart/items/$C105 '{"selected":false}')"
check "전체 선택"                  200 '"selectedCount":2' "$(call "$A" PUT /api/cart/selection '{"selected":true}')"

# 다른 사람(다른 비회원)은 이 줄을 못 고치고 못 지움
call "$G2" POST /api/cart/items '{"items":[{"productId":101,"optionSeq":1,"quantity":1}]}' > /dev/null
call "$G2" PATCH /api/cart/items/$C105 '{"quantity":3}' > /dev/null
call "$G2" DELETE "/api/cart/items?ids=$C105" > /dev/null
check "남의 줄은 안 바뀜"            200 '"cartId":'$C105',"productId":105,"optionSeq":1,"productName":"[^"]*","colorName":"[^"]*","sizeName":"[^"]*","imageUrl":[^,]*,"quantity":1' "$(call "$A" GET /api/cart)"
check "다른 비회원 장바구니는 따로"    200 '"itemCount":1' "$(call "$G2" GET /api/cart)"

# 회원가입 → 로그인하면 비회원 장바구니가 회원 것으로 합쳐짐
ID="c$(date +%H%M%S)$RANDOM"; ID=${ID:0:20}; PHONE="010-$(printf %04d $((RANDOM % 10000)))-$(printf %04d $((RANDOM % 10000)))"
CODE=$(call "$A" POST /api/auth/phone/send '{"phone":"'$PHONE'"}' | grep -o '"devCode":"[0-9]*"' | grep -o '[0-9]\{6\}')
call "$A" POST /api/auth/phone/verify '{"phone":"'$PHONE'","code":"'$CODE'"}' > /dev/null
TERMS=$(curl -s "$B/api/terms/signup" | grep -o '"termsId":[0-9]*' | cut -d: -f2 | paste -sd, -)
call "$A" POST /api/members '{"loginId":"'$ID'","password":"shop-test-77","memberName":"장바구니","memberPhone":"'$PHONE'","agreedTermsIds":['$TERMS']}' > /dev/null
check "로그인"                     200 gradeName "$(call "$A" POST /api/auth/login '{"loginId":"'$ID'","password":"shop-test-77"}')"
grep -q "GUEST_CART	[0-9a-f]" "$A" && { NG=$((NG+1)); echo "NG  로그인 뒤 비회원 쿠키가 남음"; } || { OK=$((OK+1)); echo "OK  로그인 뒤 비회원 쿠키 지움"; }
check "회원 장바구니로 합쳐짐 (2줄)"   200 '"itemCount":2' "$(call "$A" GET /api/cart)"
check "담기 수 표시"                200 '"count":2' "$(call "$A" GET /api/cart/count)"
V=$(call "$A" GET /api/cart); M105=$(cartid "$V" 105 1); M103=$(cartid "$V" 103 1)
check "선택 삭제"                  200 '"itemCount":0' "$(call "$A" DELETE "/api/cart/items?ids=$M105,$M103")"

# 정리: 다른 비회원 줄
G2C=$(cartid "$(call "$G2" GET /api/cart)" 101 1); [ -n "$G2C" ] && call "$G2" DELETE "/api/cart/items?ids=$G2C" > /dev/null

echo "결과: 통과 $OK, 실패 $NG"
rm -f "$A" "$A.body" "$G2" "$G2.body"
[ $NG -eq 0 ]

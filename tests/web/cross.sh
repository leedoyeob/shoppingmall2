#!/bin/bash
# 소비자(web/ 8090)에서 주문·결제 → 관리자(React 8081)에서 보이는지·발송 → web/ 마이페이지에 반영되는지
# 사용법: bash tests/web/cross.sh   (web/ 8090 + 백엔드 8081이 DB shopweb에 붙어 있어야 함)
W=http://localhost:8090; B=http://localhost:8081
cd "$(dirname "$0")/../.."
WJ=$(mktemp); AJ=$(mktemp)
u() { printf '%s' "$1" | perl -pe 's/([^A-Za-z0-9_.~-])/sprintf("%%%02X",ord $1)/ge'; }
tok() { grep -o 'name="_csrf" value="[^"]*"' | head -1 | sed 's/.*value="//;s/"//'; }
wget_() { curl -s -b $WJ -c $WJ "$W$1"; }
wpost() { local p=$1; shift; curl -s -b $WJ -c $WJ -o /dev/null -w '%{http_code} %{redirect_url}' "$@" "$W$p"; }

T=$(wget_ /login | tok)
echo "로그인: $(wpost /login -d loginId=$(u user1) -d password=$(u user1234) -d _csrf=$(u $T))"
T=$(wget_ / | tok)
echo "장바구니: $(wpost /cart/add -d productId=223 -d optionSeq=1 -d qty=2 -d _csrf=$(u $T))"
F=$(wget_ "/order/form?direct=0"); T=$(echo "$F" | tok); K=$(echo "$F" | grep -o 'name="requestKey" value="[^"]*"' | sed 's/.*value="//;s/"//')
R=$(wpost /order -d direct=0 -d requestKey=$(u $K) -d name=$(u 교차시험) -d phone=$(u 010-1234-5678) -d zipcode=06236 \
  -d road=$(u "서울 강남구 테헤란로 1") -d agree=Y -d agree2=Y -d method=$(u 카드) -d _csrf=$(u $T))
echo "주문: $R"; NO=$(echo "$R" | grep -o '/pay/[^?]*' | cut -d/ -f3)
T=$(wget_ "/pay/$NO" | tok)
echo "결제: $(wpost /pay/$NO -d method=$(u 카드) -d card=C01 -d cardType=$(u 신용) -d installment=0 -d _csrf=$(u $T))"
echo "주문번호 $NO"

# 관리자 (React 백엔드)
. tests/api/admin_login.sh
xsrf() { awk '$6 == "XSRF-TOKEN" { print $7 }' "$1" | tail -1; }
call() { local j=$1 m=$2 p=$3 d=$4; if [ -n "$d" ]; then printf '%s' "$d" > "$j.body"; curl -s -b "$j" -c "$j" -X "$m" -H "Content-Type: application/json; charset=UTF-8" -H "X-XSRF-TOKEN: $(xsrf "$j")" --data-binary "@$j.body" -w '\n%{http_code}' "$B$p"; else curl -s -b "$j" -c "$j" -X "$m" -H "X-XSRF-TOKEN: $(xsrf "$j")" -w '\n%{http_code}' "$B$p"; fi; }
call $AJ GET /api/admin/auth/me >/dev/null
echo "관리자 로그인: $(alogin $AJ '{"adminId":"admin02","password":"admin1234!"}' | tail -1)"
D=$(call $AJ GET /api/admin/orders/$NO)
echo "관리자 주문 상세: 상태코드 $(echo "$D" | tail -1), $(echo "$D" | sed '$d' | grep -o '"orderStatus":"[^"]*"' | head -1)"
echo "$D" | sed '$d' > out/cross_order.json
val() { echo "$1" | sed '$d' | grep -o "\"$2\":[^,}]*" | head -1 | cut -d: -f2- | tr -d '"'; }
R=$(call $AJ POST /api/admin/orders/$NO/boxes '{"lines":[{"orderCode":1,"qty":2}]}'); echo "상자: $(echo "$R" | tail -1) $(echo "$R" | sed '$d' | cut -c1-200)"; BX=$(val "$R" dispatchId)
TN="6$(date +%H%M%S)$(printf %05d $RANDOM)"
echo "운송장: $(call $AJ PUT /api/admin/boxes/$BX/tracking '{"carrierCode":"04","trackingNo":"'$TN'"}' | tail -1)"
echo "발송: $(call $AJ POST /api/admin/boxes/$BX/ship | tail -1)"
P=$(wget_ /my/orders/$NO)
echo "web 마이페이지: 배송중 $(echo "$P" | grep -c '배송중') · 운송장 $(echo "$P" | grep -c "$TN")"
echo "작업기록: $(docker exec mysql84 mysql -uroot -proot -N --default-character-set=utf8mb4 shopweb -e "SELECT ORDER_STATUS FROM ORDERS WHERE ORDER_NO='$NO'" 2>/dev/null)"

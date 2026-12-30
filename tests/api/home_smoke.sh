#!/bin/bash
# 첫 화면 자료 시험 (2026-12-30): 로그인 없이 볼 수 있음 · 구역끼리 상품이 겹치지 않음 · 후기에 아이디·주문번호가 안 나옴
# 사용법: bash tests/api/home_smoke.sh [주소]
B=${1:-http://localhost:8081}
OK=0; NG=0
same() { if [ "$2" = "$3" ]; then OK=$((OK+1)); echo "OK  $1 ($3)"; else NG=$((NG+1)); echo "NG  $1: 기대 [$2] 실제 [$3]"; fi; }
OUT=$(curl -s -w '\n%{http_code}' "$B/api/home"); BODY=$(echo "$OUT" | sed '$d')
same "로그인 없이 200" 200 "$(echo "$OUT" | tail -1)"
for k in best newArrivals sale categoryBest hero look tiles maxSale reviews; do same "$k 있음" 1 "$(echo "$BODY" | grep -c "\"$k\":")"; done
LIST=${BODY%%\"reviews\":*}
IDS=$(echo "$LIST" | grep -o '"productId":[0-9]*' | cut -d: -f2)
N=$(echo "$IDS" | grep -c .)
if [ "$N" -ge 40 ]; then same "상품 $N칸에 같은 상품 없음" 0 "$(echo "$IDS" | sort | uniq -d | grep -c .)"
else echo "--  상품이 적어(${N}칸) 겹침 검사는 건너뜀"; fi
R=${BODY#*\"reviews\":}
W=$(echo "$R" | grep -o '"writer":"[^"]*"' | grep -vc '\*\*\*"$')
echo "    (가리지 않은 작성자 $W명 = 별명을 정한 회원)"
same "후기에 주문번호·회원번호·관리자 정보 없음" 0 "$(echo "$R" | grep -cE '"(orderNo|memberId|loginId|adminReply|replyAdminId)"')"
echo "----- 통과 $OK / 실패 $NG"
[ "$NG" = 0 ]

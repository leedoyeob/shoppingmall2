#!/bin/bash
# 시험용 상품 재고를 출발점으로 되돌림 (2026-12-09, 12-21 사은품·1+1 상품 추가)
#   여러 시험이 주문·취소·반품에 쓰는 옵션은 돌릴수록 줄어듦 → 실사로 출발점 수량에 맞춤
#     105-1 옥스퍼드 셔츠 블루 L 9 · 105-2 2 · 101-1 티셔츠 50
#     107-1 에코백(사은품) 100 · 1001-2 블레이저(1+1) 90 · 1003-2 자켓(특가) 82   ← 5만 원 넘는 주문마다 사은품이 같이 나가고,
#       promo_smoke는 받은 뒤 반품 신청까지만 해서(회수 안 함) 사은품·1+1 상품이 매번 빠져나감 (샘플·카탈로그 처음 수량)
#     1010-1 워크 자켓 16   ← race·load·recon이 나눠 써서 거듭 돌리면 0이 됨 (12-23 recon_smoke가 결제 준비부터 실패)
#   관리자 화면과 같은 API(실사 만들기 → 셀 수 넣기 → 차이 반영 → 완료)를 거쳐 재고 이력도 남음
# 사용법: bash tests/api/reset_stock.sh [주소]
B=${1:-http://localhost:8081}
TARGETS="105:1:9 105:2:2 101:1:50 107:1:100 1001:2:90 1003:2:82 1010:1:16"
N=$(mktemp)
xsrf() { awk '$6 == "XSRF-TOKEN" { print $7 }' "$N" | tail -1; }
post() {  # 본문은 파일로 보냄 (Windows에서 인자로 넘기면 한글이 UTF-8이 아니게 됨)
  printf '%s' "$2" > "$N.body"
  curl -s -b "$N" -c "$N" -X POST -H "Content-Type: application/json; charset=UTF-8" -H "X-XSRF-TOKEN: $(xsrf)" --data-binary "@$N.body" "$B$1"; }
curl -s -c "$N" "$B/api/auth/csrf" > /dev/null
L=$(post /api/admin/auth/login '{"adminId":"admin02","password":"admin1234!"}')   # 2차 인증: local 프로필은 지금 번호(devCode)를 줌
OTP=$(echo "$L" | grep -o '"devCode":"[0-9]*"' | cut -d'"' -f4)
[ -n "$OTP" ] && post /api/admin/auth/otp "{\"code\":\"$OTP\"}" > /dev/null
R=$(post /api/admin/stocktakes "{\"memo\":\"시험 출발점: $TARGETS\"}"); SID=$(echo "$R" | grep -o '"stocktakeId":[0-9]*' | cut -d: -f2)
[ -z "$SID" ] && { echo "재고 맞추기 실패: $R" >&2; rm -f "$N" "$N.body"; exit 1; }
# 실사는 "센 수량 − 아직 안 보낸 주문 수량 = 재고"이므로 안 보낸 수량을 더해서 셈
unshipped() { curl -s -b "$N" "$B/api/admin/stock/$1/$2" | grep -o '"unshippedQty":[0-9]*' | cut -d: -f2; }
i=0
for t in $TARGETS; do
  IFS=: read -r p o q <<< "$t"
  i=$((i + 1))
  post /api/admin/stocktakes/$SID/lines '{"productId":'$p',"optionSeq":'$o',"countedQty":'$((q + $(unshipped $p $o)))'}' > /dev/null
  post /api/admin/stocktakes/$SID/lines/$i/adjust '{"reason":"시험 출발점"}' > /dev/null
done
post /api/admin/stocktakes/$SID/complete > /dev/null
rm -f "$N" "$N.body"

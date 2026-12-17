#!/bin/bash
# 시험용 상품 재고를 출발점으로 되돌림 (2026-12-09)
#   105 옵션 1(옥스퍼드 셔츠 블루 L)·옵션 2·101 옵션 1(티셔츠)은 여러 시험이 주문·취소에 쓰므로 돌릴수록 줄어듦 → 실사로 9개·2개·50개에 맞춤
#   관리자 화면과 같은 API(실사 만들기 → 셀 수 넣기 → 차이 반영 → 완료)를 거쳐 재고 이력도 남음
# 사용법: bash tests/api/reset_stock.sh [주소]
B=${1:-http://localhost:8081}
N=$(mktemp)
xsrf() { awk '$6 == "XSRF-TOKEN" { print $7 }' "$N" | tail -1; }
post() {  # 본문은 파일로 보냄 (Windows에서 인자로 넘기면 한글이 UTF-8이 아니게 됨)
  printf '%s' "$2" > "$N.body"
  curl -s -b "$N" -c "$N" -X POST -H "Content-Type: application/json; charset=UTF-8" -H "X-XSRF-TOKEN: $(xsrf)" --data-binary "@$N.body" "$B$1"; }
curl -s -c "$N" "$B/api/auth/csrf" > /dev/null
L=$(post /api/admin/auth/login '{"adminId":"admin02","password":"admin1234!"}')   # 2차 인증: local 프로필은 지금 번호(devCode)를 줌
OTP=$(echo "$L" | grep -o '"devCode":"[0-9]*"' | cut -d'"' -f4)
[ -n "$OTP" ] && post /api/admin/auth/otp "{\"code\":\"$OTP\"}" > /dev/null
R=$(post /api/admin/stocktakes '{"memo":"시험 출발점: 105-1 재고 9, 105-2 재고 2, 101-1 재고 50"}'); SID=$(echo "$R" | grep -o '"stocktakeId":[0-9]*' | cut -d: -f2)
[ -z "$SID" ] && { echo "재고 맞추기 실패: $R" >&2; rm -f "$N" "$N.body"; exit 1; }
# 실사는 "센 수량 − 아직 안 보낸 주문 수량 = 재고"이므로 안 보낸 수량을 더해서 셈
unshipped() { curl -s -b "$N" "$B/api/admin/stock/$1/$2" | grep -o '"unshippedQty":[0-9]*' | cut -d: -f2; }
post /api/admin/stocktakes/$SID/lines '{"productId":105,"optionSeq":1,"countedQty":'$((9 + $(unshipped 105 1)))'}' > /dev/null
post /api/admin/stocktakes/$SID/lines '{"productId":101,"optionSeq":1,"countedQty":'$((50 + $(unshipped 101 1)))'}' > /dev/null
post /api/admin/stocktakes/$SID/lines/1/adjust '{"reason":"시험 출발점"}' > /dev/null
post /api/admin/stocktakes/$SID/lines/2/adjust '{"reason":"시험 출발점"}' > /dev/null
post /api/admin/stocktakes/$SID/lines '{"productId":105,"optionSeq":2,"countedQty":'$((2 + $(unshipped 105 2)))'}' > /dev/null
post /api/admin/stocktakes/$SID/lines/3/adjust '{"reason":"시험 출발점"}' > /dev/null
post /api/admin/stocktakes/$SID/complete > /dev/null
rm -f "$N" "$N.body"

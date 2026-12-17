#!/bin/bash
# 반품·교환 API 흐름 시험 (2026-12-03). 백엔드가 local 프로필로 떠 있어야 함 (샘플 관리자 비밀번호 admin1234!)
# 사용법: bash tests/api/return_smoke.sh [주소]
# 관리자 권한(샘플): admin01 주문 조회·배송 처리 / admin02 전부 처리 / admin03 주문 조회만
# 주문: 티셔츠 101 ×3 + 셔츠 105 ×1 (무료배송) → 받은 뒤 반품 1 (단순변심, 다시 팔기) · 교환 1 (불량, 격리) · 철회 · 거절
# 샘플 재고가 줄어든 채로 남음 (보낸 주문) → tests/mysql/run.sh로 되돌림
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
ADDR='"receiver":{"name":"반품시험","phone":"010-7777-9999","zipcode":"06236","roadAddress":"서울 강남구 테헤란로 1"}'
order() {  # order 요청키 본문(items 등) → 주문번호 (결제 전)
  local s t f
  s=$(call "$A" POST /api/orders/sheet "{$2}")
  t=$(echo "$s" | sed '$d' | grep -o '"notice":{"termsId":[0-9]*' | grep -o '[0-9]*$')
  f=$(echo "$s" | sed '$d' | grep -o '"pricing":{[^}]*' | grep -o '"finalAmount":[0-9]*' | cut -d: -f2)
  val "$(call "$A" POST /api/orders "{$2,$ADDR,\"agreed\":true,\"termsId\":$t,\"requestKey\":\"rx-$ID-$1\",\"expectedFinalAmount\":$f}")" orderNo
}
pay() { call "$A" POST /api/orders/$1/pay '{"cardCompanyCode":"C03","installmentMonths":0,"idempotencyKey":"ax-'$ID'-'$1'","simulateDecline":false}' > /dev/null; }
stock() { SQL "SELECT STOCK_QTY FROM PRODUCT_OPTION WHERE PRODUCT_ID = $1 AND OPTION_SEQ = 1"; }

call "$A" GET /api/auth/csrf > /dev/null
fresh() { local j=$(mktemp); call "$j" GET /api/auth/csrf > /dev/null; echo "$j"; }   # 새 브라우저 (CSRF 쿠키만)
ID="a$(date +%H%M%S)$RANDOM"; ID=${ID:0:20}; PHONE="010-$(printf %04d $((RANDOM % 10000)))-$(printf %04d $((RANDOM % 10000)))"
CODE=$(call "$A" POST /api/auth/phone/send '{"phone":"'$PHONE'"}' | grep -o '"devCode":"[0-9]*"' | grep -o '[0-9]\{6\}')
call "$A" POST /api/auth/phone/verify '{"phone":"'$PHONE'","code":"'$CODE'"}' > /dev/null
TERMS=$(curl -s "$B/api/terms/signup" | grep -o '"termsId":[0-9]*' | cut -d: -f2 | paste -sd, -)
call "$A" POST /api/members '{"loginId":"'$ID'","password":"abcd1234","memberName":"반품시험","memberPhone":"'$PHONE'","agreedTermsIds":['$TERMS']}' > /dev/null
call "$A" POST /api/auth/login '{"loginId":"'$ID'","password":"abcd1234"}' > /dev/null

# 관리자 세 명 (쿠키 따로)
J1=$(mktemp); J2=$(mktemp); J3=$(mktemp)
for j in $J1 $J2 $J3; do call "$j" GET /api/auth/csrf > /dev/null; done
alogin "$J1" '{"adminId":"admin01","password":"admin1234!"}' > /dev/null
alogin "$J2" '{"adminId":"admin02","password":"admin1234!"}' > /dev/null
alogin "$J3" '{"adminId":"admin03","password":"admin1234!"}' > /dev/null
claim() { SQL "SELECT $2 FROM CLAIM WHERE CLAIM_ID = $1"; }
box_go() {  # box_go 상자번호 운송장 → 운송장·보냄·도착
  call "$J2" PUT /api/admin/boxes/$1/tracking '{"carrierCode":"04","trackingNo":"'$2'"}' > /dev/null
  call "$J2" POST /api/admin/boxes/$1/ship > /dev/null
}
TN() { echo "$1$(date +%H%M%S)$(printf %05d $RANDOM)"; }

# ── 주문 → 결제 → 한 상자로 보내고 받음
NO=$(order 1 '"items":[{"productId":101,"optionSeq":1,"quantity":3},{"productId":105,"optionSeq":1,"quantity":1}],"usePoint":0')
pay "$NO"
check "받기 전에는 반품 못 함" 409 '아직 받지 않은' "$(call "$A" POST /api/orders/$NO/return-request/preview '{"type":"반품","reasonType":"단순변심","lines":[{"orderCode":1,"qty":1}]}')"
B0=$(val "$(call "$J2" POST /api/admin/orders/$NO/boxes '{"lines":[{"orderCode":1,"qty":3},{"orderCode":2,"qty":1}]}')" dispatchId)
box_go "$B0" "$(TN 7)"; call "$J2" POST /api/admin/boxes/$B0/deliver > /dev/null
same "주문 배송완료" "배송완료" "$(SQL "SELECT ORDER_STATUS FROM ORDERS WHERE ORDER_NO = '$NO'")"
check "고객 상세: 반품 가능 수량·배송비·기한" 200 '"returns":{"returnable":{"1":3,"2":1},"days":7,"returnFee":3000,"exchangeFee":6000' "$(call "$A" GET /api/orders/$NO)"

# ── 고객 신청
P=$(call "$A" POST /api/orders/$NO/return-request/preview '{"type":"반품","reasonType":"단순변심","feeMethod":"환불금차감","lines":[{"orderCode":1,"qty":1}]}')
check "반품 미리보기: 고객 사정 → 반품비 3,000 (회수지 = 받는 곳)" 200 '"faultParty":"고객(단순변심)".*"returnFee":3000.*"feeMethod":"환불금차감".*"pickup":{"name":"반품시험"' "$P"
PRE=$(val "$P" refundAmount); REF=$(echo "$P" | grep -o '"refund":[0-9]*' | head -1 | cut -d: -f2)
same "미리보기 환불 = 상품 몫 − 반품비" $((REF - 3000)) "$PRE"
check "불량은 내용을 적어야" 400 'RETURN_DETAIL' "$(call "$A" POST /api/orders/$NO/return-request/preview '{"type":"반품","reasonType":"상품불량","lines":[{"orderCode":1,"qty":1}]}')"
R=$(call "$A" POST /api/orders/$NO/return-request '{"type":"반품","reasonType":"단순변심","feeMethod":"환불금차감","lines":[{"orderCode":1,"qty":1}]}')
check "반품 신청 (접수만)" 200 '"claimIds":\[' "$R"; C1=$(echo "$R" | grep -o '"claimIds":\[[0-9]*' | grep -o '[0-9]*$')
same "신청: 접수 · 귀책 · 환불 예상 저장, 줄은 그대로" "접수	고객(단순변심)	$PRE	0" "$(claim $C1 "CLAIM_STATUS, FAULT_PARTY, REFUND_AMOUNT, (SELECT IFNULL(RETURNED_QTY,0) FROM ORDER_DETAIL WHERE ORDER_NO = '$NO' AND ORDER_CODE = 1)")"
check "남은 것보다 많이" 409 '2개까지' "$(call "$A" POST /api/orders/$NO/return-request '{"type":"반품","reasonType":"단순변심","lines":[{"orderCode":1,"qty":3}]}')"
check "교환 옵션: 품절 옵션은 안 나옴" 200 '"optionSeq":2' "$(call "$A" GET "/api/orders/$NO/lines/2/exchange-options?qty=1")"
same "교환 옵션에 품절(4) 없음" 0 "$(call "$A" GET "/api/orders/$NO/lines/2/exchange-options?qty=1" | grep -c '"optionSeq":4')"
check "교환: 품절 옵션 고르면" 409 'EXCHANGE_OPTION' "$(call "$A" POST /api/orders/$NO/return-request '{"type":"교환","reasonType":"상품불량","reasonDetail":"실밥","lines":[{"orderCode":2,"qty":1,"exchangeOptionSeq":4}]}')"
R=$(call "$A" POST /api/orders/$NO/return-request '{"type":"교환","reasonType":"상품불량","reasonDetail":"단추가 떨어짐","lines":[{"orderCode":2,"qty":1,"exchangeOptionSeq":2}]}')
check "교환 신청 (불량 → 판매자 잘못, 배송비 없음)" 200 '"faultParty":"판매자".*"returnFee":0' "$R"; C2=$(echo "$R" | grep -o '"claimIds":\[[0-9]*' | grep -o '[0-9]*$')
R=$(call "$A" POST /api/orders/$NO/return-request '{"type":"반품","reasonType":"단순변심","feeMethod":"동봉","lines":[{"orderCode":1,"qty":1}]}')
C3=$(echo "$R" | grep -o '"claimIds":\[[0-9]*' | grep -o '[0-9]*$')
check "철회 (접수 상태)" 204 '' "$(call "$A" POST /api/orders/$NO/claims/$C3/withdraw)"
same "철회됨" "철회" "$(claim $C3 CLAIM_STATUS)"
check "로그인 안 하면 철회 못 함" 401 'LOGIN_REQUIRED' "$(call "$(fresh)" POST /api/orders/$NO/claims/$C1/withdraw)"

# ── 관리자: 반품 C1 (승인 → 회수 → 도착 → 검수 A등급 다시팔기 → 완료·환불)
check "조회 권한만(admin03)은 승인 못 함" 403 'ADMIN_MENU' "$(call "$J3" POST /api/admin/claims/$C1/approve)"
check "반품 승인" 204 '' "$(call "$J2" POST /api/admin/claims/$C1/approve)"
same "승인 · 회수기한 = 오늘+3" "승인	1" "$(claim $C1 "CLAIM_STATUS, RETURN_DUE_DATE = CURDATE() + INTERVAL 3 DAY")"
check "도착 전 완료" 409 'CLAIM_STATE' "$(call "$J2" POST /api/admin/claims/$C1/complete)"
R=$(call "$J2" POST /api/admin/claims/$C1/pickup); check "회수 상자" 201 '"dispatchId"' "$R"; P1=$(val "$R" dispatchId)
check "회수 상자 두 번" 409 'PICKUP_EXISTS' "$(call "$J2" POST /api/admin/claims/$C1/pickup)"
same "회수 상자: 원래 출고 상자 줄을 가리킴" "회수	1	1" "$(SQL "SELECT D.SHIPMENT_TYPE, I.QUANTITY, I.ORIGINAL_DISPATCH_ITEM_ID IS NOT NULL FROM DISPATCH D JOIN DISPATCH_ITEM I ON I.DISPATCH_ID = D.DISPATCH_ID WHERE D.DISPATCH_ID = $P1")"
box_go "$P1" "$(TN 8)"
same "기사가 가져가면 회수중" "회수중" "$(claim $C1 CLAIM_STATUS)"
check "회수가 시작되면 철회 못 함" 409 'WITHDRAW_STATE' "$(call "$A" POST /api/orders/$NO/claims/$C1/withdraw)"
check "도착 전 검수" 409 'CLAIM_STATE' "$(call "$J2" POST /api/admin/claims/$C1/inspect '{"result":"정상","grade":"A","restockQty":1,"quarantineQty":0}')"
call "$J2" POST /api/admin/boxes/$P1/deliver > /dev/null
same "입고일시 = 회수 상자 도착일시" 1 "$(claim $C1 "RECEIVED_AT = (SELECT DELIVERED_AT FROM DISPATCH WHERE DISPATCH_ID = $P1)")"
same "주문은 배송완료 그대로" "배송완료" "$(SQL "SELECT ORDER_STATUS FROM ORDERS WHERE ORDER_NO = '$NO'")"
check "검수 전 완료" 409 'INSPECT_FIRST' "$(call "$J2" POST /api/admin/claims/$C1/complete)"
check "불량을 다시 팔 수 없음" 400 'INSPECT_RESTOCK' "$(call "$J2" POST /api/admin/claims/$C1/inspect '{"result":"불량","grade":"A","restockQty":1,"quarantineQty":0}')"
check "B등급은 다시 팔 수 없음" 400 'INSPECT_RESTOCK' "$(call "$J2" POST /api/admin/claims/$C1/inspect '{"result":"정상","grade":"B","restockQty":1,"quarantineQty":0}')"
S0=$(stock 101)
check "검수: 정상 A → 다시 팔기 1" 204 '' "$(call "$J2" POST /api/admin/claims/$C1/inspect '{"result":"정상","grade":"A","restockQty":1,"quarantineQty":0,"memo":"택 그대로"}')"
same "재고 +1 (반품복원, 검수번호 연결)" "$((S0 + 1))	1" "$(echo "$(stock 101)	$(SQL "SELECT COUNT(*) FROM PRODUCT_HISTORY WHERE CLAIM_ID = $C1 AND CHANGE_TYPE = '반품복원' AND INSPECTION_NO = 1")")"
check "더 검수할 수량 없음" 409 'INSPECT_QTY' "$(call "$J2" POST /api/admin/claims/$C1/inspect '{"result":"정상","grade":"A","restockQty":1,"quarantineQty":0}')"
check "배송 권한만(admin01)은 환불 완료 못 함" 403 'ADMIN_MENU' "$(call "$J1" POST /api/admin/claims/$C1/complete)"
check "반품 완료 → 카드 승인취소" 200 '"refunded":true' "$(call "$J2" POST /api/admin/claims/$C1/complete)"
same "신청 완료 · 환불 = 미리보기" "완료	$PRE" "$(claim $C1 "CLAIM_STATUS, REFUND_AMOUNT")"
same "결제취소 완료 금액 = 신청 환불" "완료	$PRE" "$(SQL "SELECT CANCEL_STATUS, CANCEL_AMOUNT FROM PAYMENT_CANCEL WHERE CLAIM_ID = $C1")"
same "줄: 반품 1 · 부분반품" "1	부분반품" "$(SQL "SELECT RETURNED_QTY, ITEM_STATUS FROM ORDER_DETAIL WHERE ORDER_NO = '$NO' AND ORDER_CODE = 1")"
same "결제 부분취소" "부분취소" "$(SQL "SELECT PAY_STATUS FROM PAYMENT WHERE ORDER_NO = '$NO'")"
check "고객 상세: 반품 완료·환불 보임, 남은 반품 가능 1" 200 '"returnable":{"1":1}' "$(call "$A" GET /api/orders/$NO)"

# ── 교환 C2 (승인 때 재고 차감 → 회수 → 검수 불량 C 격리 → 재발송 → 받으면 완료)
S2=$(SQL "SELECT STOCK_QTY FROM PRODUCT_OPTION WHERE PRODUCT_ID = 105 AND OPTION_SEQ = 2")
check "교환 승인" 204 '' "$(call "$J2" POST /api/admin/claims/$C2/approve)"
same "받을 옵션 재고 −1 (교환차감)" "$((S2 - 1))" "$(SQL "SELECT STOCK_QTY FROM PRODUCT_OPTION WHERE PRODUCT_ID = 105 AND OPTION_SEQ = 2")"
check "검수 전 재발송" 409 'CLAIM_STATE' "$(call "$J2" POST /api/admin/claims/$C2/resend)"
P2=$(val "$(call "$J2" POST /api/admin/claims/$C2/pickup)" dispatchId); box_go "$P2" "$(TN 9)"; call "$J2" POST /api/admin/boxes/$P2/deliver > /dev/null
check "검수: 불량 C → 격리" 204 '' "$(call "$J2" POST /api/admin/claims/$C2/inspect '{"result":"불량","grade":"C","restockQty":0,"quarantineQty":1,"sellerFault":true}')"
same "비판매재고 반품불량 1 (격리 이력)" "반품불량	1" "$(SQL "SELECT N.SOURCE_TYPE, H.CHANGE_QTY FROM NONSALE_STOCK N JOIN NONSALE_STOCK_HISTORY H ON H.NONSALE_STOCK_ID = N.NONSALE_STOCK_ID WHERE N.CLAIM_ID = $C2")"
check "교환은 완료 버튼 없음" 409 'CLAIM_TYPE' "$(call "$J2" POST /api/admin/claims/$C2/complete)"
R=$(call "$J2" POST /api/admin/claims/$C2/resend); check "재발송 상자" 201 '"dispatchId"' "$R"; R2=$(val "$R" dispatchId)
box_go "$R2" "$(TN 6)"
same "재발송 중엔 아직 회수중" "회수중" "$(claim $C2 CLAIM_STATUS)"
call "$J2" POST /api/admin/boxes/$R2/deliver > /dev/null
same "받으면 교환 완료 · 줄 교환수량 1" "완료	1	교환" "$(echo "$(claim $C2 CLAIM_STATUS)	$(SQL "SELECT EXCHANGED_QTY, ITEM_STATUS FROM ORDER_DETAIL WHERE ORDER_NO = '$NO' AND ORDER_CODE = 2")")"
check "고객 상세: 회수·재발송 상자 보임" 200 '"shipmentType":"재발송"' "$(call "$A" GET /api/orders/$NO)"

# ── 거절: 교환 승인 뒤 거절 → 재고 되돌림
R=$(call "$A" POST /api/orders/$NO/return-request '{"type":"교환","reasonType":"단순변심","lines":[{"orderCode":1,"qty":1,"exchangeOptionSeq":1}]}')
C4=$(echo "$R" | grep -o '"claimIds":\[[0-9]*' | grep -o '[0-9]*$')
S4=$(stock 101); call "$J2" POST /api/admin/claims/$C4/approve > /dev/null
same "교환 승인: 재고 −1" "$((S4 - 1))" "$(stock 101)"
check "거절은 사유 필수" 400 'REJECT_REASON' "$(call "$J2" POST /api/admin/claims/$C4/reject '{"reason":" "}')"
check "거절" 204 '' "$(call "$J2" POST /api/admin/claims/$C4/reject '{"reason":"사용 흔적이 있어 교환이 어렵습니다"}')"
same "거절 · 재고 되돌림 (교환취소복원)" "거절	$S4	1" "$(echo "$(claim $C4 CLAIM_STATUS)	$(stock 101)	$(SQL "SELECT COUNT(*) FROM PRODUCT_HISTORY WHERE CLAIM_ID = $C4 AND CHANGE_TYPE = '교환취소복원'")")"
check "고객 상세: 거절 사유 보임" 200 '"rejectReason":"사용 흔적' "$(call "$A" GET /api/orders/$NO)"
same "관리자 처리는 주문이력에 관리자로" 1 "$(SQL "SELECT COUNT(*) > 0 FROM ORDER_HISTORY WHERE CLAIM_ID = $C4 AND ACTOR = '관리자' AND ADMIN_ID = 'admin02'")"

rm -f "$A" "$A.body" "$J1" "$J1.body" "$J2" "$J2.body" "$J3" "$J3.body"
echo "결과: 통과 $OK, 실패 $NG"
[ "$NG" = 0 ]

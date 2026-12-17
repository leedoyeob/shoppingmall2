#!/bin/bash
# 프로모션 API 시험 (2026-12-16): 특가·1+1·사은품. 백엔드가 local 프로필로 떠 있어야 함 (샘플 관리자 비밀번호 admin1234!)
# 사용법: bash tests/api/promo_smoke.sh [주소]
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
ADDR='"receiver":{"name":"행사시험","phone":"010-7777-9999","zipcode":"06236","roadAddress":"서울 강남구 테헤란로 1"}'
order() {  # order 요청키 본문(items 등) → 주문번호 (결제 전)
  local s t f
  s=$(call "$A" POST /api/orders/sheet "{$2}")
  t=$(echo "$s" | sed '$d' | grep -o '"notice":{"termsId":[0-9]*' | grep -o '[0-9]*$')
  f=$(echo "$s" | sed '$d' | grep -o '"pricing":{[^}]*' | grep -o '"finalAmount":[0-9]*' | cut -d: -f2)
  val "$(call "$A" POST /api/orders "{$2,$ADDR,\"agreed\":true,\"termsId\":$t,\"requestKey\":\"pm-$ID-$1\",\"expectedFinalAmount\":$f}")" orderNo
}
pay() { call "$A" POST /api/orders/$1/pay '{"cardCompanyCode":"C03","installmentMonths":0,"idempotencyKey":"pm-'$ID'-'$1'","simulateDecline":false}' > /dev/null; }
stock() { SQL "SELECT STOCK_QTY FROM PRODUCT_OPTION WHERE PRODUCT_ID = $1 AND OPTION_SEQ = 1"; }

call "$A" GET /api/auth/csrf > /dev/null
fresh() { local j=$(mktemp); call "$j" GET /api/auth/csrf > /dev/null; echo "$j"; }   # 새 브라우저 (CSRF 쿠키만)
ID="a$(date +%H%M%S)$RANDOM"; ID=${ID:0:20}; PHONE="010-$(printf %04d $((RANDOM % 10000)))-$(printf %04d $((RANDOM % 10000)))"
CODE=$(call "$A" POST /api/auth/phone/send '{"phone":"'$PHONE'"}' | grep -o '"devCode":"[0-9]*"' | grep -o '[0-9]\{6\}')
call "$A" POST /api/auth/phone/verify '{"phone":"'$PHONE'","code":"'$CODE'"}' > /dev/null
TERMS=$(curl -s "$B/api/terms/signup" | grep -o '"termsId":[0-9]*' | cut -d: -f2 | paste -sd, -)
call "$A" POST /api/members '{"loginId":"'$ID'","password":"abcd1234","memberName":"행사시험","memberPhone":"'$PHONE'","agreedTermsIds":['$TERMS']}' > /dev/null
call "$A" POST /api/auth/login '{"loginId":"'$ID'","password":"abcd1234"}' > /dev/null

# 상품: 1001 옵션 2 = 1+1, 1003 옵션 2 = 특가 (다른 시험이 안 쓰는 상품). 샘플 사은품 행사 1번(5만원 이상 에코백 107)을 그대로 씀
# 끝에 만든 행사는 멈춤으로 남김 (지우기 없음)
J1=$(mktemp); J2=$(mktemp)
for j in $J1 $J2; do call "$j" GET /api/auth/csrf > /dev/null; done
alogin "$J1" '{"adminId":"admin01","password":"admin1234!"}' > /dev/null
alogin "$J2" '{"adminId":"admin02","password":"admin1234!"}' > /dev/null
PR=/api/admin/promotions
# 앞서 돌린 이 시험의 행사가 남아 있으면 멈춤 (겹침 막기)
for id in $(SQL "SELECT PROMOTION_ID FROM PROMOTION WHERE TARGET_PRODUCT_ID IN (1001, 1003) AND USE_YN = 'Y'"); do call "$J2" PUT $PR/$id '{"use":false}' > /dev/null; done
NOW=$(date '+%Y-%m-%dT%H:%M:%S'); END=$(date -d '+1 day' '+%Y-%m-%dT%H:%M:%S'); PAST=$(date -d '-1 hour' '+%Y-%m-%dT%H:%M:%S')
GIFT_STOCK0=$(SQL "SELECT STOCK_QTY FROM PRODUCT_OPTION WHERE PRODUCT_ID = 107 AND OPTION_SEQ = 1")

# ── 관리자: 만들기
check "권한 없는 관리자(admin01) → 못 봄" 403 'ADMIN_MENU' "$(call "$J1" GET $PR)"
check "목록: 샘플 사은품 행사 · 사은품 고를 옵션(비매품)" 200 '"name":"5만원 이상 에코백","type":"사은품".*"giftOptions":\[{"productId":107' "$(call "$J2" GET $PR)"
check "종류 없음" 400 '행사 종류' "$(call "$J2" POST $PR '{"name":"x","startAt":"'$NOW'","endAt":"'$END'"}')"
check "특가가 판매가 이상" 400 '판매가' "$(call "$J2" POST $PR '{"type":"특가","name":"x","targetProductId":1003,"specialPrice":109000,"startAt":"'$NOW'","endAt":"'$END'"}')"
check "사은품이 비매품이 아님" 400 '비매품' "$(call "$J2" POST $PR '{"type":"사은품","name":"x","giftProductId":101,"giftOptionSeq":1,"minOrderAmount":0,"startAt":"'$NOW'","endAt":"'$END'"}')"
check "끝이 시작보다 앞" 400 '끝 시각' "$(call "$J2" POST $PR '{"type":"1+1","name":"x","targetProductId":1001,"startAt":"'$END'","endAt":"'$NOW'"}')"
check "시작이 이미 지남" 400 '이미 지났' "$(call "$J2" POST $PR '{"type":"1+1","name":"x","targetProductId":1001,"startAt":"'$PAST'","endAt":"'$END'"}')"
R=$(call "$J2" POST $PR '{"type":"특가","name":"시험 특가 자켓","targetProductId":1003,"specialPrice":99000,"startAt":"'$NOW'","endAt":"'$END'"}')
check "특가 만들기 (1003: 109,000 → 99,000)" 201 '"promotionId"' "$R"; P1=$(val "$R" promotionId)
check "같은 상품 같은 기간 1+1 (겹침)" 409 'PROMO_OVERLAP' "$(call "$J2" POST $PR '{"type":"1+1","name":"x","targetProductId":1003,"startAt":"'$NOW'","endAt":"'$END'"}')"
R=$(call "$J2" POST $PR '{"type":"1+1","name":"시험 1+1 블레이저","targetProductId":1001,"startAt":"'$NOW'","endAt":"'$END'"}')
check "1+1 만들기 (1001)" 201 '"promotionId"' "$R"; P2=$(val "$R" promotionId)
check "종류는 못 바꿈" 409 'PROMO_FIXED' "$(call "$J2" PUT $PR/$P1 '{"type":"1+1"}')"
check "목록: 진행중" 200 '"promotionId":'$P1',"name":"시험 특가 자켓","type":"특가","use":true.*"state":"진행중"' "$(call "$J2" GET "$PR?state=%EC%A7%84%ED%96%89%EC%A4%91")"

# ── 고객 화면
check "목록: 특가가 판매가 · 표시" 200 '"productId":1003,[^}]*"salePrice":99000,[^}]*"promoLabel":"특가"' "$(call "$A" GET "/api/products?q=%EC%84%B8%EB%AF%B8%EC%98%A4%EB%B2%84")"
check "상세: 특가 · 원래 판매가 · 행사 (특가 + 사은품)" 200 '"salePrice":99000.*"normalPrice":109000.*"promotions":\[{"promotionId":'$P1',"name":"시험 특가 자켓","type":"특가".*"type":"사은품"' "$(call "$A" GET /api/products/1003)"
check "상세: 1+1 행사" 200 '"promotions":\[{"promotionId":'$P2',"name":"시험 1+1 블레이저","type":"1+1"' "$(call "$A" GET /api/products/1001)"
S=$(call "$A" POST /api/orders/sheet '{"items":[{"productId":1001,"optionSeq":2,"quantity":1},{"productId":1003,"optionSeq":2,"quantity":1}]}')
check "주문서: 줄 표시 · 상품금액(특가 반영) · 증정 2줄 (1+1 · 사은품)" 200 '"promoLabel":"1+1".*"unitPrice":99000,[^}]*"promoLabel":"특가".*"productAmount":207000.*"bonuses":\[{"kind":"1+1","promotionName":"시험 1+1 블레이저","productId":1001,"optionSeq":2,[^}]*"quantity":1},{"kind":"사은품","promotionName":"5만원 이상 에코백","productId":107' "$S"
check "주문서: 1+1은 증정분까지 재고 필요" 200 '1+1 증정분까지' "$(call "$A" POST /api/orders/sheet '{"items":[{"productId":1001,"optionSeq":1,"quantity":'$(( $(SQL "SELECT STOCK_QTY FROM PRODUCT_OPTION WHERE PRODUCT_ID = 1001 AND OPTION_SEQ = 1") / 2 + 1 ))'}]}')"
check "주문서: 5만원 아래는 사은품 없음" 200 '"bonuses":\[\]' "$(call "$A" POST /api/orders/sheet '{"items":[{"productId":101,"optionSeq":1,"quantity":1}]}')"

S1001=$(SQL "SELECT STOCK_QTY FROM PRODUCT_OPTION WHERE PRODUCT_ID = 1001 AND OPTION_SEQ = 2")
NO=$(order 1 '"items":[{"productId":1001,"optionSeq":2,"quantity":1},{"productId":1003,"optionSeq":2,"quantity":1}],"usePoint":0')
pay "$NO"
same "주문 줄: 특가 줄 · 1+1 증정 줄(0원·원래 줄 1) · 사은품 줄" "1	108000	N	NULL	NULL	NULL	NULL
2	99000	N	NULL	NULL	$P1	10000
3	0	Y	1	$P2	NULL	NULL
4	0	Y	NULL	1	NULL	NULL" "$(SQL "SELECT ORDER_CODE, SALE_PRICE, BONUS_YN, IFNULL(PARENT_ORDER_CODE,'NULL'), IFNULL(PROMOTION_ID,'NULL'), IFNULL(SPECIAL_PROMOTION_ID,'NULL'), IFNULL(SPECIAL_DISCOUNT,'NULL') FROM ORDER_DETAIL WHERE ORDER_NO = '$NO' ORDER BY ORDER_CODE")"
same "결제금액 = 207,000 (증정은 0원, 무료배송)" "207000	상품준비중" "$(SQL "SELECT FINAL_AMOUNT, ORDER_STATUS FROM ORDERS WHERE ORDER_NO = '$NO'")"
same "재고: 1+1은 2개 · 사은품 1개 빠짐" "$((S1001 - 2))	$((GIFT_STOCK0 - 1))" "$(SQL "SELECT (SELECT STOCK_QTY FROM PRODUCT_OPTION WHERE PRODUCT_ID = 1001 AND OPTION_SEQ = 2), (SELECT STOCK_QTY FROM PRODUCT_OPTION WHERE PRODUCT_ID = 107 AND OPTION_SEQ = 1)")"
D=$(call "$A" GET /api/orders/$NO)
check "상세: 증정 줄 표시 · 취소 고를 수 있는 건 원래 상품만" 200 '"orderCode":3,[^}]*"bonus":true,"parentOrderCode":1,"promoType":"1+1".*"cancelable":{"1":1,"2":1}' "$D"
check "증정 줄만 취소" 400 'CANCEL_BONUS' "$(call "$A" POST /api/orders/$NO/cancel-request/preview '{"lines":[{"orderCode":3,"qty":1}]}')"
check "미리보기: 블레이저 취소 → 1+1 증정도 같이 (환불 108,000)" 200 '"orderCode":1,[^}]*"refund":108000.*"orderCode":3,[^}]*"qty":1,"refund":0' "$(call "$A" POST /api/orders/$NO/cancel-request/preview '{"lines":[{"orderCode":1,"qty":1}]}')"
check "블레이저 취소" 200 '"refunded":true' "$(call "$A" POST /api/orders/$NO/cancel-request '{"lines":[{"orderCode":1,"qty":1}]}')"
same "1+1 증정 줄도 취소 · 사은품은 그대로 (일부 취소)" "1	취소
2	정상
3	취소
4	정상" "$(SQL "SELECT ORDER_CODE, ITEM_STATUS FROM ORDER_DETAIL WHERE ORDER_NO = '$NO' ORDER BY ORDER_CODE")"
same "재고 되돌림 (1+1 두 개)" "$S1001" "$(SQL "SELECT STOCK_QTY FROM PRODUCT_OPTION WHERE PRODUCT_ID = 1001 AND OPTION_SEQ = 2")"
check "남은 자켓 취소 (전체) → 사은품도 같이" 200 '"fullCancel":true' "$(call "$A" POST /api/orders/$NO/cancel-request '{"lines":[{"orderCode":2,"qty":1}]}')"
same "주문취소 · 사은품 줄 취소 · 사은품 재고 되돌림" "주문취소	취소	$GIFT_STOCK0" "$(SQL "SELECT O.ORDER_STATUS, D.ITEM_STATUS, (SELECT STOCK_QTY FROM PRODUCT_OPTION WHERE PRODUCT_ID = 107 AND OPTION_SEQ = 1) FROM ORDERS O JOIN ORDER_DETAIL D ON D.ORDER_NO = O.ORDER_NO AND D.ORDER_CODE = 4 WHERE O.ORDER_NO = '$NO'")"

# ── 반품: 받은 뒤 블레이저 반품 → 1+1 증정 + 사은품(주문 전체가 돌아옴)이 같이, 돈은 블레이저 몫만
NO2=$(order 2 '"items":[{"productId":1001,"optionSeq":2,"quantity":1}],"usePoint":0')
pay "$NO2"
BX=$(val "$(call "$J2" POST /api/admin/orders/$NO2/boxes '{"lines":[{"orderCode":1,"qty":1}]}')" dispatchId)
same "상자: 블레이저만 골라도 1+1 증정·사은품이 같이 담김" "1	1
2	1
3	1" "$(SQL "SELECT ORDER_CODE, QUANTITY FROM DISPATCH_ITEM WHERE DISPATCH_ID = $BX ORDER BY ORDER_CODE")"
TRK="8$(date +%H%M%S)$(printf %05d $RANDOM)"
call "$J2" PUT /api/admin/boxes/$BX/tracking '{"carrierCode":"04","trackingNo":"'$TRK'"}' > /dev/null
call "$J2" POST /api/admin/boxes/$BX/ship > /dev/null
call "$J2" POST /api/admin/boxes/$BX/deliver > /dev/null
check "반품 가능: 원래 상품만" 200 '"returnable":{"1":1}' "$(call "$A" GET /api/orders/$NO2)"
check "증정 줄만 반품" 400 'RETURN_BONUS' "$(call "$A" POST /api/orders/$NO2/return-request/preview '{"type":"반품","reasonType":"상품불량","reasonDetail":"얼룩","lines":[{"orderCode":2,"qty":1}]}')"
R=$(call "$A" POST /api/orders/$NO2/return-request '{"type":"반품","reasonType":"상품불량","reasonDetail":"얼룩","lines":[{"orderCode":1,"qty":1}]}')
check "반품 신청: 증정 두 줄이 같이 (0원)" 200 '"refundAmount":108000.*(증정).*(증정)' "$R"
same "신청 3건 (돈은 블레이저 줄만)" "1	108000
2	0
3	0" "$(SQL "SELECT ORDER_CODE, REFUND_AMOUNT FROM CLAIM WHERE ORDER_NO = '$NO2' AND CLAIM_TYPE = '반품' ORDER BY ORDER_CODE")"

# ── 멈춤
check "특가 멈춤" 204 '' "$(call "$J2" PUT $PR/$P1 '{"use":false}')"
check "멈추면 원래 판매가" 200 '"salePrice":109000' "$(call "$A" GET /api/products/1003)"
check "1+1 멈춤" 204 '' "$(call "$J2" PUT $PR/$P2 '{"use":false}')"
check "멈추면 주문서에 증정 없음 (5만원 이상이라 사은품만)" 200 '"bonuses":\[{"kind":"사은품"' "$(call "$A" POST /api/orders/sheet '{"items":[{"productId":1001,"optionSeq":2,"quantity":1}]}')"
same "관리자기록 (등록 2 · 수정 2)" "2	2" "$(SQL "SELECT SUM(LOG_TYPE = '등록'), SUM(LOG_TYPE = '수정') FROM ADMIN_LOG WHERE MENU = '상품' AND TARGET_TYPE = '행사' AND TARGET_KEY IN ('$P1', '$P2')")"

rm -f "$A" "$A.body" "$J1" "$J1.body" "$J2" "$J2.body"
echo "결과: 통과 $OK, 실패 $NG"
[ "$NG" = 0 ]

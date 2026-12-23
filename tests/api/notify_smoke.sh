#!/bin/bash
# 알림·재입고 알림 API 시험 (2026-12-09). 백엔드가 local 프로필로 떠 있어야 함 (샘플 관리자 비밀번호 admin1234!)
# 사용법: bash tests/api/notify_smoke.sh [주소]
# 알림 한 차례는 /api/dev/jobs/notify로 바로 돌림 (평소엔 10초마다). 가짜 업체: 번호 끝 -9999 = 일시 실패, -0000 = 영구 실패
# 재입고: 샘플 상품 1250 옵션 1(카멜, 주문 없음)을 실사로 0개 → 신청 → 입고 2개 → 알림. 다시 돌려도 같은 흐름
B=${1:-http://localhost:8081}
. "$(dirname "$0")/admin_login.sh"
OK=0; NG=0
. "$(dirname "$0")/sql_helper.sh"   # SQL "…" (출력 잃어버림 다시 조회)
xsrf() { awk '$6 == "XSRF-TOKEN" { print $7 }' "$1" | tail -1; }
call() {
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
same() { if [ "$2" = "$3" ]; then OK=$((OK+1)); echo "OK  $1 ($3)"; else NG=$((NG+1)); echo "NG  $1: 기대 [$2] 실제 [$3]"; fi; }
val() { echo "$1" | sed '$d' | grep -o "\"$2\":[^,}]*" | head -1 | cut -d: -f2- | tr -d '"'; }
run() { call "$J2" POST /api/dev/jobs/notify > /dev/null; }
signup() {  # signup 쿠키파일 아이디 번호끝4자리 → 가입·로그인
  local j=$1 id=$2 phone="010-$(printf %04d $((RANDOM % 10000)))-$3" code terms
  call "$j" GET /api/auth/csrf > /dev/null
  code=$(call "$j" POST /api/auth/phone/send '{"phone":"'$phone'"}' | grep -o '"devCode":"[0-9]*"' | grep -o '[0-9]\{6\}')
  call "$j" POST /api/auth/phone/verify '{"phone":"'$phone'","code":"'$code'"}' > /dev/null
  terms=$(curl -s "$B/api/terms/signup" | grep -o '"termsId":[0-9]*' | cut -d: -f2 | paste -sd, -)
  call "$j" POST /api/members '{"loginId":"'$id'","password":"shop-test-77","memberName":"알림시험","memberPhone":"'$phone'","agreedTermsIds":['$terms']}' > /dev/null
  call "$j" POST /api/auth/login '{"loginId":"'$id'","password":"shop-test-77"}' > /dev/null
}
ADDR='"receiver":{"name":"알림시험","phone":"010-5555-6666","zipcode":"06236","roadAddress":"서울 강남구 테헤란로 1"}'
order() {  # order 쿠키 요청키 → 주문번호 (티셔츠 101 1개, 결제 전)
  local j=$1 s t f items='"items":[{"productId":101,"optionSeq":1,"quantity":1}],"usePoint":0'
  s=$(call "$j" POST /api/orders/sheet "{$items}")
  t=$(echo "$s" | sed '$d' | grep -o '"notice":{"termsId":[0-9]*' | grep -o '[0-9]*$')
  f=$(echo "$s" | sed '$d' | grep -o '"pricing":{[^}]*' | grep -o '"finalAmount":[0-9]*' | cut -d: -f2)
  val "$(call "$j" POST /api/orders "{$items,$ADDR,\"agreed\":true,\"termsId\":$t,\"requestKey\":\"nt-$ID-${j##*/}-$2\",\"expectedFinalAmount\":$f}")" orderNo
}
pay() { call "$1" POST /api/orders/$2/pay '{"cardCompanyCode":"C03","installmentMonths":0,"idempotencyKey":"nt-'$2'","simulateDecline":false}' > /dev/null; }
NOTI() { SQL "SELECT CONCAT(N.SEND_STATUS, '|', N.SENT_BODY) FROM NOTIFICATION N WHERE N.SEND_REQUEST_KEY = '$1'"; }

ID="n$(date +%H%M%S)$RANDOM"; ID=${ID:0:16}
A=$(mktemp); F=$(mktemp); P=$(mktemp); J1=$(mktemp); J2=$(mktemp)
signup "$A" "${ID}a" "$(printf %04d $((RANDOM % 9000 + 1)))"
signup "$F" "${ID}f" 9999
signup "$P" "${ID}p" 0000
for i in 1 2; do eval j=\$J$i; call "$j" GET /api/auth/csrf > /dev/null; alogin "$j" '{"adminId":"admin0'$i'","password":"admin1234!"}' > /dev/null; done
MA=$(SQL "SELECT MEMBER_ID FROM MEMBER WHERE LOGIN_ID = '${ID}a'")
run   # 지금까지 쌓인 일 먼저 처리

# ── 결제완료 → 요청 → 접수 → 성공
NO=$(order "$A" 1); run
same "결제 전엔 알림 없음" 0 "$(SQL "SELECT COUNT(*) FROM NOTIFICATION WHERE ORDER_NO = '$NO'")"
pay "$A" "$NO"
call "$J2" POST /api/dev/jobs/notify > "$J2.out"
same "결제완료 알림 (틀 채움)" "성공|알림시험님, 주문($NO) 결제가 완료되었습니다" "$(NOTI "결제완료|알림톡|$NO")"
same "받는 번호 = 주문자 번호" 1 "$(SQL "SELECT N.RECEIVER_PHONE = M.MEMBER_PHONE FROM NOTIFICATION N JOIN MEMBER M ON M.MEMBER_ID = N.MEMBER_ID WHERE N.SEND_REQUEST_KEY = '결제완료|알림톡|$NO'")"
same "업체 접수번호·접수·완료 시각" 1 "$(SQL "SELECT EXTERNAL_MESSAGE_ID LIKE 'FAKE-%' AND ACCEPTED_AT IS NOT NULL AND COMPLETED_AT >= ACCEPTED_AT FROM NOTIFICATION WHERE SEND_REQUEST_KEY = '결제완료|알림톡|$NO'")"
run
same "다시 돌려도 한 번만" 1 "$(SQL "SELECT COUNT(*) FROM NOTIFICATION WHERE ORDER_NO = '$NO'")"
check "고객 알림함" 200 "\"eventType\":\"결제완료\",\"channel\":\"알림톡\",\"sendStatus\":\"성공\",\"sentBody\":\"알림시험님, 주문($NO)" "$(call "$A" GET /api/mypage/notifications)"
check "남의 알림은 안 보임 (주문 알림 없음, 가입 쿠폰 광고 문자만 있을 수 있음)" 200 '^[^결]*$' "$(call "$P" GET /api/mypage/notifications | sed 's/"eventType":"쿠폰발급"[^}]*}//g')"
check "로그인 없이 알림함" 401 LOGIN_REQUIRED "$(curl -s -w '\n%{http_code}' $B/api/mypage/notifications)"

# ── 발송·배송완료
BX=$(val "$(call "$J2" POST /api/admin/orders/$NO/boxes '{"lines":[{"orderCode":1,"qty":1}]}')" dispatchId)
TRK="7$(date +%H%M%S)$(printf %04d $RANDOM)"
call "$J2" PUT /api/admin/boxes/$BX/tracking '{"carrierCode":"04","trackingNo":"'$TRK'"}' > /dev/null
call "$J2" POST /api/admin/boxes/$BX/ship > /dev/null; run
same "발송 알림 (택배사·운송장·조회 링크)" "성공|주문($NO) 상품이 출발했습니다. CJ대한통운 $TRK 배송조회: https://trace.cjlogistics.com/next/tracking.html?wblNo=$TRK" "$(NOTI "발송|알림톡|$NO|$BX")"
call "$J2" POST /api/admin/boxes/$BX/deliver > /dev/null; run
same "배송완료 알림" "성공|주문($NO) 상품이 배송 완료되었습니다" "$(NOTI "배송완료|알림톡|$NO|$BX")"

# ── 취소: 결제 전 취소 = 주문취소만, 결제 뒤 취소 = 주문취소 + 환불완료
N2=$(order "$A" 2)
call "$A" POST /api/orders/$N2/cancel > /dev/null; run
same "결제 전 취소 → 주문취소 알림" "성공|주문($N2)이 취소되었습니다. 사유: 고객취소" "$(NOTI "주문취소|알림톡|$N2")"
same "환불 알림 없음" 0 "$(SQL "SELECT COUNT(*) FROM NOTIFICATION WHERE ORDER_NO = '$N2' AND SEND_REQUEST_KEY LIKE '환불완료%'")"
N3=$(order "$A" 3); pay "$A" "$N3"
call "$A" POST /api/orders/$N3/cancel-request '{"lines":[{"orderCode":1,"qty":1}],"reasonDetail":"마음이 바뀜"}' > /dev/null; run
AMT=$(SQL "SELECT FORMAT(FINAL_AMOUNT, 0) FROM ORDERS WHERE ORDER_NO = '$N3'")
same "결제 뒤 취소 → 환불완료 알림 (금액)" "성공|주문($N3) ${AMT}원 환불이 완료되었습니다" "$(SQL "SELECT CONCAT(SEND_STATUS, '|', SENT_BODY) FROM NOTIFICATION WHERE ORDER_NO = '$N3' AND SEND_REQUEST_KEY LIKE '환불완료|%'")"
same "결제 뒤 취소 → 주문취소 알림도" 1 "$(SQL "SELECT COUNT(*) FROM NOTIFICATION WHERE SEND_REQUEST_KEY = '주문취소|알림톡|$N3'")"
same "결제·취소·환불 = 알림 3건" 3 "$(SQL "SELECT COUNT(*) FROM NOTIFICATION WHERE ORDER_NO = '$N3'")"

# ── 일시 실패 → 자동 재시도 2번 → 관리자 재발송(3차) → 더는 못 함
NF=$(order "$F" 1); pay "$F" "$NF"; run
K="결제완료|알림톡|$NF"
same "일시 실패" "실패|일시|발송 업체 응답 시간 초과 (가짜 업체)" "$(SQL "SELECT CONCAT(SEND_STATUS, '|', FAIL_KIND, '|', FAIL_REASON) FROM NOTIFICATION WHERE SEND_REQUEST_KEY = '$K'")"
run; run; run
same "자동 재시도 2번 (#R1·#R2, 원본을 가리킴)" "$K#R1:1:실패|$K#R2:2:실패" "$(SQL "SELECT CONCAT(SEND_REQUEST_KEY, ':', RETRY_NO, ':', SEND_STATUS) FROM NOTIFICATION WHERE ORDER_NO = '$NF' AND RETRY_OF_ID IS NOT NULL ORDER BY RETRY_NO" | paste -sd'|' -)"
same "3차는 자동으로 안 함" 0 "$(SQL "SELECT COUNT(*) FROM NOTIFICATION WHERE SEND_REQUEST_KEY = '$K#R3'")"
check "고객 알림함엔 마지막 것만" 200 "\"sendStatus\":\"실패\"" "$(call "$F" GET /api/mypage/notifications)"
same "고객 알림함 1건 (가입 쿠폰 광고 문자 빼고)" 1 "$(call "$F" GET /api/mypage/notifications | sed '$d' | grep -o '"eventType":"[^"]*"' | grep -v 쿠폰발급 | wc -l | tr -d ' ')"
FIRST=$(SQL "SELECT NOTIFICATION_ID FROM NOTIFICATION WHERE SEND_REQUEST_KEY = '$K'")
LAST=$(SQL "SELECT NOTIFICATION_ID FROM NOTIFICATION WHERE SEND_REQUEST_KEY = '$K#R2'")
check "알림 메뉴 없음(admin01)" 403 "'알림' 메뉴" "$(call "$J1" GET /api/admin/notifications)"
check "재발송 권한 없음(admin01)" 403 '' "$(call "$J1" POST /api/admin/notifications/$LAST/resend)"
check "이미 다시 보낸 것은 못 함" 409 NOTI_RETRIED "$(call "$J2" POST /api/admin/notifications/$FIRST/resend)"
check "관리자 재발송 (3차)" 200 "\"requestKey\":\"$K#R3\"" "$(call "$J2" POST /api/admin/notifications/$LAST/resend)"
# 10초마다 도는 자동 발송이 확인 전에 이 행을 먼저 보낼 수 있음 (가짜 업체가 아직 실패 중이라 '실패') → 둘 다 맞음 (2026-12-22 불안정 원인)
same "재발송 행: 관리자·요청(또는 바로 보내져 실패)" "admin02|요청|3" "$(SQL "SELECT CONCAT(ADMIN_ID, '|', IF(SEND_STATUS IN ('요청', '실패'), '요청', SEND_STATUS), '|', RETRY_NO) FROM NOTIFICATION WHERE SEND_REQUEST_KEY = '$K#R3'")"
run
R3=$(SQL "SELECT NOTIFICATION_ID FROM NOTIFICATION WHERE SEND_REQUEST_KEY = '$K#R3'")
check "3번 다 쓰면 더 못 함" 409 NOTI_RETRY_MAX "$(call "$J2" POST /api/admin/notifications/$R3/resend)"
same "재발송 관리자기록" 1 "$(SQL "SELECT COUNT(*) FROM ADMIN_LOG WHERE ADMIN_ID = 'admin02' AND MENU = '알림' AND TARGET_TYPE = '알림발송ID' AND TARGET_KEY = '$LAST'")"
OKID=$(SQL "SELECT NOTIFICATION_ID FROM NOTIFICATION WHERE SEND_REQUEST_KEY = '결제완료|알림톡|$NO'")
check "성공한 알림은 재발송 못 함" 409 NOTI_NOT_FAILED "$(call "$J2" POST /api/admin/notifications/$OKID/resend)"

# ── 영구 실패: 자동 재시도 안 함, 관리자는 됨
NP=$(order "$P" 1); pay "$P" "$NP"; run; run
KP="결제완료|알림톡|$NP"
same "영구 실패, 자동 재시도 없음" "실패|영구|0" "$(SQL "SELECT CONCAT(SEND_STATUS, '|', FAIL_KIND, '|', (SELECT COUNT(*) FROM NOTIFICATION R WHERE R.RETRY_OF_ID = N.NOTIFICATION_ID)) FROM NOTIFICATION N WHERE SEND_REQUEST_KEY = '$KP'")"
PID=$(SQL "SELECT NOTIFICATION_ID FROM NOTIFICATION WHERE SEND_REQUEST_KEY = '$KP'")
check "영구 실패도 관리자 재발송" 200 "\"requestKey\":\"$KP#R1\"" "$(call "$J2" POST /api/admin/notifications/$PID/resend)"

# ── 관리자 목록·숫자·틀
check "목록: 주문번호로 찾기" 200 "\"orderNo\":\"$NF\"" "$(call "$J2" GET "/api/admin/notifications?q=$NF")"
check "목록: 번호 가림" 200 '"phoneMasked":"010-\*\*\*\*-9999"' "$(call "$J2" GET "/api/admin/notifications?q=$NF")"
check "목록: 실패만" 200 '"sendStatus":"실패"' "$(call "$J2" GET "/api/admin/notifications?status=%EC%8B%A4%ED%8C%A8")"
[ -n "$(call "$J2" GET "/api/admin/notifications?status=%EC%8B%A4%ED%8C%A8" | sed '$d' | grep -o '"sendStatus":"[^"]*"' | grep -v 실패)" ] && { NG=$((NG+1)); echo "NG  실패 필터에 다른 상태"; } || { OK=$((OK+1)); echo "OK  실패 필터엔 실패만"; }
check "상태별 숫자" 200 '"sendStatus":"성공","today":[1-9]' "$(call "$J2" GET /api/admin/notifications/summary)"
check "틀 목록 (30일 발송 수)" 200 '"templateCode":"ORDER_PAID_KAKAO","eventType":"결제완료".*"sent30d":[1-9]' "$(call "$J2" GET /api/admin/notifications/templates)"

# ── 재입고 알림
call "$J2" POST /api/admin/stocktakes '{"memo":"알림 시험: 재고 0으로"}' > "$J2.out"; SID=$(val "$(cat "$J2.out")" stocktakeId)
call "$J2" POST /api/admin/stocktakes/$SID/lines '{"productId":1250,"optionSeq":1,"countedQty":0}' > /dev/null
call "$J2" POST /api/admin/stocktakes/$SID/lines/1/adjust '{"reason":"알림 시험"}' > /dev/null
call "$J2" POST /api/admin/stocktakes/$SID/complete > /dev/null
same "시험 옵션 재고 0" 0 "$(SQL "SELECT STOCK_QTY FROM PRODUCT_OPTION WHERE PRODUCT_ID = 1250 AND OPTION_SEQ = 1")"
check "살 수 있는 옵션은 신청 못 함" 409 IN_STOCK "$(call "$A" POST /api/restock '{"productId":1250,"optionSeq":2}')"
check "없는 옵션" 404 '' "$(call "$A" POST /api/restock '{"productId":1250,"optionSeq":9}')"
L=$(mktemp); call "$L" GET /api/auth/csrf > /dev/null
check "로그인 없이 신청" 401 LOGIN_REQUIRED "$(call "$L" POST /api/restock '{"productId":1250,"optionSeq":1}')"; rm -f "$L" "$L.body"
R=$(call "$A" POST /api/restock '{"productId":1250,"optionSeq":1}')
check "재입고 알림 신청" 200 '"optionSeq":1' "$R"; IID=$(val "$R" interestId)
check "두 번 눌러도 같은 신청" 200 "\"interestId\":$IID" "$(call "$A" POST /api/restock '{"productId":1250,"optionSeq":1}')"
check "상품 상세: 기다리는 옵션 (신청 번호)" 200 "^\[{\"interestId\":$IID,\"productId\":1250,\"optionSeq\":1}\]$" "$(call "$A" GET "/api/restock/options?productId=1250")"
check "마이페이지 재입고 목록" 200 "\"interestId\":$IID,\"productId\":1250,\"optionSeq\":1,\"productName\":\"미니멀 체크 머플러\",\"colorName\":\"카멜\",\"sizeName\":\"FREE\",\"imageUrl\":[^,]*,\"alertStatus\":\"대기\",\"buyable\":false" "$(call "$A" GET /api/mypage/restock)"
R=$(call "$P" POST /api/restock '{"productId":1250,"optionSeq":1}'); IP=$(val "$R" interestId)
check "다른 회원 신청 취소" 200 '' "$(call "$P" DELETE /api/restock/$IP)"
check "취소한 것 다시 취소" 404 '' "$(call "$P" DELETE /api/restock/$IP)"
check "남의 신청은 취소 못 함" 404 '' "$(call "$P" DELETE /api/restock/$IID)"
check "관리자: 재입고 대기 (옵션별)" 200 '"productId":1250,"optionSeq":1,"productName":"미니멀 체크 머플러","colorName":"카멜","sizeName":"FREE","optionStatus":"판매중","stockQty":0,"waiting":1' "$(call "$J2" GET /api/admin/notifications/summary)"
run
same "재고 0이면 안 보냄" "대기" "$(SQL "SELECT ALERT_STATUS FROM INTEREST WHERE INTEREST_ID = $IID")"
R=$(call "$J2" POST /api/admin/receipts '{"supplierName":"알림시험","lines":[{"productId":1250,"optionSeq":1,"expectedQty":2}]}'); RID=$(val "$R" receiptId)
call "$J2" POST /api/admin/receipts/$RID/lines/1/arrive '{"arrivedQty":2,"defectiveQty":0}' > /dev/null
same "입고 2개" 2 "$(SQL "SELECT STOCK_QTY FROM PRODUCT_OPTION WHERE PRODUCT_ID = 1250 AND OPTION_SEQ = 1")"
run
same "재입고 알림 (상품·옵션)" "성공|신청하신 미니멀 체크 머플러 카멜/FREE이 다시 입고되었습니다" "$(NOTI "재입고|알림톡|$IID")"
same "신청은 보냄으로" "발송완료" "$(SQL "SELECT ALERT_STATUS FROM INTEREST WHERE INTEREST_ID = $IID")"
same "취소한 신청엔 안 보냄" 0 "$(SQL "SELECT COUNT(*) FROM NOTIFICATION WHERE INTEREST_ID = $IP")"
check "보낸 신청은 취소 못 함" 404 '' "$(call "$A" DELETE /api/restock/$IID)"
check "마이페이지: 보냄·지금 살 수 있음" 200 "\"interestId\":$IID,.*\"alertStatus\":\"발송완료\",\"buyable\":true" "$(call "$A" GET /api/mypage/restock)"
check "상품 상세: 기다리는 옵션 없음" 200 '^\[\]$' "$(call "$A" GET "/api/restock/options?productId=1250")"
check "알림함에 재입고" 200 '"eventType":"재입고"' "$(call "$A" GET /api/mypage/notifications)"

echo "── 새 기기 로그인 알림 (2026-12-22)"
D=$(mktemp); NDID="nd$(date +%s%N | cut -c6-14)"; signup "$D" "$NDID" 4321
NDM=$(SQL "SELECT MEMBER_ID FROM MEMBER WHERE LOGIN_ID = '$NDID'")
nd_count() { SQL "SELECT COUNT(*) FROM NOTIFICATION N JOIN NOTIFICATION_TEMPLATE T ON T.TEMPLATE_CODE = N.TEMPLATE_CODE WHERE N.MEMBER_ID = $NDM AND T.EVENT_TYPE = '새기기로그인'"; }
login_as() {  # login_as 쿠키 기기정보 → 그 기기로 로그인
  curl -s -b "$1" -c "$1" -A "$2" -H "Content-Type: application/json" -H "X-XSRF-TOKEN: $(xsrf "$1")" \
       --data '{"loginId":"'$NDID'","password":"shop-test-77"}' -o /dev/null -w '%{http_code}' "$B/api/auth/login"
}
run
same "가입 뒤 첫 로그인은 알림 없음" 0 "$(nd_count)"
call "$D" POST /api/auth/login '{"loginId":"'$NDID'","password":"shop-test-77"}' > /dev/null; run
same "같은 기기로 다시 로그인: 알림 없음" 0 "$(nd_count)"
IPHONE='Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1'
same "처음 보는 기기로 로그인" 200 "$(login_as "$D" "$IPHONE")"; run
same "새 기기 알림 (문자)" 1 "$(nd_count)"
same "알림 문구: 기기 이름·비밀번호 안내" 1 "$(SQL "SELECT COUNT(*) FROM NOTIFICATION WHERE MEMBER_ID = $NDM AND SENT_BODY LIKE '%새 기기(Safari · iOS,%비밀번호를 바꿔%'")"
same "그 기기로 또 로그인: 더 안 보냄" 200 "$(login_as "$D" "$IPHONE")"; run
same "새 기기 알림은 그대로 1건" 1 "$(nd_count)"
rm -f "$D" "$D.body"

echo "통과 $OK / 실패 $NG"
for f in $A $F $P $J1 $J2; do rm -f "$f" "$f.body" "$f.out"; done
[ $NG -eq 0 ]

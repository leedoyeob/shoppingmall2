#!/bin/bash
# 관리자 주문관리 API 흐름 시험 (2026-12-03). 백엔드가 local 프로필로 떠 있어야 함 (샘플 관리자 비밀번호 admin1234!)
# 사용법: bash tests/api/admin_order_smoke.sh [주소]
# 관리자 권한(샘플): admin01 주문 조회·배송 처리 / admin02 전부 처리 / admin03 주문 조회만
# 주문: 티셔츠 101 ×2 + 셔츠 105 ×1 → 상자 두 개로 나눠 보내고 받음 / 다른 주문: 카드 승인취소 실패 → 관리자가 다시
# 샘플 재고가 줄어든 채로 남음 (보낸 주문) → tests/mysql/run.sh로 되돌림
B=${1:-http://localhost:8081}
. "$(dirname "$0")/admin_login.sh"
A=$(mktemp); OK=0; NG=0
. "$(dirname "$0")/sql_helper.sh"   # SQL "…" (출력 잃어버림 다시 조회)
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
ADDR='"receiver":{"name":"관리시험","phone":"010-7777-9999","zipcode":"06236","roadAddress":"서울 강남구 테헤란로 1"}'
order() {  # order 요청키 본문(items 등) → 주문번호 (결제 전)
  local s t f
  s=$(call "$A" POST /api/orders/sheet "{$2}")
  t=$(echo "$s" | sed '$d' | grep -o '"notice":{"termsId":[0-9]*' | grep -o '[0-9]*$')
  f=$(echo "$s" | sed '$d' | grep -o '"pricing":{[^}]*' | grep -o '"finalAmount":[0-9]*' | cut -d: -f2)
  val "$(call "$A" POST /api/orders "{$2,$ADDR,\"agreed\":true,\"termsId\":$t,\"requestKey\":\"ax-$ID-$1\",\"expectedFinalAmount\":$f}")" orderNo
}
pay() { call "$A" POST /api/orders/$1/pay '{"cardCompanyCode":"C03","installmentMonths":0,"idempotencyKey":"ax-'$ID'-'$1'","simulateDecline":false}' > /dev/null; }
stock() { SQL "SELECT STOCK_QTY FROM PRODUCT_OPTION WHERE PRODUCT_ID = $1 AND OPTION_SEQ = 1"; }

call "$A" GET /api/auth/csrf > /dev/null
fresh() { local j=$(mktemp); call "$j" GET /api/auth/csrf > /dev/null; echo "$j"; }   # 새 브라우저 (CSRF 쿠키만)
ID="a$(date +%H%M%S)$RANDOM"; ID=${ID:0:20}; PHONE="010-$(printf %04d $((RANDOM % 10000)))-$(printf %04d $((RANDOM % 10000)))"
CODE=$(call "$A" POST /api/auth/phone/send '{"phone":"'$PHONE'"}' | grep -o '"devCode":"[0-9]*"' | grep -o '[0-9]\{6\}')
call "$A" POST /api/auth/phone/verify '{"phone":"'$PHONE'","code":"'$CODE'"}' > /dev/null
TERMS=$(curl -s "$B/api/terms/signup" | grep -o '"termsId":[0-9]*' | cut -d: -f2 | paste -sd, -)
call "$A" POST /api/members '{"loginId":"'$ID'","password":"shop-test-77","memberName":"관리시험","memberPhone":"'$PHONE'","agreedTermsIds":['$TERMS']}' > /dev/null
call "$A" POST /api/auth/login '{"loginId":"'$ID'","password":"shop-test-77"}' > /dev/null

# 관리자 세 명 (쿠키 따로)
J1=$(mktemp); J2=$(mktemp); J3=$(mktemp)
for j in $J1 $J2 $J3; do call "$j" GET /api/auth/csrf > /dev/null; done
check "관리자 로그인: 비밀번호 틀림 (몇 번째인지 안 알려 줌: 아이디가 있는지 드러나지 않게)" 401 'ADMIN_LOGIN_FAILED.*맞지 않습니다."}' "$(call "$J1" POST /api/admin/auth/login '{"adminId":"admin01","password":"wrong"}')"
check "관리자 로그인: 비밀번호 맞으면 2차 인증 단계 (아직 로그인 아님)" 200 '"step":"OTP' "$(call "$J1" POST /api/admin/auth/login '{"adminId":"admin01","password":"admin1234!"}')"
check "2차 인증 전에는 관리자 API 못 씀" 401 '' "$(call "$J1" GET /api/admin/orders)"
check "관리자 로그인: admin01 인증번호까지 (메뉴 권한)" 200 '"배송":"처리"' "$(alogin "$J1" '{"adminId":"admin01","password":"admin1234!"}')"
same "성공하면 실패 횟수 0" 0 "$(SQL "SELECT LOGIN_FAIL_COUNT FROM ADMIN WHERE ADMIN_ID = 'admin01'")"
alogin "$J2" '{"adminId":"admin02","password":"admin1234!"}' > /dev/null
alogin "$J3" '{"adminId":"admin03","password":"admin1234!"}' > /dev/null
check "퇴사 관리자는 로그인 못 함" 401 'ADMIN_LOGIN_FAILED' "$(call "$(fresh)" POST /api/admin/auth/login '{"adminId":"admin99","password":"admin1234!"}')"
check "회원 세션으로 관리자 API" 401 '관리자로 로그인' "$(call "$A" GET /api/admin/orders)"
check "관리자 세션으로 회원 API" 401 'LOGIN_REQUIRED' "$(call "$J1" GET /api/orders)"

# ── 주문 + 결제
NO=$(order 1 '"items":[{"productId":101,"optionSeq":1,"quantity":2},{"productId":105,"optionSeq":1,"quantity":1}],"usePoint":0')
pay "$NO"
check "목록: 발송대기에 보임 (아직 안 보낸 3개 + 사은품 1)" 200 "\"orderNo\":\"$NO\".*\"unsentQty\":4" "$(call "$J1" GET "/api/admin/orders?view=%EB%B0%9C%EC%86%A1%EB%8C%80%EA%B8%B0&q=$NO")"
check "목록: 전화번호로 찾기" 200 "\"orderNo\":\"$NO\"" "$(call "$J1" GET "/api/admin/orders?q=${PHONE//-/}")"
# 주문일 조건 (2026-12-22, 대시보드에서 눌러 들어옴)
OD=$(SQL "SELECT DATE(ORDERED_AT) FROM ORDERS WHERE ORDER_NO = '$NO'")
check "목록: 주문일 조건 안 → 보임" 200 "\"orderNo\":\"$NO\"" "$(call "$J1" GET "/api/admin/orders?q=$NO&from=$OD&to=$OD")"
check "목록: 결제일 기준 → 보임" 200 "\"orderNo\":\"$NO\"" "$(call "$J1" GET "/api/admin/orders?q=$NO&from=$(SQL "SELECT DATE(PAID_AT) FROM PAYMENT WHERE ORDER_NO = '$NO'")&to=2099-12-31&by=paid")"
check "목록: 발송일 기준 (아직 안 보냄) → 안 보임" 200 '"total":0' "$(call "$J1" GET "/api/admin/orders?q=$NO&from=2020-01-01&to=2099-12-31&by=shipped")"
check "목록: 날짜 기준 이상한 값" 400 '날짜 기준' "$(call "$J1" GET "/api/admin/orders?from=2026-01-01&by=x")"
same "목록: 결제일 하루 건수 = DB 결제 수" "$(SQL "SELECT COUNT(DISTINCT ORDER_NO) FROM PAYMENT WHERE PAID_AT >= '$OD' AND PAID_AT < '$OD' + INTERVAL 1 DAY")" \
  "$(call "$J1" GET "/api/admin/orders?view=%EC%A0%84%EC%B2%B4&from=$OD&to=$OD&by=paid" | grep -o '"total":[0-9]*' | cut -d: -f2)"
check "목록: 주문일 조건 밖 → 안 보임" 200 '"total":0' "$(call "$J1" GET "/api/admin/orders?q=$NO&from=2020-01-01&to=2020-01-31")"
same "목록: 하루 조건 건수 = DB" "$(SQL "SELECT COUNT(*) FROM ORDERS WHERE ORDERED_AT >= '$OD' AND ORDERED_AT < '$OD' + INTERVAL 1 DAY")" \
  "$(call "$J1" GET "/api/admin/orders?view=%EC%A0%84%EC%B2%B4&from=$OD&to=$OD" | grep -o '"total":[0-9]*' | cut -d: -f2)"
D=$(call "$J1" GET /api/admin/orders/$NO)
check "상세: 주문자 휴대폰(복호화)·안 보낸 수량(사은품 줄 3 포함)·권한" 200 "\"phone\":\"$PHONE\".*\"unsent\":{\"1\":2,\"2\":1,\"3\":1}.*\"can\":{\"ship\":true,\"refund\":false,\"memo\":false}" "$D"
same "상세를 보면 관리자기록(조회)" 1 "$(SQL "SELECT COUNT(*) FROM ADMIN_LOG WHERE ADMIN_ID = 'admin01' AND LOG_TYPE = '조회' AND TARGET_KEY = '$NO'")"
check "조회 권한만(admin03) → 상자 못 만듦" 403 'ADMIN_MENU' "$(call "$J3" POST /api/admin/orders/$NO/boxes '{"lines":[{"orderCode":1,"qty":1}]}')"

# ── 상자 1: 티셔츠 2개 중 1개
check "담을 수 있는 수량보다 많이" 409 '2개까지' "$(call "$J1" POST /api/admin/orders/$NO/boxes '{"lines":[{"orderCode":1,"qty":3}]}')"
R=$(call "$J1" POST /api/admin/orders/$NO/boxes '{"lines":[{"orderCode":1,"qty":1}]}')
check "상자 1 만들기" 201 '"dispatchId"' "$R"; B1=$(val "$R" dispatchId)
check "고객 상세: 담긴 만큼 취소 가능 수량 줄어듦" 200 '"cancelable":{"1":1,"2":1}' "$(call "$A" GET /api/orders/$NO)"
check "운송장 형식" 409 'TRACKING_FORMAT' "$(call "$J1" PUT /api/admin/boxes/$B1/tracking '{"carrierCode":"04","trackingNo":"12"}')"
check "운송장 넣기 전에 발송" 409 '운송장을 넣은' "$(call "$J1" POST /api/admin/boxes/$B1/ship)"
T1="6$(date +%H%M%S)$(printf %05d $RANDOM)"; T2="5$(date +%H%M%S)$(printf %05d $RANDOM)"   # 운송장은 택배사마다 겹치면 안 됨
check "운송장 넣기 (하이픈은 지움)" 204 '' "$(call "$J1" PUT /api/admin/boxes/$B1/tracking '{"carrierCode":"04","trackingNo":"'${T1:0:4}-${T1:4}'"}')"
same "배송대기 · 운송장 · 넣은 관리자" "배송대기	$T1	admin01" "$(SQL "SELECT SHIPMENT_STATUS, TRACKING_NO, ADMIN_ID FROM DISPATCH WHERE DISPATCH_ID = $B1")"
check "발송" 204 '' "$(call "$J1" POST /api/admin/boxes/$B1/ship)"
same "주문은 배송중으로 (DB가 상자 상태로 맞춤)" "배송중" "$(SQL "SELECT ORDER_STATUS FROM ORDERS WHERE ORDER_NO = '$NO'")"
check "보낸 상자는 취소 못 함" 409 '이미 보낸' "$(call "$J1" POST /api/admin/boxes/$B1/cancel)"
check "고객 상세: 택배사·운송장·배송 조회 주소" 200 '"carrierName":"CJ대한통운".*"trackingNo":"'$T1'","trackingUrl":"https://trace.cjlogistics.com/next/tracking.html?wblNo='$T1'"' "$(call "$A" GET /api/orders/$NO)"
check "배송중이면 고객 취소는 남은 줄도 고객센터 안내" 409 '' "$(call "$A" POST /api/orders/$NO/cancel-request '{"lines":[{"orderCode":1,"qty":1}]}')"

# ── 상자 2: 나머지 → 취소 → 다시
R=$(call "$J1" POST /api/admin/orders/$NO/boxes '{"lines":[{"orderCode":1,"qty":1},{"orderCode":2,"qty":1}]}')
B2=$(val "$R" dispatchId)
check "상자 2 취소 (보내기 전)" 204 '' "$(call "$J1" POST /api/admin/boxes/$B2/cancel)"
check "취소한 상자 수량은 다시 담을 수 있음" 200 '"unsent":{"1":1,"2":1}' "$(call "$J1" GET /api/admin/orders/$NO)"
R=$(call "$J1" POST /api/admin/orders/$NO/boxes '{"lines":[{"orderCode":1,"qty":1},{"orderCode":2,"qty":1}]}')
B3=$(val "$R" dispatchId)
call "$J1" PUT /api/admin/boxes/$B3/tracking '{"carrierCode":"05","trackingNo":"'$T2'"}' > /dev/null
call "$J1" POST /api/admin/boxes/$B3/ship > /dev/null
check "상자 1 배송완료" 204 '' "$(call "$J1" POST /api/admin/boxes/$B1/deliver)"
same "한 상자만 받으면 주문은 아직 배송중" "배송중" "$(SQL "SELECT ORDER_STATUS FROM ORDERS WHERE ORDER_NO = '$NO'")"
call "$J1" POST /api/admin/boxes/$B3/deliver > /dev/null
same "둘 다 받으면 배송완료" "배송완료" "$(SQL "SELECT ORDER_STATUS FROM ORDERS WHERE ORDER_NO = '$NO'")"
same "배송이력: 관리자 admin01이 한 상태 변경" "1" "$(SQL "SELECT COUNT(*) > 0 FROM SHIPMENT_HISTORY H JOIN SHIPMENT S ON S.SHIPMENT_ID = H.SHIPMENT_ID WHERE S.ORDER_NO = '$NO' AND H.SOURCE = '관리자' AND H.ADMIN_ID = 'admin01' AND H.NEW_STATUS = '배송완료'")"
check "목록: 발송대기에서 빠짐" 200 '"total":0' "$(call "$J1" GET "/api/admin/orders?view=%EB%B0%9C%EC%86%A1%EB%8C%80%EA%B8%B0&q=$NO")"

# ── 관리자 메모: 주문 처리 권한
check "메모: 주문 조회만(admin01)" 403 'ADMIN_MENU' "$(call "$J1" PUT /api/admin/orders/$NO/memo '{"memo":"포장 꼼꼼히"}')"
check "메모: admin02" 204 '' "$(call "$J2" PUT /api/admin/orders/$NO/memo '{"memo":"포장 꼼꼼히"}')"
same "메모 저장·고친사람" "포장 꼼꼼히	admin02" "$(SQL "SELECT ADMIN_MEMO, UPDATED_BY FROM ORDERS WHERE ORDER_NO = '$NO'")"

# ── 카드 승인취소 실패 → 환불 지연 → 관리자가 다시
NO2=$(order 2 '"items":[{"productId":101,"optionSeq":1,"quantity":1}],"usePoint":0')
pay "$NO2"
call "$A" POST "/api/dev/fake-pg/fail-next-cancel?count=1" > /dev/null
check "고객 취소: 승인취소 지연 안내" 200 '"refunded":false' "$(call "$A" POST /api/orders/$NO2/cancel-request '{"lines":[{"orderCode":1,"qty":1}]}')"
same "결제취소 실패 · 결제상태는 아직 결제완료" "실패	결제완료" "$(SQL "SELECT PC.CANCEL_STATUS, P.PAY_STATUS FROM PAYMENT_CANCEL PC JOIN PAYMENT_DETAIL D ON D.PAYMENT_DETAIL_ID = PC.PAYMENT_DETAIL_ID JOIN PAYMENT P ON P.PAYMENT_ID = D.PAYMENT_ID WHERE P.ORDER_NO = '$NO2'")"
check "목록: 환불지연에 보임" 200 "\"orderNo\":\"$NO2\".*\"refundFailCount\":1" "$(call "$J2" GET "/api/admin/orders?view=%ED%99%98%EB%B6%88%EC%A7%80%EC%97%B0&q=$NO2")"
PCID=$(SQL "SELECT PC.PAYMENT_CANCEL_ID FROM PAYMENT_CANCEL PC JOIN PAYMENT_DETAIL D ON D.PAYMENT_DETAIL_ID = PC.PAYMENT_DETAIL_ID JOIN PAYMENT P ON P.PAYMENT_ID = D.PAYMENT_ID WHERE P.ORDER_NO = '$NO2'")
check "상세: 다시 할 수 있는 환불" 200 "\"paymentCancelId\":$PCID,.*\"status\":\"실패\".*\"retryable\":true" "$(call "$J2" GET /api/admin/orders/$NO2)"
check "다시: 결제 처리 권한 없음(admin01)" 403 'ADMIN_MENU' "$(call "$J1" POST /api/admin/refunds/$PCID/retry)"
check "다시: admin02 → 완료" 200 '"ok":true' "$(call "$J2" POST /api/admin/refunds/$PCID/retry)"
same "실패 행은 그대로, 새 행 완료(관리자), 결제취소" "실패,완료	관리자	결제취소" "$(SQL "SELECT GROUP_CONCAT(PC.CANCEL_STATUS ORDER BY PC.PAYMENT_CANCEL_ID), MAX(PC.CANCEL_REQUESTED_BY), MAX(P.PAY_STATUS) FROM PAYMENT_CANCEL PC JOIN PAYMENT_DETAIL D ON D.PAYMENT_DETAIL_ID = PC.PAYMENT_DETAIL_ID JOIN PAYMENT P ON P.PAYMENT_ID = D.PAYMENT_ID WHERE P.ORDER_NO = '$NO2'")"
check "같은 실패를 두 번 다시 못 함" 409 'REFUND_NOT_RETRYABLE' "$(call "$J2" POST /api/admin/refunds/$PCID/retry)"
check "목록: 환불지연에서 빠짐" 200 '"total":0' "$(call "$J2" GET "/api/admin/orders?view=%ED%99%98%EB%B6%88%EC%A7%80%EC%97%B0&q=$NO2")"

# ── 5번 틀리면 잠금 (admin03, 끝나면 admin02가 풀어 줌)
for i in 1 2 3 4; do call "$(fresh)" POST /api/admin/auth/login '{"adminId":"admin03","password":"bad"}' > /dev/null; done
check "5번째 틀림 → 잠금" 401 'ADMIN_LOCKED' "$(call "$(fresh)" POST /api/admin/auth/login '{"adminId":"admin03","password":"bad"}')"
check "잠기면 맞는 비밀번호도 안 됨" 401 'ADMIN_LOCKED' "$(call "$(fresh)" POST /api/admin/auth/login '{"adminId":"admin03","password":"admin1234!"}')"
same "상태변경 관리자기록 (재직→잠금)" "재직	잠금" "$(SQL "SELECT OLD_VALUE, NEW_VALUE FROM ADMIN_LOG WHERE TARGET_ADMIN_ID = 'admin03' AND LOG_TYPE = '상태변경' ORDER BY ADMIN_LOG_ID DESC LIMIT 1")"
SQL "SET @admin_id = 'admin02', @access_ip = '127.0.0.1'; UPDATE ADMIN SET ADMIN_STATUS = '재직', LOGIN_FAIL_COUNT = 0, UPDATED_BY = 'admin02' WHERE ADMIN_ID = 'admin03'"

check "로그아웃" 204 '' "$(call "$J1" POST /api/admin/auth/logout)"
check "로그아웃 뒤 관리자 API" 401 '' "$(call "$J1" GET /api/admin/orders)"

rm -f "$A" "$A.body" "$J1" "$J1.body" "$J2" "$J2.body" "$J3" "$J3.body"
echo "결과: 통과 $OK, 실패 $NG"
[ "$NG" = 0 ]

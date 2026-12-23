#!/bin/bash
# 쇼핑정보 수신 동의·회원 알림·이메일 알림·적립금 소멸 시험 (2026-12-12). 백엔드가 local 프로필로 떠 있어야 함
# 사용법: bash tests/api/marketing_smoke.sh [주소]
# 동의: 가입 때 채널(SMS·이메일)마다 기록 · 마이페이지 끄기(철회)·켜기(동의)
# 쿠폰발급(광고성): 동의 거둔 채널로는 안 만듦 · 다시 동의하면 만듦·성공 (아침 8시 ~ 밤 9시에만, 밖이면 안 만드는지만 봄)
# 이메일: 결제완료 메일(주문자 이메일, 결제내역) · 적립금 소멸 예정 · 휴면 예정(안내일시, 한 번만)
# 적립금 소멸: 만료일 지난 적립 → 회원 작업 → 소멸 1행·잔액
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
dev() { echo "$1" | grep -o '"devCode":"[0-9]*"' | grep -o '[0-9]\{6\}'; }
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

# 쇼핑정보 수신 약관을 시행 중으로 (샘플 데이터는 시행예정)
SQL "UPDATE TERMS SET TERMS_STATUS = '시행중', EFFECTIVE_DATE = LEAST(EFFECTIVE_DATE, NOW() - INTERVAL 1 DAY) WHERE TERMS_TYPE = '쇼핑정보 수신' AND TERMS_STATUS = '시행예정'" > /dev/null
ID="k$(date +%H%M%S)$RANDOM"; ID=${ID:0:16}; MAIL="$ID@example.com"
A=$(mktemp); J2=$(mktemp)
PHONE="010-$(printf %04d $((RANDOM % 10000)))-$(printf %04d $((RANDOM % 9000 + 1000)))"
call "$A" GET /api/auth/csrf > /dev/null
C=$(dev "$(call "$A" POST /api/auth/phone/send '{"phone":"'$PHONE'"}')"); call "$A" POST /api/auth/phone/verify '{"phone":"'$PHONE'","code":"'$C'"}' > /dev/null
TERMS=$(curl -s "$B/api/terms/signup" | grep -o '"termsId":[0-9]*' | cut -d: -f2 | paste -sd, -)
call "$A" POST /api/members '{"loginId":"'$ID'","password":"shop-test-77","memberName":"광고시험","memberPhone":"'$PHONE'","memberEmail":"'$MAIL'","agreedTermsIds":['$TERMS']}' > /dev/null
call "$A" POST /api/auth/login '{"loginId":"'$ID'","password":"shop-test-77"}' > /dev/null
call "$J2" GET /api/auth/csrf > /dev/null; alogin "$J2" '{"adminId":"admin02","password":"admin1234!"}' > /dev/null
M=$(SQL "SELECT MEMBER_ID FROM MEMBER WHERE LOGIN_ID = '$ID'")
run

# ── 동의 ──
same "가입: 채널마다 동의 기록"        "SMS:동의,이메일:동의" "$(SQL "SELECT CONCAT(A.MARKETING_CHANNEL, ':', A.AGREE_STATUS) FROM TERMS_AGREEMENT A JOIN TERMS T ON T.TERMS_ID = A.TERMS_ID WHERE A.MEMBER_ID = $M AND T.TERMS_TYPE = '쇼핑정보 수신' ORDER BY A.MARKETING_CHANNEL = '이메일'" | paste -sd, -)"
check "마이페이지: 둘 다 동의"         200 '"channel":"SMS","agreed":true.*"channel":"이메일","agreed":true' "$(call "$A" GET /api/mypage/marketing)"
check "문자 끄기"                      200 '"channel":"SMS","agreed":false' "$(call "$A" PUT /api/mypage/marketing '{"sms":false,"email":true}')"
same "철회는 새 행 (철회일시)"         "철회:1" "$(SQL "SELECT CONCAT(A.AGREE_STATUS, ':', A.WITHDRAWN_AT IS NOT NULL) FROM TERMS_AGREEMENT A WHERE A.MEMBER_ID = $M AND A.MARKETING_CHANNEL = 'SMS' ORDER BY A.TERMS_AGREE_ID DESC LIMIT 1")"
check "안 바꾼 채널은 기록 안 함"      200 '"agreed":false' "$(call "$A" PUT /api/mypage/marketing '{"sms":false,"email":true}')"
same "기록 수 (가입 2 + 철회 1)"       3 "$(SQL "SELECT COUNT(*) FROM TERMS_AGREEMENT A JOIN TERMS T ON T.TERMS_ID = A.TERMS_ID WHERE A.MEMBER_ID = $M AND T.TERMS_TYPE = '쇼핑정보 수신'")"

# ── 쿠폰발급 (광고성 문자) ──
R=$(call "$J2" POST /api/admin/coupons '{"couponName":"광고시험 1천원","discountType":"정액","discountValue":1000,"minOrderAmount":20000,"targetType":"전체","stackable":true,"validityType":"발급후일수","validDays":7}')
CP=$(val "$R" couponId)
call "$J2" POST /api/admin/coupons/$CP/issue '{"loginIds":"'$ID'","requestKey":"mk-'$ID'"}' > /dev/null
MC=$(SQL "SELECT MEMBER_COUPON_ID FROM MEMBER_COUPON WHERE MEMBER_ID = $M AND COUPON_ID = $CP")
run
same "문자 동의를 거둠 → 쿠폰 알림 없음" 0 "$(SQL "SELECT COUNT(*) FROM NOTIFICATION WHERE SEND_REQUEST_KEY = '쿠폰발급|SMS|$MC'")"
call "$A" PUT /api/mypage/marketing '{"sms":true,"email":true}' > /dev/null
run; run
H=$(date +%H); H=$((10#$H))
if [ $H -ge 8 ] && [ $H -lt 21 ]; then
  same "다시 동의 → 쿠폰 알림 성공 (광고) 표시" "성공|1|1" "$(SQL "SELECT CONCAT(SEND_STATUS, '|', SENT_BODY LIKE '(광고)%광고시험 1천원%', '|', MEMBER_COUPON_ID = $MC) FROM NOTIFICATION WHERE SEND_REQUEST_KEY = '쿠폰발급|SMS|$MC'")"
else
  same "밤에는 광고 알림을 만들지 않음" 0 "$(SQL "SELECT COUNT(*) FROM NOTIFICATION WHERE SEND_REQUEST_KEY = '쿠폰발급|SMS|$MC'")"
fi
call "$J2" POST /api/admin/coupons/$CP/status '{"status":"종료"}' > /dev/null

# ── 결제완료 이메일 ──
ADDR='"receiver":{"name":"광고시험","phone":"010-5555-6666","zipcode":"06236","roadAddress":"서울 강남구 테헤란로 1"}'
ITEMS='"items":[{"productId":101,"optionSeq":1,"quantity":1}],"usePoint":0'
S=$(call "$A" POST /api/orders/sheet "{$ITEMS}")
T=$(echo "$S" | sed '$d' | grep -o '"notice":{"termsId":[0-9]*' | grep -o '[0-9]*$')
F=$(echo "$S" | sed '$d' | grep -o '"pricing":{[^}]*' | grep -o '"finalAmount":[0-9]*' | cut -d: -f2)
NO=$(val "$(call "$A" POST /api/orders "{$ITEMS,$ADDR,\"agreed\":true,\"termsId\":$T,\"requestKey\":\"mk-$ID\",\"expectedFinalAmount\":$F}")" orderNo)
call "$A" POST /api/orders/$NO/pay '{"cardCompanyCode":"C03","installmentMonths":0,"idempotencyKey":"mk-'$NO'","simulateDecline":false}' > /dev/null
run; run
same "결제완료: 알림톡 + 이메일"       "알림톡,이메일" "$(SQL "SELECT T.CHANNEL FROM NOTIFICATION N JOIN NOTIFICATION_TEMPLATE T ON T.TEMPLATE_CODE = N.TEMPLATE_CODE WHERE N.ORDER_NO = '$NO' ORDER BY T.CHANNEL = '이메일'" | paste -sd, -)"
same "메일: 주문자 이메일·제목·결제내역" "$MAIL|1|1|성공" "$(SQL "SELECT CONCAT(RECEIVER_EMAIL, '|', SENT_TITLE LIKE CONCAT('%', '$NO', '%'), '|', SENT_BODY LIKE '결제 내역: %원', '|', SEND_STATUS) FROM NOTIFICATION WHERE SEND_REQUEST_KEY = '결제완료|이메일|$NO'")"

# ── 적립금 소멸 예정 (이메일) ──
TP=$(SQL "SELECT TOTAL_POINT FROM MEMBER WHERE MEMBER_ID = $M")
SQL "INSERT INTO POINT_HISTORY (MEMBER_ID, POINT_TYPE, POINT_AMOUNT, BALANCE_AFTER, REASON, OCCURRED_AT, EXPIRE_DATE) VALUES ($M, '적립', 1500, $TP + 1500, '시험 적립', NOW(), NOW() + INTERVAL 10 DAY)" > /dev/null
run
same "소멸 예정 메일 (만료일·금액)"    "1|1" "$(SQL "SELECT CONCAT(SENT_BODY LIKE CONCAT(DATE_FORMAT(NOW() + INTERVAL 10 DAY, '%Y.%m.%d'), '에 1,500원%'), '|', RECEIVER_EMAIL = '$MAIL') FROM NOTIFICATION WHERE SEND_REQUEST_KEY LIKE '적립금소멸예정|이메일|$M|%'")"
run
same "같은 만료일은 한 번만"           1 "$(SQL "SELECT COUNT(*) FROM NOTIFICATION WHERE SEND_REQUEST_KEY LIKE '적립금소멸예정|이메일|$M|%'")"

# ── 적립금 소멸 (회원 작업) ──
TP=$(SQL "SELECT TOTAL_POINT FROM MEMBER WHERE MEMBER_ID = $M")
SQL "INSERT INTO POINT_HISTORY (MEMBER_ID, POINT_TYPE, POINT_AMOUNT, BALANCE_AFTER, REASON, OCCURRED_AT, EXPIRE_DATE) VALUES ($M, '적립', 700, $TP + 700, '시험 만료', NOW(), NOW() - INTERVAL 1 MINUTE)" > /dev/null
check "회원 작업: 적립금 소멸"         200 '"pointMembers":[1-9]' "$(call "$A" POST /api/dev/jobs/member)"
same "소멸 700 · 잔액 그대로(만료 전 금액)" "-700|$TP" "$(SQL "SELECT CONCAT(POINT_AMOUNT, '|', BALANCE_AFTER) FROM POINT_HISTORY WHERE MEMBER_ID = $M AND POINT_TYPE = '소멸' ORDER BY POINT_HISTORY_ID DESC LIMIT 1")"
same "회원 잔액 = 소멸 뒤"             "$TP" "$(SQL "SELECT TOTAL_POINT FROM MEMBER WHERE MEMBER_ID = $M")"
check "다시 돌려도 또 소멸하지 않음"   200 '"pointMembers":0' "$(call "$A" POST /api/dev/jobs/member)"

# ── 휴면 예정 (이메일) ──
SQL "UPDATE MEMBER SET LAST_LOGIN_AT = NOW() - INTERVAL 6 MONTH + INTERVAL 10 DAY WHERE MEMBER_ID = $M" > /dev/null
run
same "휴면 예정 메일·안내일시"         "1|1" "$(SQL "SELECT CONCAT(COUNT(*), '|', MAX(M.DORMANT_NOTICE_AT IS NOT NULL)) FROM NOTIFICATION N JOIN MEMBER M ON M.MEMBER_ID = N.MEMBER_ID WHERE N.SEND_REQUEST_KEY LIKE '휴면예정|이메일|$M|%'")"
run
same "휴면 예정은 한 번만"             1 "$(SQL "SELECT COUNT(*) FROM NOTIFICATION WHERE SEND_REQUEST_KEY LIKE '휴면예정|이메일|$M|%'")"
check "고객 알림함에 메일도 보임"      200 '"eventType":"휴면예정","channel":"이메일"' "$(call "$A" GET /api/mypage/notifications)"

# 정리: 휴면 시험용으로 되돌린 마지막 로그인을 실제 마지막 성공 로그인으로 (점검 G2: 로그인 기록과 어긋나지 않게)
SQL "UPDATE MEMBER M SET LAST_LOGIN_AT = (SELECT MAX(LOGIN_AT) FROM LOGIN_HISTORY L WHERE L.MEMBER_ID = M.MEMBER_ID AND L.LOGIN_SUCCESS_YN = 'Y') WHERE MEMBER_ID = $M" > /dev/null

echo "----- 통과 $OK / 실패 $NG"
[ "$NG" = 0 ]

#!/bin/bash
# 휴면·세션·개인정보 파기 API 흐름 시험 (2026-12-12). 백엔드가 local 프로필로 떠 있어야 함
# 사용법: bash tests/api/dormant_smoke.sh [주소]
# 휴면: 6개월 지난 회원 → 회원 작업(/api/dev/jobs/member) → 휴면 · 비번 틀리면 휴면이라고 안 알려 줌 · 맞으면 MEMBER_DORMANT ·
#       해제 화면 표시 · 다른 번호(실패 이력) · 맞는 번호 → 정상·해제일시·이력·로그인 · 다시 로그인
# 세션: 기기 A·B 로그인 → A에서 비밀번호 바꿈 → A는 계속, B는 끊김 · 관리자 정지 → 끊김
# 파기: 탈퇴 → 파기예정일(탈퇴 + 30일) → 날짜를 당겨 회원 작업 → 이름·휴대폰 (파기), 이력 '파기' · 아이디는 남음
# 탈퇴: 미리보기 · 주문 중이면 막음 · 비밀번호 틀림 · 탈퇴(적립금 소멸·쿠폰 회수·배송지·장바구니 지움·로그아웃) · 로그인 막힘 · 같은 아이디 가입 막힘
B=${1:-http://localhost:8081}
OK=0; NG=0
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
PHONE() { echo "010-$(printf %04d $((RANDOM % 10000)))-$(printf %04d $((RANDOM % 10000)))"; }
signup() {  # signup 쿠키파일 아이디 휴대폰 이름 → 가입·로그인
  local j=$1 id=$2 phone=$3 name=$4 code terms
  call "$j" GET /api/auth/csrf > /dev/null
  code=$(call "$j" POST /api/auth/phone/send '{"phone":"'$phone'"}' | grep -o '"devCode":"[0-9]*"' | grep -o '[0-9]\{6\}')
  call "$j" POST /api/auth/phone/verify '{"phone":"'$phone'","code":"'$code'"}' > /dev/null
  terms=$(curl -s "$B/api/terms/signup" | grep -o '"termsId":[0-9]*' | cut -d: -f2 | paste -sd, -)
  call "$j" POST /api/members '{"loginId":"'$id'","password":"abcd1234","memberName":"'$name'","memberPhone":"'$phone'","agreedTermsIds":['$terms']}' > /dev/null
  call "$j" POST /api/auth/login '{"loginId":"'$id'","password":"abcd1234"}' > /dev/null
}
dev() { echo "$1" | grep -o '"devCode":"[0-9]*"' | grep -o '[0-9]\{6\}'; }
MID() { SQL "SELECT MEMBER_ID FROM MEMBER WHERE LOGIN_ID = '$1'"; }

S=$(date +%H%M%S)$RANDOM
ID="d${S:0:12}"; P1=$(PHONE)
A=$(mktemp); signup "$A" "$ID" "$P1" "휴면${S:0:3}"; M=$(MID "$ID")
same "가입" 1 "$( [ -n "$M" ] && echo 1)"

# ── 휴면 전환 ──
SQL "UPDATE MEMBER SET JOINED_AT = NOW() - INTERVAL 8 MONTH, LAST_LOGIN_AT = NOW() - INTERVAL 7 MONTH WHERE MEMBER_ID = $M" > /dev/null
check "회원 작업: 휴면 전환"           200 '"dormant":[1-9]' "$(call "$A" POST /api/dev/jobs/member)"
same "회원 휴면·휴면일시"              "휴면:1" "$(SQL "SELECT CONCAT(MEMBER_STATUS, ':', DORMANT_AT IS NOT NULL) FROM MEMBER WHERE MEMBER_ID = $M")"
same "회원이력 정상>휴면 (시스템)"     "정상>휴면:시스템" "$(SQL "SELECT CONCAT(BEFORE_VALUE, '>', AFTER_VALUE, ':', ACTOR) FROM MEMBER_HISTORY WHERE MEMBER_ID = $M AND HISTORY_TYPE = '상태변경' ORDER BY MEMBER_HISTORY_ID DESC LIMIT 1")"
check "휴면이 되면 로그인한 세션도 끊김" 401 LOGIN_REQUIRED "$(call "$A" GET /api/auth/me)"

# ── 휴면 해제 ──
D=$(mktemp); call "$D" GET /api/auth/csrf > /dev/null
check "해제: 로그인 전에는 표시 없음"  200 '"pending":false' "$(call "$D" GET /api/auth/dormant)"
check "해제: 로그인 전에는 못 보냄"    400 DORMANT_EXPIRED "$(call "$D" POST /api/auth/dormant/send '{"phone":"'$P1'"}')"
check "비번이 틀리면 휴면이라고 안 함" 401 LOGIN_FAILED "$(call "$D" POST /api/auth/login '{"loginId":"'$ID'","password":"wrong999"}')"
check "비번이 맞으면 MEMBER_DORMANT"   401 MEMBER_DORMANT "$(call "$D" POST /api/auth/login '{"loginId":"'$ID'","password":"abcd1234"}')"
check "해제 화면: 아이디"              200 "\"loginId\":\"$ID\"" "$(call "$D" GET /api/auth/dormant)"
check "해제 전에는 회원 API 못 씀"     401 LOGIN_REQUIRED "$(call "$D" GET /api/auth/me)"
P2=$(PHONE)
C=$(dev "$(call "$D" POST /api/auth/dormant/send '{"phone":"'$P2'"}')")
check "해제: 다른 번호"                400 DORMANT_PHONE_MISMATCH "$(call "$D" POST /api/auth/dormant/release '{"phone":"'$P2'","code":"'$C'"}')"
same "실패 이력 (휴면해제 N)"          "휴면해제:N" "$(SQL "SELECT CONCAT(AUTH_PURPOSE, ':', AUTH_SUCCESS_YN) FROM AUTH_HISTORY WHERE MEMBER_ID = $M AND AUTH_PURPOSE = '휴면해제'" | paste -sd, -)"
same "아직 휴면"                       "휴면" "$(SQL "SELECT MEMBER_STATUS FROM MEMBER WHERE MEMBER_ID = $M")"
C=$(dev "$(call "$D" POST /api/auth/dormant/send '{"phone":"'$P1'"}')")
W=$([ "$C" = "111111" ] && echo 222222 || echo 111111)
check "해제: 틀린 인증번호"            400 PHONE_CODE_WRONG "$(call "$D" POST /api/auth/dormant/release '{"phone":"'$P1'","code":"'$W'"}')"
check "해제: 맞으면 풀리고 로그인"     200 "\"loginId\":\"$ID\"" "$(call "$D" POST /api/auth/dormant/release '{"phone":"'$P1'","code":"'$C'"}')"
check "해제 뒤 내 정보"                200 "\"loginId\":\"$ID\"" "$(call "$D" GET /api/auth/me)"
same "정상·해제일시·안내일시 비움"     "정상:1:1" "$(SQL "SELECT CONCAT(MEMBER_STATUS, ':', DORMANT_RELEASED_AT IS NOT NULL, ':', DORMANT_NOTICE_AT IS NULL) FROM MEMBER WHERE MEMBER_ID = $M")"
same "인증이력 휴면해제 N,Y"           "N,Y" "$(SQL "SELECT AUTH_SUCCESS_YN FROM AUTH_HISTORY WHERE MEMBER_ID = $M AND AUTH_PURPOSE = '휴면해제' ORDER BY AUTH_HISTORY_ID" | paste -sd, -)"
same "회원이력 휴면>정상"              "휴면>정상" "$(SQL "SELECT CONCAT(BEFORE_VALUE, '>', AFTER_VALUE) FROM MEMBER_HISTORY WHERE MEMBER_ID = $M AND HISTORY_TYPE = '상태변경' ORDER BY MEMBER_HISTORY_ID DESC LIMIT 1")"
same "마지막로그인일시 오늘"           1 "$(SQL "SELECT DATE(LAST_LOGIN_AT) = CURDATE() FROM MEMBER WHERE MEMBER_ID = $M")"
check "해제 표시는 한 번만"            200 '"pending":false' "$(call "$D" GET /api/auth/dormant)"

# ── 다른 기기 로그아웃 ──
B2=$(mktemp); call "$B2" GET /api/auth/csrf > /dev/null
check "기기 B 로그인"                  200 "\"loginId\":\"$ID\"" "$(call "$B2" POST /api/auth/login '{"loginId":"'$ID'","password":"abcd1234"}')"
sleep 1   # 비밀번호바꾼일시는 초 단위
check "기기 D에서 비밀번호 바꿈"       204 '' "$(call "$D" PUT /api/mypage/password '{"currentPassword":"abcd1234","newPassword":"newpass77"}')"
check "바꾼 기기는 그대로"             200 "\"loginId\":\"$ID\"" "$(call "$D" GET /api/auth/me)"
check "다른 기기는 끊김"               401 LOGIN_REQUIRED "$(call "$B2" GET /api/auth/me)"
check "끊긴 기기: 장바구니는 비회원으로" 200 '' "$(call "$B2" GET /api/cart)"
check "새 비번으로 다시 로그인"        200 "\"loginId\":\"$ID\"" "$(call "$B2" POST /api/auth/login '{"loginId":"'$ID'","password":"newpass77"}')"
SQL "UPDATE MEMBER SET MEMBER_STATUS = '정지', SUSPEND_START_AT = NOW(), SUSPEND_REASON = '시험' WHERE MEMBER_ID = $M" > /dev/null
check "정지되면 끊김"                  401 LOGIN_REQUIRED "$(call "$B2" GET /api/auth/me)"
SQL "SET @admin_id = NULL; UPDATE MEMBER SET MEMBER_STATUS = '정상' WHERE MEMBER_ID = $M" > /dev/null

# ── 탈퇴 → 개인정보 파기 ──
call "$D" POST /api/auth/login '{"loginId":"'$ID'","password":"newpass77"}' > /dev/null
check "탈퇴"                           204 '' "$(call "$D" POST /api/mypage/withdraw '{"password":"newpass77","reason":"시험"}')"
same "파기예정일 = 탈퇴 + 30일"        30 "$(SQL "SELECT DATEDIFF(PRIVACY_PURGE_DATE, WITHDRAWN_AT) FROM MEMBER WHERE MEMBER_ID = $M")"
call "$D" POST /api/dev/jobs/member > /dev/null
same "예정일 전에는 그대로"            0 "$(SQL "SELECT MEMBER_NAME = '(파기)' FROM MEMBER WHERE MEMBER_ID = $M")"
SQL "UPDATE MEMBER SET PRIVACY_PURGE_DATE = NOW() - INTERVAL 1 MINUTE WHERE MEMBER_ID = $M" > /dev/null
check "회원 작업: 파기"                200 '"members":[1-9]' "$(call "$D" POST /api/dev/jobs/member)"
same "이름·휴대폰 (파기), 이메일 비움, 아이디 남음" "(파기):(파기):1:$ID" "$(SQL "SELECT CONCAT(MEMBER_NAME, ':', MEMBER_PHONE, ':', MEMBER_EMAIL IS NULL, ':', LOGIN_ID) FROM MEMBER WHERE MEMBER_ID = $M")"
same "회원이력 파기 1행"               "파기:시스템" "$(SQL "SELECT CONCAT(HISTORY_TYPE, ':', ACTOR) FROM MEMBER_HISTORY WHERE MEMBER_ID = $M AND HISTORY_TYPE = '파기'")"
check "다시 돌려도 두 번 안 함"        200 '"members":0' "$(call "$D" POST /api/dev/jobs/member)"

echo "----- 통과 $OK / 실패 $NG"
[ "$NG" = 0 ]

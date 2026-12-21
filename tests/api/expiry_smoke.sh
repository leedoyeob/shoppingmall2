#!/bin/bash
# 기한 정리 자동 작업 시험 (2026-12-21, ExpiryJobs). 백엔드가 local 프로필로 떠 있어야 함
# 사용법: bash tests/api/expiry_smoke.sh [주소]
# 쿠폰: 기한 지난 사용가능 쿠폰 → 만료 + 쿠폰이력 '만료'(시스템) · 기한 남은 쿠폰은 그대로
# 쿠폰 발급: 발급끝일시 지난 발급중 쿠폰 → 종료
# 정지: 정지 끝일시 지난 회원 → 정상 + 회원기록(정지→정상, 시스템, 이유 '정지 기간 끝') → 다시 로그인 됨 · 끝 없는 정지는 그대로
# 두 번 돌려도 같은 대상을 또 바꾸지 않음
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
PHONE() { echo "010-$(printf %04d $((RANDOM % 10000)))-$(printf %04d $((RANDOM % 10000)))"; }
signup() {  # signup 쿠키파일 아이디 휴대폰 이름 → 가입·로그인
  local j=$1 id=$2 phone=$3 name=$4 code terms
  call "$j" GET /api/auth/csrf > /dev/null
  code=$(call "$j" POST /api/auth/phone/send '{"phone":"'$phone'"}' | grep -o '"devCode":"[0-9]*"' | grep -o '[0-9]\{6\}')
  call "$j" POST /api/auth/phone/verify '{"phone":"'$phone'","code":"'$code'"}' > /dev/null
  terms=$(curl -s "$B/api/terms/signup" | grep -o '"termsId":[0-9]*' | cut -d: -f2 | paste -sd, -)
  call "$j" POST /api/members '{"loginId":"'$id'","password":"abcd1234","memberName":"'$name'","memberPhone":"'$phone'","agreedTermsIds":['$terms']}' > /dev/null
}
login() { call "$1" POST /api/auth/login '{"loginId":"'$2'","password":"abcd1234"}'; }
MID() { SQL "SELECT MEMBER_ID FROM MEMBER WHERE LOGIN_ID = '$1'"; }
jobs() { call "$A" POST /api/dev/jobs/expiry; }

S=$(date +%H%M%S)$RANDOM
X="e${S:0:12}"; Y="f${S:0:12}"
A=$(mktemp); signup "$A" "$X" "$(PHONE)" "기한${S:0:3}"; MX=$(MID "$X")
C=$(mktemp); signup "$C" "$Y" "$(PHONE)" "기한${S:0:3}"; MY=$(MID "$Y")
same "가입 2명" 1 "$( [ -n "$MX" ] && [ -n "$MY" ] && echo 1)"

# ── 준비 (화면으로는 못 만드는 '이미 지난' 상태라 DB로 직접)
# 쿠폰 2(옥스퍼드 셔츠, 관리자 발급): X에게 어제 끝난 쿠폰. 가입축하 쿠폰(받은 날 + 7일)은 그대로 남아야 함
SQL "INSERT INTO MEMBER_COUPON (MEMBER_ID, COUPON_ID, ISSUE_PATH, ISSUED_ADMIN_ID, HOLD_STATUS, ISSUED_AT, EXPIRES_AT)
     VALUES ($MX, 2, '관리자수동', 'admin02', '사용가능', NOW() - INTERVAL 3 DAY, NOW() - INTERVAL 1 DAY)" > /dev/null
OLD=$(SQL "SELECT MAX(MEMBER_COUPON_ID) FROM MEMBER_COUPON WHERE MEMBER_ID = $MX AND COUPON_ID = 2")
JOIN=$(SQL "SELECT MEMBER_COUPON_ID FROM MEMBER_COUPON WHERE MEMBER_ID = $MX AND COUPON_ID = 1")
same "준비: 지난 쿠폰 · 가입축하 쿠폰" "사용가능|사용가능" "$(SQL "SELECT CONCAT((SELECT HOLD_STATUS FROM MEMBER_COUPON WHERE MEMBER_COUPON_ID = $OLD), '|', (SELECT HOLD_STATUS FROM MEMBER_COUPON WHERE MEMBER_COUPON_ID = $JOIN))")"
# 발급 기간이 어제 끝난 쿠폰
SQL "INSERT INTO COUPON (COUPON_NAME, COUPON_STATUS, AUTO_ISSUE_YN, MANUAL_ISSUE_YN, PER_MEMBER_LIMIT, ISSUE_START_AT, ISSUE_END_AT, TARGET_TYPE, STACKABLE_YN,
       DISCOUNT_TYPE, DISCOUNT_VALUE, MIN_ORDER_AMOUNT, VALIDITY_TYPE, VALID_DAYS_AFTER_ISSUE)
     VALUES ('기한시험 $S', '발급중', 'N', 'Y', 1, NOW() - INTERVAL 10 DAY, NOW() - INTERVAL 1 DAY, '전체', 'Y', '정액', 1000, 0, '발급후일수', 7)" > /dev/null
CP=$(SQL "SELECT COUPON_ID FROM COUPON WHERE COUPON_NAME = '기한시험 $S'")
# X: 1분 전에 끝난 정지 · Y: 끝 없는 정지
SQL "UPDATE MEMBER SET MEMBER_STATUS = '정지', SUSPEND_START_AT = NOW() - INTERVAL 7 DAY, SUSPEND_END_AT = NOW() - INTERVAL 1 MINUTE, SUSPEND_REASON = '시험' WHERE MEMBER_ID = $MX" > /dev/null
SQL "UPDATE MEMBER SET MEMBER_STATUS = '정지', SUSPEND_START_AT = NOW(), SUSPEND_REASON = '시험 (끝 없음)' WHERE MEMBER_ID = $MY" > /dev/null
check "정지 중에는 로그인 막힘" 401 'MEMBER_SUSPENDED' "$(login "$A" "$X")"

# ── 자동 작업 한 번
check "기한 정리 실행" 200 '"coupons":[1-9]' "$(jobs)"
same "지난 쿠폰 → 만료" "만료" "$(SQL "SELECT HOLD_STATUS FROM MEMBER_COUPON WHERE MEMBER_COUPON_ID = $OLD")"
same "쿠폰이력: 만료 · 사용가능→만료 · 시스템" "만료|사용가능|만료|시스템" "$(SQL "SELECT CONCAT(HISTORY_TYPE, '|', BEFORE_STATUS, '|', AFTER_STATUS, '|', ACTOR_TYPE) FROM COUPON_HISTORY WHERE MEMBER_COUPON_ID = $OLD ORDER BY COUPON_HISTORY_ID DESC LIMIT 1")"
same "가입축하 쿠폰은 그대로" "사용가능" "$(SQL "SELECT HOLD_STATUS FROM MEMBER_COUPON WHERE MEMBER_COUPON_ID = $JOIN")"
same "발급 기간 끝난 쿠폰 → 종료" "종료" "$(SQL "SELECT COUPON_STATUS FROM COUPON WHERE COUPON_ID = $CP")"
same "정지 끝난 회원 → 정상, 정지 칸 비움" "정상|0" "$(SQL "SELECT CONCAT(MEMBER_STATUS, '|', (SUSPEND_END_AT IS NOT NULL) + (SUSPEND_REASON IS NOT NULL)) FROM MEMBER WHERE MEMBER_ID = $MX")"
same "회원기록: 정지→정상 · 시스템 · 이유" "상태변경|정지|정상|시스템|1" "$(SQL "SELECT CONCAT(HISTORY_TYPE, '|', BEFORE_VALUE, '|', AFTER_VALUE, '|', ACTOR, '|', REASON LIKE '정지 기간 끝 (%') FROM MEMBER_HISTORY WHERE MEMBER_ID = $MX ORDER BY MEMBER_HISTORY_ID DESC LIMIT 1")"
same "끝 없는 정지는 그대로" "정지" "$(SQL "SELECT MEMBER_STATUS FROM MEMBER WHERE MEMBER_ID = $MY")"
check "풀린 회원은 다시 로그인" 200 '' "$(login "$A" "$X")"

# ── 두 번째: 같은 대상은 다시 안 바꿈
jobs > /dev/null
same "쿠폰이력 만료는 1줄" "1" "$(SQL "SELECT COUNT(*) FROM COUPON_HISTORY WHERE MEMBER_COUPON_ID = $OLD AND HISTORY_TYPE = '만료'")"
same "회원기록 정지→정상은 1줄" "1" "$(SQL "SELECT COUNT(*) FROM MEMBER_HISTORY WHERE MEMBER_ID = $MX AND BEFORE_VALUE = '정지' AND AFTER_VALUE = '정상'")"

# 정리: Y 정지 풂 (다른 시험에 영향 없게)
SQL "UPDATE MEMBER SET MEMBER_STATUS = '정상', SUSPEND_START_AT = NULL, SUSPEND_REASON = NULL WHERE MEMBER_ID = $MY" > /dev/null
rm -f "$A" "$A.body" "$C" "$C.body"
echo "----- 통과 $OK / 실패 $NG"
[ "$NG" = 0 ]

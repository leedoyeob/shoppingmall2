#!/bin/bash
# 관리자 2차 인증 · 계정·권한·작업 기록 · 운영 설정(회원 등급·약관·배송비) · 자동 작업 시험 (2026-12-17)
# 백엔드가 local 프로필로 떠 있어야 함 (응답에 지금 인증번호 devCode)
# 사용법: bash tests/api/admin_account_smoke.sh [주소]
B=${1:-http://localhost:8081}
. "$(dirname "$0")/admin_login.sh"
OK=0; NG=0
SQL_CS=1; . "$(dirname "$0")/sql_helper.sh"   # SQL "…" (정렬 as_cs, 출력 잃어버림 다시 조회)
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
same() { if [ "$2" = "$3" ]; then OK=$((OK+1)); echo "OK  $1 ($3)"; else NG=$((NG+1)); echo "NG  $1: 기대 [$2] 실제 [$3]"; fi; }
val() { echo "$1" | sed '$d' | grep -o "\"$2\":[^,}]*" | head -1 | cut -d: -f2- | tr -d '"'; }
fresh() { local j; j=$(mktemp); call "$j" GET /api/auth/csrf > /dev/null; echo "$j"; }
code_of() { echo "$1" | sed '$d' | grep -o '"devCode":"[0-9]*"' | cut -d'"' -f4; }

S=$(date +%H%M%S)
NEW="qa$S"           # 이번에 만드는 관리자
J1=$(fresh); J2=$(fresh)
alogin "$J1" '{"adminId":"admin01","password":"admin1234!"}' > /dev/null   # 관리자 메뉴 권한 없음
alogin "$J2" '{"adminId":"admin02","password":"admin1234!"}' > /dev/null   # 전부 처리

echo "── 2차 인증"
J=$(fresh)
R=$(call "$J" POST /api/admin/auth/login '{"adminId":"admin02","password":"admin1234!"}')
check "비밀번호 맞음 → 인증번호 단계" 200 '"step":"OTP"' "$R"
check "인증번호 전에는 관리자 API 막힘" 401 '' "$(call "$J" GET /api/admin/admins)"
check "인증번호 틀림 → 실패 횟수" 401 'ADMIN_LOGIN_FAILED\|인증 앱' "$(call "$J" POST /api/admin/auth/otp '{"code":"000000"}')"
same "틀린 인증번호도 실패 횟수에 셈" 1 "$(SQL "SELECT LOGIN_FAIL_COUNT FROM ADMIN WHERE ADMIN_ID = 'admin02'")"
check "맞는 인증번호 → 로그인" 200 '"step":"DONE"' "$(call "$J" POST /api/admin/auth/otp "{\"code\":\"$(code_of "$R")\"}")"
same "성공하면 실패 횟수 0" 0 "$(SQL "SELECT LOGIN_FAIL_COUNT FROM ADMIN WHERE ADMIN_ID = 'admin02'")"
check "로그인 없이 인증번호만 보내면 처음부터" 401 'ADMIN_LOGIN_EXPIRED' "$(call "$(fresh)" POST /api/admin/auth/otp '{"code":"123456"}')"
same "인증 앱 키는 암호문으로 저장 (평문 Base32 아님)" 0 "$(SQL "SELECT COUNT(*) FROM ADMIN WHERE OTP_SECRET_ENC REGEXP '^[A-Z2-7]{32}\$'")"
same "2차 인증 등록이 작업 기록에" 1 "$(SQL "SELECT COUNT(*) > 0 FROM ADMIN_LOG WHERE ADMIN_ID = 'admin02' AND LOG_TYPE = '수정' AND TARGET_TYPE = '2차인증'")"

echo "── 계정 만들기·권한"
check "관리자 권한 없으면 계정 목록 못 봄" 403 '' "$(call "$J1" GET /api/admin/admins)"
check "계정 목록" 200 '"adminId":"admin01"' "$(call "$J2" GET /api/admin/admins)"
check "아이디 형식 틀림" 400 'ADMIN_ID_FORMAT' "$(call "$J2" POST /api/admin/admins '{"adminId":"Q!","name":"시험","password":"Temp-pass-1234","menus":{}}')"
check "약한 임시 비밀번호" 400 '' "$(call "$J2" POST /api/admin/admins "{\"adminId\":\"$NEW\",\"name\":\"시험\",\"password\":\"abc\",\"menus\":{}}")"
check "흔한 임시 비밀번호 (기호만 붙임)" 400 'PASSWORD_COMMON' "$(call "$J2" POST /api/admin/admins "{\"adminId\":\"$NEW\",\"name\":\"시험\",\"password\":\"Password123!\",\"menus\":{}}")"
check "계정 만들기 (주문 조회)" 201 "\"adminId\":\"$NEW\"" "$(call "$J2" POST /api/admin/admins "{\"adminId\":\"$NEW\",\"name\":\"시험관리자\",\"phone\":\"010-0000-1234\",\"password\":\"Temp-pass-1234\",\"menus\":{\"주문\":\"조회\"}}")"
check "같은 아이디 다시" 400 'ADMIN_ID_TAKEN' "$(call "$J2" POST /api/admin/admins "{\"adminId\":\"$NEW\",\"name\":\"시험\",\"password\":\"Temp-pass-1234\",\"menus\":{}}")"
same "새 계정은 임시 비밀번호·인증 앱 없음" "Y|0" "$(SQL "SELECT CONCAT(PASSWORD_TEMP_YN, '|', OTP_SECRET_ENC IS NOT NULL) FROM ADMIN WHERE ADMIN_ID = '$NEW'")"
same "권한 부여가 기록에 (DB 트리거)" 1 "$(SQL "SELECT COUNT(*) FROM ADMIN_LOG WHERE TARGET_ADMIN_ID = '$NEW' AND LOG_TYPE = '권한부여'")"

# 낯선 곳 로그인 시험 준비: 이 계정이 10일 전 다른 곳(203.0.113.7)에서 로그인한 적 있는 것처럼 (시험 서버는 늘 내 PC 주소라)
SQL "INSERT INTO ADMIN_LOG (ADMIN_LOG_ID, ADMIN_ID, LOG_TYPE, ACCESS_IP, OCCURRED_AT, CREATED_BY) VALUES (NEXTVAL('SEQ_ADMIN_LOG'), '$NEW', '로그인', '203.0.113.7', NOW() - INTERVAL 10 DAY, 'TEST')" > /dev/null
echo "── 새 계정 첫 로그인: 인증 앱 등록 → 비밀번호 바꾸기"
JN=$(fresh)
R=$(call "$JN" POST /api/admin/auth/login "{\"adminId\":\"$NEW\",\"password\":\"Temp-pass-1234\"}")
check "첫 로그인 → 인증 앱 등록 단계 (QR 주소)" 200 'otpauth://totp/' "$R"
R=$(call "$JN" POST /api/admin/auth/otp "{\"code\":\"$(code_of "$R")\"}")
check "등록하면 → 임시 비밀번호 바꾸기 단계" 200 '"step":"PASSWORD"' "$R"
check "바꾸기 전에는 관리자 API 막힘" 401 '' "$(call "$JN" GET "/api/admin/orders?view=%EC%A0%84%EC%B2%B4")"
check "임시와 같은 비밀번호는 안 됨" 400 '' "$(call "$JN" POST /api/admin/auth/password '{"password":"Temp-pass-1234"}')"
check "새 비밀번호 → 로그인 끝" 200 '"step":"DONE"' "$(call "$JN" POST /api/admin/auth/password '{"password":"New-pass-5678!"}')"
check "주문 조회 됨" 200 '"rows"' "$(call "$JN" GET "/api/admin/orders?view=%EC%A0%84%EC%B2%B4")"
check "권한 없는 메뉴(상품) 막힘" 403 '' "$(call "$JN" GET /api/admin/products)"
same "등록·변경 뒤 임시 비밀번호 아님·인증 앱 있음" "N|1" "$(SQL "SELECT CONCAT(PASSWORD_TEMP_YN, '|', OTP_ENABLED_AT IS NOT NULL) FROM ADMIN WHERE ADMIN_ID = '$NEW'")"

echo "── 낯선 곳 로그인 (2026-12-22)"
same "90일 동안 안 쓰던 곳에서 로그인 → 작업 기록에 낯선IP" 1 "$(SQL "SELECT COUNT(*) FROM ADMIN_LOG WHERE ADMIN_ID = '$NEW' AND LOG_TYPE = '로그인' AND TARGET_TYPE = '로그인위치' AND TARGET_KEY = '낯선IP'")"
check "본인: 내 낯선 곳 로그인 목록" 200 "\"adminId\":\"$NEW\"" "$(call "$JN" GET /api/admin/auth/new-place-logins)"
check "관리자 권한 있는 사람(admin02) 대시보드 경보" 200 '"alertType":"관리자낯선곳로그인"' "$(call "$J2" GET /api/admin/stats/overview)"
R=$(call "$J1" GET /api/admin/stats/overview)
same "관리자 권한 없는 사람(admin01)에게는 경보 없음" 0 "$(printf '%s' "$R" | grep -c '관리자낯선곳로그인')"
check "작업 기록에서 낯선IP로 찾기" 200 "\"adminId\":\"$NEW\"" "$(call "$J2" GET "/api/admin/logs?type=%EB%A1%9C%EA%B7%B8%EC%9D%B8&q=%EB%82%AF%EC%84%A0IP")"
same "admin02 본인 목록에 $NEW 없음" 0 "$(call "$J2" GET /api/admin/auth/new-place-logins | grep -c "$NEW")"

echo "── 낯선 곳 로그인 문자 (2026-12-23)"
AN() { SQL "SELECT $1 FROM NOTIFICATION WHERE RECEIVER_ADMIN_ID = '$NEW'"; }
call "$J2" POST /api/dev/jobs/notify > /dev/null
same "본인 휴대폰으로 문자 1건" "1|010-0000-1234|ADMIN_NEW_PLACE_SMS" "$(AN "CONCAT(COUNT(*), '|', MAX(RECEIVER_PHONE), '|', MAX(TEMPLATE_CODE))")"
same "문구: 처음 보는 곳·할 일, 채울 자리 안 남음" 1 "$(AN "SUM(SENT_BODY LIKE '%처음 보는 곳(%잠금을 요청%' AND SENT_BODY NOT LIKE '%#{%')")"
call "$J2" POST /api/dev/jobs/notify > /dev/null
same "작업이 또 돌아도 한 번만" 1 "$(AN "COUNT(*)")"
same "휴대폰 없는 관리자에게는 만들지 않음" 0 "$(SQL "SELECT COUNT(*) FROM NOTIFICATION N JOIN ADMIN A ON A.ADMIN_ID = N.RECEIVER_ADMIN_ID WHERE A.ADMIN_PHONE IS NULL")"
check "알림 화면: 받는 관리자로 찾기" 200 "\"receiverAdminId\":\"$NEW\"" "$(call "$J2" GET "/api/admin/notifications?q=$NEW")"

echo "── 권한·상태 바꾸면 로그인돼 있던 세션에 바로 반영"
check "권한 바꾸기 이유 없음" 400 'REASON' "$(call "$J2" PUT /api/admin/admins/$NEW/menus '{"menus":{"주문":"조회","상품":"조회"}}')"
check "권한 바꾸기 (상품 조회 추가)" 204 '' "$(call "$J2" PUT /api/admin/admins/$NEW/menus '{"menus":{"주문":"조회","상품":"조회"},"reason":"상품 문의 담당"}')"
check "다시 로그인 안 해도 상품 조회 됨" 200 '' "$(call "$JN" GET /api/admin/products)"
check "자기 권한은 못 바꿈" 400 'ADMIN_SELF' "$(call "$J2" PUT /api/admin/admins/admin02/menus '{"menus":{},"reason":"x"}')"
check "마지막 관리자 처리 권한은 못 뺌 (admin02만 관리자 처리)" 400 'ADMIN_LAST_MANAGER\|ADMIN_SELF' "$(call "$J2" POST /api/admin/admins/admin02/status '{"status":"휴직","reason":"x"}')"
check "휴직 처리 (이유)" 204 '' "$(call "$J2" POST /api/admin/admins/$NEW/status '{"status":"휴직","reason":"육아휴직"}')"
check "휴직하면 로그인돼 있던 세션도 끊김" 401 '' "$(call "$JN" GET "/api/admin/orders?view=%EC%A0%84%EC%B2%B4")"
check "다시 재직" 204 '' "$(call "$J2" POST /api/admin/admins/$NEW/status '{"status":"재직","reason":"복직"}')"

echo "── 복구 코드 (2026-12-23, 보안 기준서 3.5)"
JR=$(fresh); R=$(call "$JR" POST /api/admin/auth/login "{\"adminId\":\"$NEW\",\"password\":\"New-pass-5678!\"}")
call "$JR" POST /api/admin/auth/otp "{\"code\":\"$(code_of "$R")\"}" > /dev/null
check "만들기 전: 없음" 200 '"createdAt":null' "$(call "$JR" GET /api/admin/auth/recovery-code)"
check "다시 인증해야 만들 수 있음" 403 'STEP_UP_REQUIRED' "$(call "$JR" POST /api/admin/auth/recovery-code)"
stepup "$JR" > /dev/null
R=$(call "$JR" POST /api/admin/auth/recovery-code); RC1=$(val "$R" code)
check "복구 코드 만들기 (5글자 네 묶음)" 200 '"code":"[A-Z2-7]\{5\}-[A-Z2-7]\{5\}-[A-Z2-7]\{5\}-[A-Z2-7]\{5\}"' "$R"
RC2=$(val "$(call "$JR" POST /api/admin/auth/recovery-code)" code)
same "DB에는 해시만 (SHA-256)" "1|0" "$(SQL "SELECT CONCAT(RECOVERY_CODE_HASH REGEXP '^[0-9a-f]{64}\$', '|', RECOVERY_CODE_HASH LIKE '%$RC2%') FROM ADMIN WHERE ADMIN_ID = '$NEW'")"
JC=$(fresh)
check "비밀번호 단계를 안 거치면 못 씀" 401 'ADMIN_LOGIN_EXPIRED' "$(call "$JC" POST /api/admin/auth/recovery "{\"code\":\"$RC2\"}")"
call "$JC" POST /api/admin/auth/login "{\"adminId\":\"$NEW\",\"password\":\"New-pass-5678!\"}" > /dev/null
check "새로 만들면 예전 코드는 안 됨 (실패 횟수에 셈)" 401 '1/5' "$(call "$JC" POST /api/admin/auth/recovery "{\"code\":\"$RC1\"}")"
R=$(call "$JC" POST /api/admin/auth/recovery "{\"code\":\"$(echo "$RC2" | tr 'A-Z' 'a-z' | tr -d -)\"}")
check "맞는 코드 (소문자·줄표 없이도) → 새 인증 앱 등록" 200 '"step":"OTP_SETUP".*otpauth://totp/' "$R"
check "등록 전에는 아직 로그인 아님" 401 '' "$(call "$JC" GET "/api/admin/orders?view=%EC%A0%84%EC%B2%B4")"
check "예전 세션은 끊김" 401 '' "$(call "$JR" GET "/api/admin/orders?view=%EC%A0%84%EC%B2%B4")"
check "새 인증 앱 번호 → 로그인" 200 '"step":"DONE"' "$(call "$JC" POST /api/admin/auth/otp "{\"code\":\"$(code_of "$R")\"}")"
same "쓴 코드는 지워짐" 1 "$(SQL "SELECT RECOVERY_CODE_HASH IS NULL AND RECOVERY_CODE_AT IS NULL FROM ADMIN WHERE ADMIN_ID = '$NEW'")"
same "작업 기록에 남음" 1 "$(SQL "SELECT COUNT(*) FROM ADMIN_LOG WHERE ADMIN_ID = '$NEW' AND TARGET_TYPE = '2차인증' AND NEW_VALUE = '복구 코드로 초기화'")"
JD=$(fresh); call "$JD" POST /api/admin/auth/login "{\"adminId\":\"$NEW\",\"password\":\"New-pass-5678!\"}" > /dev/null
check "같은 코드 두 번은 안 됨" 401 '복구 코드가 맞지' "$(call "$JD" POST /api/admin/auth/recovery "{\"code\":\"$RC2\"}")"

echo "── 비밀번호·인증 앱 초기화"
check "인증 앱 초기화 (이유)" 204 '' "$(call "$J2" POST /api/admin/admins/$NEW/reset-otp '{"reason":"휴대폰 분실"}')"
JN=$(fresh)
check "초기화 뒤 로그인 → 다시 등록 단계" 200 '"step":"OTP_SETUP"' "$(call "$JN" POST /api/admin/auth/login "{\"adminId\":\"$NEW\",\"password\":\"New-pass-5678!\"}")"
check "비밀번호 초기화 (임시)" 204 '' "$(call "$J2" POST /api/admin/admins/$NEW/reset-password '{"password":"Reset-pass-9999","reason":"분실"}')"
same "초기화하면 임시 비밀번호" Y "$(SQL "SELECT PASSWORD_TEMP_YN FROM ADMIN WHERE ADMIN_ID = '$NEW'")"

echo "── 내 비밀번호"
JX=$(fresh); alogin "$JX" "{\"adminId\":\"$NEW\",\"password\":\"Reset-pass-9999\"}" > /dev/null
check "임시 비밀번호로는 단계가 남아 로그인 안 끝남" 401 '' "$(call "$JX" GET /api/admin/auth/me)"

echo "── 퇴사"
check "퇴사 (이유)" 204 '' "$(call "$J2" POST /api/admin/admins/$NEW/status '{"status":"퇴사","reason":"시험 끝"}')"
same "퇴사하면 권한 0·퇴사일시" "0|1" "$(SQL "SELECT CONCAT((SELECT COUNT(*) FROM ADMIN_MENU WHERE ADMIN_ID = '$NEW'), '|', RETIRED_AT IS NOT NULL) FROM ADMIN WHERE ADMIN_ID = '$NEW'")"
check "퇴사는 되돌릴 수 없음" 400 'ADMIN_RETIRED' "$(call "$J2" POST /api/admin/admins/$NEW/status '{"status":"재직","reason":"x"}')"
check "퇴사 계정 로그인 안 됨" 401 '' "$(call "$(fresh)" POST /api/admin/auth/login "{\"adminId\":\"$NEW\",\"password\":\"Reset-pass-9999\"}")"

echo "── 위험 작업 전 다시 인증 (step-up, 2026-12-22)"
J3=$(fresh); NO_STEPUP=1 alogin "$J3" '{"adminId":"admin02","password":"admin1234!"}' > /dev/null
check "다시 인증 전: 권한 바꾸기 막힘" 403 'STEP_UP_REQUIRED' "$(call "$J3" PUT /api/admin/admins/admin02/menus '{"menus":{},"reason":"x"}')"
check "다시 인증 전: 적립금 주기 막힘" 403 'STEP_UP_REQUIRED' "$(call "$J3" POST /api/admin/members/1/points '{"amount":1,"reason":"x"}')"
check "다시 인증 전: 위험하지 않은 조회는 됨" 200 '"adminId":"admin02"' "$(call "$J3" GET /api/admin/admins)"
check "지금 상태: 아직 안 함" 200 '"until":null' "$(call "$J3" GET /api/admin/auth/step-up)"
check "틀린 6자리 → 400 (횟수)" 400 'ADMIN_LOGIN_FAILED' "$(call "$J3" POST /api/admin/auth/step-up '{"code":"000000"}')"
same "틀린 다시 인증도 실패 횟수에" 1 "$(SQL "SELECT LOGIN_FAIL_COUNT FROM ADMIN WHERE ADMIN_ID = 'admin02'")"
check "맞는 6자리 → 통과 시각" 200 '"until":"' "$(stepup "$J3")"
same "맞으면 실패 횟수 0" 0 "$(SQL "SELECT LOGIN_FAIL_COUNT FROM ADMIN WHERE ADMIN_ID = 'admin02'")"
same "다시 인증이 작업 기록에" 1 "$(SQL "SELECT COUNT(*) > 0 FROM ADMIN_LOG WHERE ADMIN_ID = 'admin02' AND TARGET_TYPE = '재인증'")"
check "다시 인증 뒤: 막힘 풀림 (자기 권한이라 규칙에서 막힘)" 400 'ADMIN_SELF' "$(call "$J3" PUT /api/admin/admins/admin02/menus '{"menus":{},"reason":"x"}')"
J4=$(fresh); NO_STEPUP=1 alogin "$J4" '{"adminId":"admin02","password":"admin1234!"}' > /dev/null
check "다른 세션은 따로 다시 인증해야 함" 403 'STEP_UP_REQUIRED' "$(call "$J4" PUT /api/admin/admins/admin02/menus '{"menus":{},"reason":"x"}')"
check "로그인 안 한 사람은 다시 인증 못 함" 401 '' "$(call "$(fresh)" POST /api/admin/auth/step-up '{"code":"123456"}')"

echo "── 작업 기록"
check "작업 기록 (대상 관리자로 찾기)" 200 '"logType":"상태변경"' "$(call "$J2" GET "/api/admin/logs?targetAdminId=$NEW")"
check "작업 기록 권한 없음" 403 '' "$(call "$J1" GET /api/admin/logs)"
check "날짜 거꾸로" 400 'DATE_RANGE' "$(call "$J2" GET "/api/admin/logs?from=2026-12-10&to=2026-12-01")"
same "작업 기록 본 것도 기록에" 1 "$(SQL "SELECT COUNT(*) > 0 FROM ADMIN_LOG WHERE ADMIN_ID = 'admin02' AND LOG_TYPE = '조회' AND MENU = '관리자'")"

echo "── 회원 등급"
G=/api/admin/settings/grades
check "등급 목록" 200 '"changeCount"' "$(call "$J2" GET $G)"
GOLD=$(SQL "SELECT GRADE_ID FROM MEMBER_GRADE WHERE GRADE_NAME = '골드'")
BRZ=$(SQL "SELECT GRADE_ID FROM MEMBER_GRADE WHERE GRADE_NAME = '브론즈'")
check "가장 낮은 등급 기준이 0원이 아니면 안 됨" 400 'GRADE_BASE' "$(call "$J2" PUT $G/$BRZ '{"gradeName":"브론즈","gradeStatus":"사용","gradeLevel":1,"evalMonths":12,"upgradeAmount":1000,"pointRate":1,"discountRate":0,"freeShippingYn":"N"}')"
check "위 등급 기준이 아래보다 작으면 안 됨" 400 'GRADE_ORDER' "$(call "$J2" POST $G '{"gradeName":"다이아","gradeStatus":"사용","gradeLevel":9,"evalMonths":12,"upgradeAmount":100,"pointRate":3,"discountRate":5,"freeShippingYn":"Y"}')"
check "순서 겹침" 400 'GRADE_LEVEL_TAKEN' "$(call "$J2" POST $G '{"gradeName":"다이아","gradeStatus":"사용","gradeLevel":3,"evalMonths":12,"upgradeAmount":9000000,"pointRate":3,"discountRate":5,"freeShippingYn":"Y"}')"
check "회원 권한 조회만이면 못 고침" 403 '' "$(call "$J1" GET $G)"
GOLD_ROW=$(SQL "SELECT CONCAT('{\"gradeName\":\"골드\",\"gradeStatus\":\"', GRADE_STATUS, '\",\"gradeLevel\":', GRADE_LEVEL, ',\"evalMonths\":', EVAL_MONTHS, ',\"upgradeAmount\":', UPGRADE_AMOUNT, ',\"pointRate\":', POINT_RATE, ',\"discountRate\":', DISCOUNT_RATE, ',\"freeShippingYn\":\"', FREE_SHIPPING_YN, '\"}') FROM MEMBER_GRADE WHERE GRADE_ID = $GOLD")   # 시험 뒤 되돌릴 원래 값
check "골드 할인율 고치기" 204 '' "$(call "$J2" PUT $G/$GOLD "$(echo "$GOLD_ROW" | sed 's/"discountRate":[0-9.]*/"discountRate":7/')")"
same "할인율이 바뀜" 7.00 "$(SQL "SELECT DISCOUNT_RATE FROM MEMBER_GRADE WHERE GRADE_ID = $GOLD")"
check "골드 원래 값으로 되돌림" 204 '' "$(call "$J2" PUT $G/$GOLD "$GOLD_ROW")"
same "등급 수정이 작업 기록에" 1 "$(SQL "SELECT COUNT(*) > 0 FROM ADMIN_LOG WHERE TARGET_TYPE = '회원등급' AND LOG_TYPE = '수정'")"
BEFORE=$(SQL "SELECT COUNT(*) FROM V_MEMBER_GRADE_BASIS WHERE CHANGE_NEEDED_YN = 'Y'")
R=$(call "$J2" POST $G/apply)
check "지금 다시 계산" 200 '"changed"' "$R"
same "바꿔야 할 회원 수만큼 바뀜" "$BEFORE" "$(val "$R" changed)"
same "다시 계산 뒤 바꿔야 할 회원 0 (점검 M4)" 0 "$(SQL "SELECT COUNT(*) FROM V_MEMBER_GRADE_BASIS WHERE CHANGE_NEEDED_YN = 'Y'")"
same "바뀐 회원마다 회원기록(등급변경)" 1 "$(SQL "SELECT COUNT(*) >= $BEFORE FROM MEMBER_HISTORY WHERE HISTORY_TYPE = '등급변경' AND ACTOR = '시스템'")"
check "고객 등급 안내 (로그인 없이)" 200 '"gradeName":"골드"' "$(call "$(fresh)" GET /api/grades)"

echo "── 약관"
T=/api/admin/settings/terms
check "약관 목록" 200 '"termsType":"이용약관"' "$(call "$J2" GET $T)"
check "너무 짧은 내용" 400 'TERMS_CONTENT' "$(call "$J2" POST $T '{"termsType":"이용약관","content":"짧음"}')"
R=$(call "$J2" POST $T "{\"termsType\":\"이용약관\",\"content\":\"제1조 (목적) 이 약관은 시험용 새 버전입니다 $S. 제2조 (정의) 시험.\"}")
check "새 버전 (작성중)" 201 '"termsId"' "$R"; TID=$(val "$R" termsId)
check "작성중이 있으면 하나 더 못 만듦" 400 'TERMS_OPEN' "$(call "$J2" POST $T '{"termsType":"이용약관","content":"제1조 하나 더 만드는 시험입니다. 제2조 시험."}')"
check "고객에게는 아직 안 보임" 200 '' "$(call "$(fresh)" GET /api/terms/%EC%9D%B4%EC%9A%A9%EC%95%BD%EA%B4%80)"
same "작성중은 고객 화면에 없음" 0 "$(call "$(fresh)" GET /api/terms/%EC%9D%B4%EC%9A%A9%EC%95%BD%EA%B4%80 | grep -c "$S")"
TOMORROW=$(date -d tomorrow +%F 2>/dev/null || date -v+1d +%F)
check "내일 시행 예약" 200 '"status":"시행예정"' "$(call "$J2" POST $T/$TID/publish "{\"effectiveDate\":\"$TOMORROW\"}")"
check "시행예정은 고칠 수 없음" 400 'TERMS_LOCKED' "$(call "$J2" PUT $T/$TID '{"content":"제1조 고치기 시험입니다. 제2조 시험 내용."}')"
check "고객 화면에 시행 예정 안내" 200 '"upcoming":{' "$(call "$(fresh)" GET /api/terms/%EC%9D%B4%EC%9A%A9%EC%95%BD%EA%B4%80)"
SQL "UPDATE TERMS SET EFFECTIVE_DATE = NOW() - INTERVAL 1 MINUTE WHERE TERMS_ID = $TID" > /dev/null   # 시행일이 된 것으로
R=$(call "$J2" POST /api/dev/jobs/settings)
check "자동 작업: 시행일 된 약관 시행" 200 '"terms":1' "$R"
same "새 버전 시행중, 이용약관 시행중은 하나" "시행중|1" "$(SQL "SELECT CONCAT((SELECT TERMS_STATUS FROM TERMS WHERE TERMS_ID = $TID), '|', (SELECT COUNT(*) FROM TERMS WHERE TERMS_TYPE = '이용약관' AND TERMS_STATUS = '시행중'))")"
check "가입 화면 약관도 새 버전" 200 "$S" "$(call "$(fresh)" GET /api/terms/signup)"
check "시행된 약관은 못 지움" 400 'TERMS_STATE' "$(call "$J2" DELETE $T/$TID)"
check "없는 약관 종류" 404 '' "$(call "$(fresh)" GET /api/terms/xyz)"

echo "── 배송비 정책"
P=/api/admin/settings/shipping
check "배송 정책 보기" 200 '"base":{' "$(call "$J2" GET $P)"
OLD=$(SQL "SELECT FN_BASE_FEE()" 2>/dev/null)
BASE='"returnZipcode":"06234","returnAddress":"서울 강남구 테헤란로 1 물류센터","returnReceiver":"포트폴리오 반품","returnPhone":"1588-0000","shippingGuide":"평일 오후 2시 전 결제 시 당일 출고","returnGuide":"받은 날부터 7일 안에 신청"'
check "배송비 음수 막힘" 400 'FEE' "$(call "$J2" POST $P/base "{\"baseFee\":-1,\"freeThreshold\":50000,\"returnFee\":3000,\"exchangeFee\":6000,$BASE}")"
check "반품지 우편번호 형식" 400 'ZIPCODE' "$(call "$J2" POST $P/base "{\"baseFee\":3000,\"freeThreshold\":50000,\"returnFee\":3000,\"exchangeFee\":6000,$BASE,\"returnZipcode\":\"12\"}")"
FUT=$(date -d '+3 days' +%FT10:00:00 2>/dev/null || date -v+3d +%FT10:00:00)
R=$(call "$J2" POST $P/base "{\"baseFee\":3500,\"freeThreshold\":60000,\"returnFee\":3500,\"exchangeFee\":7000,$BASE,\"appliedAt\":\"$FUT\"}")
check "3일 뒤 예약" 201 '"shippingPolicyId"' "$R"; SID=$(val "$R" shippingPolicyId)
check "예약은 지금 정책에 안 들어감" 200 '"baseFee":3000' "$(call "$(fresh)" GET /api/shipping-policy)"
check "예약 지우기" 204 '' "$(call "$J2" DELETE $P/$SID)"
R=$(call "$J2" POST $P/base "{\"baseFee\":3000,\"freeThreshold\":50000,\"returnFee\":3000,\"exchangeFee\":6000,$BASE}")
check "바로 적용 (같은 값으로 새 행)" 201 '"shippingPolicyId"' "$R"; NOW_ID=$(val "$R" shippingPolicyId)
check "시작한 정책은 못 지움" 400 'POLICY_STARTED' "$(call "$J2" DELETE $P/$NOW_ID)"
same "바로 적용한 정책이 지금 기본" "$NOW_ID" "$(SQL "SELECT SHIPPING_POLICY_ID FROM SHIPPING_POLICY WHERE POLICY_TYPE = '기본' AND APPLIED_AT <= NOW() ORDER BY APPLIED_AT DESC, SHIPPING_POLICY_ID DESC LIMIT 1")"
check "구간 겹침 막힘" 400 'AREA_OVERLAP' "$(call "$J2" POST $P/areas '{"policyType":"도서산간","zipcodeFrom":"63000","zipcodeTo":"63001","areaName":"겹침 시험","extraFee":3000,"extraReturnFee":3000}')"
check "새 구간 (울릉 시험)" 201 '"shippingPolicyId"' "$(call "$J2" POST $P/areas '{"policyType":"도서산간","zipcodeFrom":"40299","zipcodeTo":"40299","areaName":"시험 섬","extraFee":5000,"extraReturnFee":5000}')"
check "우편번호로 추가 배송비 (로그인 없이)" 200 '"extraFee":5000' "$(call "$(fresh)" GET "/api/shipping-policy/fee?zipcode=40299")"
same "DB 함수 FN_REMOTE_FEE도 같은 값" 5000 "$(SQL "SELECT CAST(FN_REMOTE_FEE('40299') AS SIGNED)")"
check "구간 멈춤 (0원)" 201 '' "$(call "$J2" POST $P/areas '{"policyType":"도서산간","zipcodeFrom":"40299","zipcodeTo":"40299","areaName":"시험 섬","extraFee":0,"extraReturnFee":0}')"
# 같은 초에 두 번 바꾸면 두 번째는 순서를 가리려고 1초 뒤부터 적용됨 (SettingMapper.immediateStart). 빠른 CI에서만 걸려 실패했음 (2026-12-23)
sleep 1.1
check "멈춘 구간은 추가 배송비 0" 200 '"extraFee":0' "$(call "$(fresh)" GET "/api/shipping-policy/fee?zipcode=40299")"
check "고객 안내 구간 목록에서 빠짐" 200 '' "$(call "$(fresh)" GET /api/shipping-policy/areas)"
same "멈춘 구간은 목록에 없음" 0 "$(call "$(fresh)" GET /api/shipping-policy/areas | grep -c '시험 섬')"
check "없던 구간을 0원으로 멈추기는 안 됨" 400 'AREA_NONE' "$(call "$J2" POST $P/areas '{"policyType":"제주","zipcodeFrom":"11111","zipcodeTo":"11111","areaName":"x","extraFee":0,"extraReturnFee":0}')"
check "배송 권한 조회만(admin01은 배송 처리) → 정책 보기" 200 '' "$(call "$J1" GET $P)"

echo "── 계좌 인증 만료 자동 작업"
VID=$(SQL "SELECT ACCOUNT_VERIFY_ID FROM ACCOUNT_VERIFICATION WHERE VERIFY_STATUS IN ('요청','송금완료') LIMIT 1")
if [ -z "$VID" ]; then   # 고객이 1원 인증을 하다 그만둔 것처럼: 있던 인증 하나를 본떠 송금완료로 하나 만듦
  SQL "INSERT INTO ACCOUNT_VERIFICATION (ACCOUNT_VERIFY_ID, MEMBER_ID, GUEST_ID, ORDER_NO, PAYMENT_CANCEL_ID, VERIFY_PURPOSE, BANK_CODE, ACCOUNT_NO_ENC, ACCOUNT_HASH, INPUT_HOLDER_NAME, CODE_HASH, TRANSFER_MEMO, PROVIDER_TX_ID, VERIFY_STATUS, REQUESTED_AT, TRANSFERRED_AT, EXPIRES_AT, IDEMPOTENCY_KEY)
       SELECT (SELECT MAX(ACCOUNT_VERIFY_ID) + 1 FROM ACCOUNT_VERIFICATION X), MEMBER_ID, GUEST_ID, ORDER_NO, NULL, VERIFY_PURPOSE, BANK_CODE, ACCOUNT_NO_ENC, ACCOUNT_HASH, INPUT_HOLDER_NAME, CODE_HASH, TRANSFER_MEMO, CONCAT('qa-tx-', '$S'), '송금완료', NOW(), NOW(), NOW() + INTERVAL 10 MINUTE, CONCAT('qa-expire-', '$S')
         FROM ACCOUNT_VERIFICATION ORDER BY ACCOUNT_VERIFY_ID LIMIT 1" > /dev/null
  VID=$(SQL "SELECT ACCOUNT_VERIFY_ID FROM ACCOUNT_VERIFICATION WHERE IDEMPOTENCY_KEY = 'qa-expire-$S'")
fi
if [ -n "$VID" ]; then
  SQL "UPDATE ACCOUNT_VERIFICATION SET REQUESTED_AT = NOW() - INTERVAL 20 MINUTE, TRANSFERRED_AT = IF(TRANSFERRED_AT IS NULL, NULL, NOW() - INTERVAL 19 MINUTE), EXPIRES_AT = NOW() - INTERVAL 1 MINUTE WHERE ACCOUNT_VERIFY_ID = $VID" > /dev/null
  call "$J2" POST /api/dev/jobs/settings > /dev/null
  same "확인 시간 지난 인증은 만료 (점검 A2)" 만료 "$(SQL "SELECT VERIFY_STATUS FROM ACCOUNT_VERIFICATION WHERE ACCOUNT_VERIFY_ID = $VID")"
  same "만료 이력" 1 "$(SQL "SELECT COUNT(*) > 0 FROM ACCOUNT_VERIFY_HISTORY WHERE ACCOUNT_VERIFY_ID = $VID AND EVENT_TYPE = '만료'")"
else
  echo "--  열린 계좌 인증이 없어 만료 시험은 건너뜀"
fi
same "열린 채 확인 시간 지난 인증 0" 0 "$(SQL "SELECT COUNT(*) FROM ACCOUNT_VERIFICATION WHERE VERIFY_STATUS IN ('요청','송금완료') AND EXPIRES_AT < NOW()")"

echo "결과: 통과 $OK, 실패 $NG"
[ "$NG" = 0 ]

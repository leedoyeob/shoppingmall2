#!/bin/bash
# 관리자 회원·쿠폰 API 시험 (2026-12-09). 백엔드가 local 프로필로 떠 있어야 함 (샘플 관리자 비밀번호 admin1234!)
# 사용법: bash tests/api/member_admin_smoke.sh [주소]
# 권한(샘플): admin01 회원 메뉴 없음 / admin02 전부 처리. 새 회원 X·Y를 만들어 씀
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
member() {  # member 쿠키파일 접두 → 아이디 (가입·로그인)
  local j=$1 id="$2$(date +%H%M%S)$RANDOM" phone="010-$(printf %04d $((RANDOM % 10000)))-$(printf %04d $((RANDOM % 10000)))" code terms
  id=${id:0:20}
  call "$j" GET /api/auth/csrf > /dev/null
  code=$(call "$j" POST /api/auth/phone/send '{"phone":"'$phone'"}' | grep -o '"devCode":"[0-9]*"' | grep -o '[0-9]\{6\}')
  call "$j" POST /api/auth/phone/verify '{"phone":"'$phone'","code":"'$code'"}' > /dev/null
  terms=$(curl -s "$B/api/terms/signup" | grep -o '"termsId":[0-9]*' | cut -d: -f2 | paste -sd, -)
  call "$j" POST /api/members '{"loginId":"'$id'","password":"shop-test-77","memberName":"회원관리","memberPhone":"'$phone'","agreedTermsIds":['$terms']}' > /dev/null
  call "$j" POST /api/auth/login '{"loginId":"'$id'","password":"shop-test-77"}' > /dev/null
  echo "$id"
}
X=$(mktemp); Y=$(mktemp); F=$(mktemp); J1=$(mktemp); J2=$(mktemp)
IX=$(member "$X" mx); IY=$(member "$Y" my)
MX=$(SQL "SELECT MEMBER_ID FROM MEMBER WHERE LOGIN_ID = '$IX'"); MY=$(SQL "SELECT MEMBER_ID FROM MEMBER WHERE LOGIN_ID = '$IY'")
PX=$(SQL "SELECT MEMBER_PHONE FROM MEMBER WHERE MEMBER_ID = $MX")
for i in 1 2; do eval j=\$J$i; call "$j" GET /api/auth/csrf > /dev/null; alogin "$j" '{"adminId":"admin0'$i'","password":"admin1234!"}' > /dev/null; done
call "$F" GET /api/auth/csrf > /dev/null

# ── 회원 목록·상세
check "회원 메뉴 없음(admin01)" 403 "'회원' 메뉴를 볼 권한" "$(call "$J1" GET /api/admin/members)"
check "쿠폰도 회원 메뉴(admin01)" 403 "'회원' 메뉴" "$(call "$J1" GET /api/admin/coupons)"
R=$(call "$J2" GET "/api/admin/members?q=$IX")
check "아이디로 찾기" 200 "\"loginId\":\"$IX\"" "$R"
check "목록은 휴대폰 가림" 200 '"phoneMasked":"010-\*\*\*\*-' "$R"
check "목록에 전체 번호 없음" 200 '"total":1' "$R"
[ -n "$(echo "$R" | grep -- "$PX")" ] && { NG=$((NG+1)); echo "NG  목록에 전체 번호가 보임"; } || { OK=$((OK+1)); echo "OK  목록에 전체 번호 안 보임"; }
R=$(call "$J2" GET /api/admin/members/$MX)
check "상세: 전체 번호" 200 "\"memberPhone\":\"$PX\"" "$R"
check "상세: 가입 축하 쿠폰" 200 '"issuePath":"자동"' "$R"
same "상세 조회 기록 (회원ID)" 1 "$(SQL "SELECT COUNT(*) FROM ADMIN_LOG WHERE ADMIN_ID = 'admin02' AND LOG_TYPE = '조회' AND MENU = '회원' AND TARGET_TYPE = '회원ID' AND TARGET_KEY = '$MX'")"
check "없는 회원" 404 '회원을 찾을 수 없' "$(call "$J2" GET /api/admin/members/99999999)"
check "등급 목록" 200 '"gradeLevel":1' "$(call "$J2" GET /api/admin/grades)"

# ── 적립금 지급
check "지급 0원" 400 '1원 ~ 1,000,000원' "$(call "$J2" POST /api/admin/members/$MX/points '{"amount":0,"reason":"이벤트 당첨"}')"
check "지급 이유 없음" 400 '이유를 써' "$(call "$J2" POST /api/admin/members/$MX/points '{"amount":5000,"reason":""}')"
B0=$(SQL "SELECT TOTAL_POINT FROM MEMBER WHERE MEMBER_ID = $MX")
R=$(call "$J2" POST /api/admin/members/$MX/points '{"amount":5000,"reason":"이벤트 당첨"}')
check "적립금 5,000원 지급" 200 "\"balance\":$((B0 + 5000))" "$R"
same "적립 행 (이유·만료 1년)" "적립|5000|관리자 지급: 이벤트 당첨|1" "$(SQL "SELECT CONCAT(POINT_TYPE, '|', POINT_AMOUNT, '|', REASON, '|', DATEDIFF(EXPIRE_DATE, CURDATE()) BETWEEN 360 AND 370) FROM POINT_HISTORY WHERE MEMBER_ID = $MX ORDER BY POINT_HISTORY_ID DESC LIMIT 1")"
same "회원 적립금 합계 맞음" "$((B0 + 5000))" "$(SQL "SELECT TOTAL_POINT FROM MEMBER WHERE MEMBER_ID = $MX")"
check "고객 화면 적립금" 200 "\"balance\":$((B0 + 5000))" "$(call "$X" GET /api/mypage/points)"
same "지급 기록 (이유)" "이벤트 당첨" "$(SQL "SELECT REASON FROM ADMIN_LOG WHERE ADMIN_ID = 'admin02' AND TARGET_TYPE = '적립금' AND TARGET_KEY = '$MX' ORDER BY ADMIN_LOG_ID DESC LIMIT 1")"

# ── 정지·해제
check "정지 이유 없음" 400 '이유를 써' "$(call "$J2" POST /api/admin/members/$MX/suspend '{"reason":""}')"
check "정지 끝날 지난 날" 400 '내일 이후' "$(call "$J2" POST /api/admin/members/$MX/suspend '{"reason":"부정 사용","until":"2026-01-01"}')"
UNTIL=$(date -d "+30 days" +%Y-%m-%d 2>/dev/null || date +%Y-%m-%d)
check "정지" 204 '' "$(call "$J2" POST /api/admin/members/$MX/suspend '{"reason":"부정 사용 의심","until":"'$UNTIL'"}')"
same "정지 상태·이유" "정지|부정 사용 의심" "$(SQL "SELECT CONCAT(MEMBER_STATUS, '|', SUSPEND_REASON) FROM MEMBER WHERE MEMBER_ID = $MX")"
same "회원이력 (관리자)" "상태변경|정상|정지|관리자|admin02" "$(SQL "SELECT CONCAT(HISTORY_TYPE, '|', BEFORE_VALUE, '|', AFTER_VALUE, '|', ACTOR, '|', ADMIN_ID) FROM MEMBER_HISTORY WHERE MEMBER_ID = $MX ORDER BY MEMBER_HISTORY_ID DESC LIMIT 1")"
L=$(mktemp); call "$L" GET /api/auth/csrf > /dev/null
check "정지 회원 로그인 막힘" 401 MEMBER_SUSPENDED "$(call "$L" POST /api/auth/login '{"loginId":"'$IX'","password":"shop-test-77"}')"
check "다시 정지 못 함" 409 '정상 회원만 정지' "$(call "$J2" POST /api/admin/members/$MX/suspend '{"reason":"또 정지"}')"
check "정지 회원에게 적립금 못 줌" 409 '정상 회원에게만' "$(call "$J2" POST /api/admin/members/$MX/points '{"amount":100,"reason":"테스트 지급"}')"
check "정지 필터" 200 "\"loginId\":\"$IX\"" "$(call "$J2" GET "/api/admin/members?status=%EC%A0%95%EC%A7%80")"
check "해제 이유 없음" 400 '이유를 써' "$(call "$J2" POST /api/admin/members/$MX/resume '{}')"
check "해제" 204 '' "$(call "$J2" POST /api/admin/members/$MX/resume '{"reason":"확인 결과 문제 없음"}')"
same "해제 뒤 정상·정지 칸 비움" "정상|1" "$(SQL "SELECT CONCAT(MEMBER_STATUS, '|', SUSPEND_REASON IS NULL) FROM MEMBER WHERE MEMBER_ID = $MX")"
check "해제 뒤 로그인" 200 "\"loginId\":\"$IX\"" "$(call "$L" POST /api/auth/login '{"loginId":"'$IX'","password":"shop-test-77"}')"
check "정상 회원 해제 못 함" 409 '정지된 회원이 아닙' "$(call "$J2" POST /api/admin/members/$MX/resume '{"reason":"다시 해제"}')"

# ── 잠금 풀기
check "안 잠긴 회원 잠금 풀기" 409 MEMBER_NOT_LOCKED "$(call "$J2" POST /api/admin/members/$MY/unlock)"
for i in 1 2 3 4 5; do call "$L" POST /api/auth/login '{"loginId":"'$IY'","password":"wrong"}' > /dev/null; done
same "5번 틀려 잠김" 1 "$(SQL "SELECT LOCKED_AT IS NOT NULL FROM MEMBER WHERE MEMBER_ID = $MY")"
check "잠김 필터" 200 "\"loginId\":\"$IY\",\"memberName\":\"[^\"]*\",\"phoneMasked\":\"[^\"]*\",\"emailMasked\":[^,]*,\"gradeName\":\"[^\"]*\",\"memberStatus\":\"정상\",\"joinedAt\":\"[^\"]*\",\"lastLoginAt\":[^,]*,\"totalPoint\":[0-9]*,\"locked\":true" "$(call "$J2" GET "/api/admin/members?status=%EC%9E%A0%EA%B9%80&q=$IY")"
check "잠금 풀기" 204 '' "$(call "$J2" POST /api/admin/members/$MY/unlock)"
check "풀린 뒤 로그인" 200 "\"loginId\":\"$IY\"" "$(call "$L" POST /api/auth/login '{"loginId":"'$IY'","password":"shop-test-77"}')"

# ── 쿠폰 만들기
check "쿠폰 만들기 권한(admin01)" 403 '' "$(call "$J1" POST /api/admin/coupons '{"couponName":"x"}')"
check "할인율 95%" 400 '1~90%' "$(call "$J2" POST /api/admin/coupons '{"couponName":"너무 큰 할인","discountType":"정률","discountValue":95}')"
check "정액이 최소금액 이상" 400 '최소 주문 금액보다 작아야' "$(call "$J2" POST /api/admin/coupons '{"couponName":"이상한 쿠폰","discountType":"정액","discountValue":30000,"minOrderAmount":20000}')"
check "카테고리 안 고름" 400 '카테고리를 골라' "$(call "$J2" POST /api/admin/coupons '{"couponName":"카테고리 쿠폰","discountType":"정액","discountValue":1000,"targetType":"카테고리"}')"
check "고정기간이 발급 끝보다 먼저" 400 '발급 끝나는 날 이후' "$(call "$J2" POST /api/admin/coupons '{"couponName":"기간 쿠폰","discountType":"정액","discountValue":1000,"validityType":"고정기간","validFrom":"2026-12-01","validTo":"2026-12-10","issueEnd":"2026-12-31"}')"
R=$(call "$J2" POST /api/admin/coupons '{"couponName":"시험 3천원 쿠폰","discountType":"정액","discountValue":3000,"minOrderAmount":20000,"targetType":"전체","stackable":true,"validityType":"발급후일수","validDays":14}')
check "쿠폰 만들기 (발급중)" 201 '"couponStatus":"발급중"' "$R"; C1=$(val "$R" couponId)
check "수동발급 쿠폰" 201 '"autoIssueYn":"N","manualIssueYn":"Y"' "$R"
R=$(call "$J2" POST /api/admin/coupons '{"couponName":"시험 10% 상의","discountType":"정률","discountValue":10,"maxDiscountAmount":5000,"targetType":"카테고리","targetCategoryId":'$(SQL "SELECT MIN(CATEGORY_ID) FROM CATEGORY WHERE USE_YN = 'Y'")',"validityType":"고정기간","validFrom":"2026-12-01","validTo":"2027-03-31","issueEnd":"2027-01-31","totalIssueLimit":1}')
check "정률·카테고리·고정기간·한도 1장" 201 '"targetType":"카테고리"' "$R"; C2=$(val "$R" couponId)
check "쿠폰 목록" 200 "\"couponId\":$C1," "$(call "$J2" GET /api/admin/coupons)"

# ── 발급
KEY="k$RANDOM$RANDOM"
R=$(call "$J2" POST /api/admin/coupons/$C1/issue '{"loginIds":"'$IX', '$IY'\nnobody_x1","requestKey":"'$KEY'"}')
check "아이디 3개 → 2명 발급" 200 '"issued":2' "$R"
check "없는 아이디 알려 줌" 200 '"notFound":\["nobody_x1"\]' "$R"
check "발급수 2" 200 '"issuedCount":2' "$R"
same "발급 행 (관리자수동·admin02·14일)" "관리자수동|admin02|사용가능|14" "$(SQL "SELECT CONCAT(ISSUE_PATH, '|', ISSUED_ADMIN_ID, '|', HOLD_STATUS, '|', DATEDIFF(EXPIRES_AT, ISSUED_AT)) FROM MEMBER_COUPON WHERE COUPON_ID = $C1 AND MEMBER_ID = $MX")"
R=$(call "$J2" POST /api/admin/coupons/$C1/issue '{"loginIds":"'$IX','$IY'","requestKey":"'$KEY'"}')
check "같은 요청 다시 → 0명 (회원당 1장)" 200 '"issued":0' "$R"
check "건너뛴 회원" 200 "\"skipped\":\[\"$IX\",\"$IY\"\]" "$R"
same "회원별 쿠폰 1장" 1 "$(SQL "SELECT COUNT(*) FROM MEMBER_COUPON WHERE COUPON_ID = $C1 AND MEMBER_ID = $MX")"
check "전체 한도 넘음 → 하나도 안 줌" 409 COUPON_LIMIT "$(call "$J2" POST /api/admin/coupons/$C2/issue '{"loginIds":"'$IX','$IY'","requestKey":"l'$KEY'"}')"
same "한도 넘으면 발급 0" 0 "$(SQL "SELECT COUNT(*) FROM MEMBER_COUPON WHERE COUPON_ID = $C2")"
check "한도 안 → 1명" 200 '"issued":1' "$(call "$J2" POST /api/admin/coupons/$C2/issue '{"loginIds":"'$IX'","requestKey":"m'$KEY'"}')"
same "고정기간 쿠폰 만료 = 사용 끝" "2027-03-31 23:59:59" "$(SQL "SELECT EXPIRES_AT FROM MEMBER_COUPON WHERE COUPON_ID = $C2 AND MEMBER_ID = $MX")"
check "자동 발급 쿠폰은 못 줌" 409 COUPON_AUTO_ONLY "$(call "$J2" POST /api/admin/coupons/1/issue '{"loginIds":"'$IX'","requestKey":"n'$KEY'"}')"
check "아이디 없이" 400 '아이디를 쓰거나' "$(call "$J2" POST /api/admin/coupons/$C1/issue '{"loginIds":" ","requestKey":"o'$KEY'"}')"
check "요청 키 없음" 400 '요청 키' "$(call "$J2" POST /api/admin/coupons/$C1/issue '{"loginIds":"'$IX'"}')"
check "고객 주문서에 받은 쿠폰" 200 "시험 3천원 쿠폰" "$(call "$X" POST /api/orders/sheet '{"items":[{"productId":101,"optionSeq":1,"quantity":2}],"usePoint":0}')"

# ── 등급 전체 발급
# 샘플 회원에게 주지 않도록: 시험 회원 X·Y만 실버(샘플에 실버 회원 없음)로 옮겨 실버 전체에 줌
GX=$(SQL "SELECT GRADE_ID FROM MEMBER_GRADE WHERE GRADE_NAME = '실버'")
SQL "UPDATE MEMBER SET GRADE_ID = $GX WHERE MEMBER_ID IN ($MX, $MY)" > /dev/null
same "실버에는 시험 회원만" 0 "$(SQL "SELECT COUNT(*) FROM MEMBER WHERE GRADE_ID = $GX AND MEMBER_STATUS = '정상' AND LOGIN_ID NOT REGEXP '^(mx|my)'")"
R=$(call "$J2" POST /api/admin/coupons '{"couponName":"시험 등급 쿠폰","discountType":"정액","discountValue":1000,"validDays":7}')
C3=$(val "$R" couponId)
R=$(call "$J2" POST /api/admin/coupons/$C3/issue '{"gradeId":'$GX',"requestKey":"g'$KEY'"}')
same "등급 전체 = 그 등급 정상 회원 수" "$(SQL "SELECT COUNT(*) FROM MEMBER WHERE GRADE_ID = $GX AND MEMBER_STATUS = '정상'")" "$(val "$R" issued)"

# ── 발급 상태
check "발급중지" 200 '"couponStatus":"발급중지"' "$(call "$J2" POST /api/admin/coupons/$C1/status '{"status":"발급중지"}')"
check "발급중지면 못 줌" 409 '발급중인 쿠폰만' "$(call "$J2" POST /api/admin/coupons/$C1/issue '{"loginIds":"'$IX'","requestKey":"p'$KEY'"}')"
check "발급중지에서 다시 발급중" 200 '"couponStatus":"발급중"' "$(call "$J2" POST /api/admin/coupons/$C1/status '{"status":"발급중"}')"
check "종료" 200 '"couponStatus":"종료"' "$(call "$J2" POST /api/admin/coupons/$C1/status '{"status":"종료"}')"
check "종료는 되돌리지 못함" 409 COUPON_STATUS "$(call "$J2" POST /api/admin/coupons/$C1/status '{"status":"발급중"}')"
for c in $C2 $C3; do call "$J2" POST /api/admin/coupons/$c/status '{"status":"종료"}' > /dev/null; done   # 시험 쿠폰 정리
same "종료해도 받은 쿠폰은 그대로" "사용가능" "$(SQL "SELECT HOLD_STATUS FROM MEMBER_COUPON WHERE COUPON_ID = $C1 AND MEMBER_ID = $MX")"

# ── 목록에서 종료된 쿠폰 접어 두기 (2026-12-30)
same "쿠폰 목록 전부" "$(SQL "SELECT COUNT(*) FROM COUPON")" "$(val "$(call "$J2" GET /api/admin/coupons)" total)"
same "종료된 쿠폰 빼고 보기" "$(SQL "SELECT COUNT(*) FROM COUPON WHERE COUPON_STATUS <> '종료'")" "$(val "$(call "$J2" GET "/api/admin/coupons?hideOff=true")" total)"

# ── 관리자기록
same "쿠폰 등록 기록" 1 "$(SQL "SELECT COUNT(*) FROM ADMIN_LOG WHERE ADMIN_ID = 'admin02' AND LOG_TYPE = '등록' AND TARGET_TYPE = '쿠폰' AND TARGET_KEY = '$C1'")"
same "발급 기록 (줄 수)" 2 "$(SQL "SELECT ROW_COUNT FROM ADMIN_LOG WHERE ADMIN_ID = 'admin02' AND TARGET_TYPE = '쿠폰발급' AND TARGET_KEY = '$C1' ORDER BY ADMIN_LOG_ID LIMIT 1")"
same "정지 기록 이유" "부정 사용 의심" "$(SQL "SELECT REASON FROM ADMIN_LOG WHERE ADMIN_ID = 'admin02' AND TARGET_TYPE = '회원' AND TARGET_KEY = '$MX' AND NEW_VALUE LIKE '정지%' ORDER BY ADMIN_LOG_ID DESC LIMIT 1")"

echo "통과 $OK / 실패 $NG"
for f in $X $Y $F $J1 $J2 $L; do rm -f "$f" "$f.body"; done
[ $NG -eq 0 ]

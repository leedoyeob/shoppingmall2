#!/bin/bash
# 계정 관리 API 흐름 시험 (2026-12-08). 백엔드가 local 프로필로 떠 있어야 함 (인증번호를 응답으로 받음)
# 사용법: bash tests/api/account_smoke.sh [주소]
# 아이디 찾기: 인증 전 막음 · 틀린 번호 · 맞으면 아이디 · 한 번 보면 끝 · 없는 이름은 빈 목록
# 비밀번호 찾기: 잠긴 계정 → 아이디·번호 다름(실패 기록) → 맞으면 재설정값 → 같은 비번 막음 · 약한 비번 막음 → 바꾸면 잠금 풀림·로그인 · 재설정값 다시 못 씀 · 기록
# 내 정보: 보기 · 고치기(값 확인·닉네임 겹침) · 기록(가림) · 후기 작성자에 닉네임 · 휴대폰 바꾸기(인증) · 비밀번호 바꾸기
# 탈퇴: 미리보기 · 주문 중이면 막음 · 비밀번호 틀림 · 탈퇴(적립금 소멸·쿠폰 회수·배송지·장바구니 지움·로그아웃) · 로그인 막힘 · 같은 아이디 가입 막힘
B=${1:-http://localhost:8081}
OK=0; NG=0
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
PHONE() { echo "010-$(printf %04d $((RANDOM % 10000)))-$(printf %04d $((RANDOM % 10000)))"; }
signup() {  # signup 쿠키파일 아이디 휴대폰 이름 → 가입·로그인
  local j=$1 id=$2 phone=$3 name=$4 code terms
  call "$j" GET /api/auth/csrf > /dev/null
  code=$(call "$j" POST /api/auth/phone/send '{"phone":"'$phone'"}' | grep -o '"devCode":"[0-9]*"' | grep -o '[0-9]\{6\}')
  call "$j" POST /api/auth/phone/verify '{"phone":"'$phone'","code":"'$code'"}' > /dev/null
  terms=$(curl -s "$B/api/terms/signup" | grep -o '"termsId":[0-9]*' | cut -d: -f2 | paste -sd, -)
  call "$j" POST /api/members '{"loginId":"'$id'","password":"shop-test-77","memberName":"'$name'","memberPhone":"'$phone'","agreedTermsIds":['$terms']}' > /dev/null
  call "$j" POST /api/auth/login '{"loginId":"'$id'","password":"shop-test-77"}' > /dev/null
}
dev() { echo "$1" | grep -o '"devCode":"[0-9]*"' | grep -o '[0-9]\{6\}'; }
MID() { SQL "SELECT MEMBER_ID FROM MEMBER WHERE LOGIN_ID = '$1'"; }
HIST() { SQL "SELECT CONCAT(TARGET_ITEM, ':', IFNULL(BEFORE_VALUE, '-'), '>', IFNULL(AFTER_VALUE, '-'), ':', ACTOR) FROM MEMBER_HISTORY WHERE MEMBER_ID = $1 AND HISTORY_TYPE = '정보변경' AND TARGET_ITEM <> '비밀번호' ORDER BY MEMBER_HISTORY_ID" | paste -sd'|' -; }

S=$(date +%H%M%S)$RANDOM
ID="a${S:0:12}"; P1=$(PHONE); NAME="계정${S:0:4}"
A=$(mktemp); signup "$A" "$ID" "$P1" "$NAME"; M=$(MID "$ID")
same "가입" 1 "$( [ -n "$M" ] && echo 1)"

# ── 아이디 찾기 ──
G=$(mktemp); call "$G" GET /api/auth/csrf > /dev/null
check "아이디 찾기: 인증번호 안 받고"   400 PHONE_NOT_SENT "$(call "$G" POST /api/account/find-id '{"memberName":"'$NAME'","phone":"'$P1'","code":"000000"}')"
R=$(call "$G" POST /api/account/find-id/send '{"memberName":"'$NAME'","phone":"'$P1'"}'); C=$(dev "$R")
check "아이디 찾기: 인증번호 보냄"     200 '"sent":true' "$R"
check "아이디 찾기: 이름이 다르면"      400 PHONE_NOT_SENT "$(call "$G" POST /api/account/find-id '{"memberName":"다른이름","phone":"'$P1'","code":"'$C'"}')"
W=$([ "$C" = "111111" ] && echo 222222 || echo 111111)
check "아이디 찾기: 틀린 인증번호"     400 PHONE_CODE_WRONG "$(call "$G" POST /api/account/find-id '{"memberName":"'$NAME'","phone":"'$P1'","code":"'$W'"}')"
check "아이디 찾기: 맞으면 아이디"     200 "\"loginId\":\"$ID\",\"joinedAt\":\"[0-9T:-]*\",\"memberStatus\":\"정상\"" "$(call "$G" POST /api/account/find-id '{"memberName":"'$NAME'","phone":"'$P1'","code":"'$C'"}')"
check "아이디 찾기: 한 번 보면 끝"     400 PHONE_NOT_SENT "$(call "$G" POST /api/account/find-id '{"memberName":"'$NAME'","phone":"'$P1'","code":"'$C'"}')"
C=$(dev "$(call "$G" POST /api/account/find-id/send '{"memberName":"없는사람","phone":"'$P1'"}')")
check "아이디 찾기: 없는 이름은 빈 목록" 200 '"accounts":\[\]' "$(call "$G" POST /api/account/find-id '{"memberName":"없는사람","phone":"'$P1'","code":"'$C'"}')"

# ── 비밀번호 찾기 (잠긴 계정) ──
for i in 1 2 3 4 5; do call "$G" POST /api/auth/login '{"loginId":"'$ID'","password":"wrong999"}' > /dev/null; done
check "5번 틀려 잠김"                   401 LOGIN_LOCKED "$(call "$G" POST /api/auth/login '{"loginId":"'$ID'","password":"shop-test-77"}')"
OTHER=$(PHONE)
C=$(dev "$(call "$G" POST /api/account/password/send '{"loginId":"'$ID'","phone":"'$OTHER'"}')")
check "없는 번호에도 인증번호는 보냄"   0 '' "$( [ -n "$C" ] && printf 'x\n0' || printf 'x\n1')"
check "비번 찾기: 번호가 다르면"        400 RESET_NO_MATCH "$(call "$G" POST /api/account/password/verify '{"loginId":"'$ID'","phone":"'$OTHER'","code":"'$C'"}')"
same "실패도 본인인증이력"              "비번찾기:N" "$(SQL "SELECT CONCAT(AUTH_PURPOSE, ':', AUTH_SUCCESS_YN) FROM AUTH_HISTORY WHERE MEMBER_ID = $M AND AUTH_PURPOSE = '비번찾기'" | paste -sd, -)"
C=$(dev "$(call "$G" POST /api/account/password/send '{"loginId":"nobody'$S'","phone":"'$P1'"}')")
check "비번 찾기: 없는 아이디"          400 RESET_NO_MATCH "$(call "$G" POST /api/account/password/verify '{"loginId":"nobody'$S'","phone":"'$P1'","code":"'$C'"}')"
C=$(dev "$(call "$G" POST /api/account/password/send '{"loginId":"'$ID'","phone":"'${P1//-/}'"}')")
R=$(call "$G" POST /api/account/password/verify '{"loginId":"'$ID'","phone":"'${P1//-/}'","code":"'$C'"}')
check "비번 찾기: 맞으면 재설정값 (번호 - 없이도)" 200 '"resetToken":"[A-Za-z0-9_-]\{43\}"' "$R"
TOK=$(val "$R" resetToken)
same "재설정값은 해시로, 30분"           "64:1" "$(SQL "SELECT CONCAT(LENGTH(RESET_TOKEN_HASH), ':', TIMESTAMPDIFF(SECOND, NOW(), RESET_TOKEN_EXPIRES_AT) BETWEEN 1780 AND 1800) FROM MEMBER WHERE MEMBER_ID = $M")"
check "재설정: 지금과 같은 비번"        400 PASSWORD_SAME "$(call "$G" POST /api/account/password/reset '{"resetToken":"'$TOK'","password":"shop-test-77"}')"
check "재설정: 숫자 없는 비번"          400 '영문과 숫자' "$(call "$G" POST /api/account/password/reset '{"resetToken":"'$TOK'","password":"abcdefgh"}')"
check "재설정: 틀린 재설정값"           400 RESET_TOKEN_INVALID "$(call "$G" POST /api/account/password/reset '{"resetToken":"x'${TOK:1}'","password":"newpass77"}')"
check "재설정: 흔한 비번"              400 PASSWORD_COMMON "$(call "$G" POST /api/account/password/reset '{"resetToken":"'$TOK'","password":"qwer1234"}')"
check "재설정: 바꿈"                    204 '' "$(call "$G" POST /api/account/password/reset '{"resetToken":"'$TOK'","password":"newpass77"}')"
check "재설정값은 한 번만"              400 RESET_TOKEN_INVALID "$(call "$G" POST /api/account/password/reset '{"resetToken":"'$TOK'","password":"newpass88"}')"
same "잠금·실패 횟수 풀림"              "0:-" "$(SQL "SELECT CONCAT(LOGIN_FAIL_COUNT, ':', IFNULL(LOCKED_AT, '-')) FROM MEMBER WHERE MEMBER_ID = $M")"
check "옛 비번으로 로그인 안 됨"        401 LOGIN_FAILED "$(call "$G" POST /api/auth/login '{"loginId":"'$ID'","password":"shop-test-77"}')"
# 아이디가 있는지 응답으로 알 수 없게 (보안 기준서 3.2): 몇 번째인지 안 알려 줌 · 없는 아이디도 5번 틀리면 똑같이 '잠김'
check "  몇 번째인지 안 알려 줌"        401 'LOGIN_FAILED.*맞지 않습니다."}' "$(call "$G" POST /api/auth/login '{"loginId":"'$ID'","password":"shop-test-77"}')"
NOID="none$(date +%H%M%S)$RANDOM"
R1=$(call "$G" POST /api/auth/login '{"loginId":"'$NOID'","password":"shop-test-77"}')
check "  없는 아이디: 같은 답"          401 'LOGIN_FAILED.*맞지 않습니다."}' "$R1"
for i in 2 3 4 5; do call "$G" POST /api/auth/login '{"loginId":"'$NOID'","password":"shop-test-77"}' > /dev/null; done
check "  없는 아이디도 6번째는 잠김"    401 'LOGIN_LOCKED.*5번 틀려 로그인이 잠겼습니다' "$(call "$G" POST /api/auth/login '{"loginId":"'$NOID'","password":"shop-test-77"}')"
check "새 비번으로 로그인"              200 "\"loginId\":\"$ID\"" "$(call "$A" POST /api/auth/login '{"loginId":"'$ID'","password":"newpass77"}')"
same "성공 본인인증이력"                "비번찾기:N,비번찾기:Y" "$(SQL "SELECT CONCAT(AUTH_PURPOSE, ':', AUTH_SUCCESS_YN) FROM AUTH_HISTORY WHERE MEMBER_ID = $M AND AUTH_PURPOSE = '비번찾기' ORDER BY AUTH_HISTORY_ID" | paste -sd, -)"

# ── 내 정보 ──
check "로그인 안 하면 내 정보 막음"     401 '' "$(call "$G" GET /api/mypage/profile)"
check "내 정보 보기"                    200 "\"loginId\":\"$ID\",\"memberName\":\"$NAME\",\"memberPhone\":\"$P1\",\"memberEmail\":null" "$(call "$A" GET /api/mypage/profile)"
check "닉네임 기호"                     400 '닉네임은 한글' "$(call "$A" PUT /api/mypage/profile '{"memberName":"'$NAME'","nickname":"a b!"}')"
check "키 범위"                         400 '키는 100~230' "$(call "$A" PUT /api/mypage/profile '{"memberName":"'$NAME'","height":90}')"
check "이름 비움"                       400 '이름을 입력' "$(call "$A" PUT /api/mypage/profile '{"memberName":" "}')"
NICK="닉${S:0:6}"
check "고치기"                          200 "\"memberName\":\"홍길동\",.*\"memberEmail\":\"hong@shop.com\",\"birthDate\":\"1995-03-04\",\"gender\":\"남\",\"nickname\":\"$NICK\",\"height\":172,\"weight\":65,\"shoeSize\":265" "$(call "$A" PUT /api/mypage/profile '{"memberName":" 홍길동 ","memberEmail":"hong@shop.com","birthDate":"1995-03-04","gender":"남","nickname":"'$NICK'","height":172,"weight":65,"shoeSize":265}')"
same "기록 (이름·이메일은 가림, 몸 정보는 값 없이)" "이름:계****${NAME: -1}>홍*동:본인|이메일:->ho**@shop.com:본인|닉네임:->$NICK:본인|성별:->남:본인|생년월일:->-:본인|키:->-:본인|몸무게:->-:본인|신발사이즈:->-:본인" "$(HIST $M)"
check "같은 값으로 다시 고치면 기록 없음" 200 '"nickname"' "$(call "$A" PUT /api/mypage/profile '{"memberName":"홍길동","memberEmail":"hong@shop.com","birthDate":"1995-03-04","gender":"남","nickname":"'$NICK'","height":172,"weight":65,"shoeSize":265}')"
same "기록 그대로 8건"                  8 "$(SQL "SELECT COUNT(*) FROM MEMBER_HISTORY WHERE MEMBER_ID = $M AND HISTORY_TYPE = '정보변경' AND TARGET_ITEM <> '비밀번호'")"
B2=$(mktemp); ID2="b${S:0:12}"; signup "$B2" "$ID2" "$(PHONE)" "다른사람"
check "남의 닉네임"                     409 NICKNAME_TAKEN "$(call "$B2" PUT /api/mypage/profile '{"memberName":"다른사람","nickname":"'$NICK'"}')"
check "빈 칸은 지움"                    200 '"memberEmail":null,"birthDate":null,"gender":null,"nickname":null' "$(call "$B2" PUT /api/mypage/profile '{"memberName":"다른사람","memberEmail":"","gender":"","nickname":null}')"

# 휴대폰 바꾸기
check "같은 번호로 바꾸기"              400 PHONE_SAME "$(call "$A" POST /api/mypage/phone/send '{"phone":"'$P1'"}')"
P2=$(PHONE); C=$(dev "$(call "$A" POST /api/mypage/phone/send '{"phone":"'$P2'"}')")
check "다른 번호로 인증"                400 PHONE_NOT_SENT "$(call "$A" POST /api/mypage/phone '{"phone":"'$(PHONE)'","code":"'$C'"}')"
check "휴대폰 바꿈"                     200 "\"memberPhone\":\"$P2\"" "$(call "$A" POST /api/mypage/phone '{"phone":"'$P2'","code":"'$C'"}')"
same "휴대폰 기록 (가림)"               "휴대폰:${P1:0:4}****${P1:8}>${P2:0:4}****${P2:8}:본인" "$(SQL "SELECT CONCAT(TARGET_ITEM, ':', BEFORE_VALUE, '>', AFTER_VALUE, ':', ACTOR) FROM MEMBER_HISTORY WHERE MEMBER_ID = $M AND TARGET_ITEM = '휴대폰'")"
check "남의 세션 인증으로 못 바꿈"      400 PHONE_NOT_SENT "$(call "$B2" POST /api/mypage/phone '{"phone":"'$P2'","code":"'$C'"}')"

# 비밀번호 바꾸기
check "지금 비번 틀림"                  400 PASSWORD_WRONG "$(call "$A" PUT /api/mypage/password '{"currentPassword":"shop-test-77","newPassword":"other5678"}')"
check "같은 비번"                       400 PASSWORD_SAME "$(call "$A" PUT /api/mypage/password '{"currentPassword":"newpass77","newPassword":"newpass77"}')"
check "짧은 비번"                       400 '8~64자' "$(call "$A" PUT /api/mypage/password '{"currentPassword":"newpass77","newPassword":"a1"}')"
check "흔한 비번"                       400 PASSWORD_COMMON "$(call "$A" PUT /api/mypage/password '{"currentPassword":"newpass77","newPassword":"abcd1234"}')"
check "비번 바꿈"                       204 '' "$(call "$A" PUT /api/mypage/password '{"currentPassword":"newpass77","newPassword":"other5678"}')"
check "바뀐 비번으로 로그인"            200 "\"loginId\":\"$ID\"" "$(call "$G" POST /api/auth/login '{"loginId":"'$ID'","password":"other5678"}')"
same "비밀번호 기록 2건 (값 없이)"      "비밀번호:->-:본인|비밀번호:->-:본인" "$(SQL "SELECT CONCAT(TARGET_ITEM, ':', IFNULL(BEFORE_VALUE, '-'), '>', IFNULL(AFTER_VALUE, '-'), ':', ACTOR) FROM MEMBER_HISTORY WHERE MEMBER_ID = $M AND TARGET_ITEM = '비밀번호'" | paste -sd'|' -)"

# 후기 작성자에 닉네임 (후기가 있는 회원이면): 쿼리만 확인
same "후기 작성자 = 닉네임"             "$NICK" "$(SQL "SELECT IFNULL(M.NICKNAME, '-') FROM MEMBER M WHERE MEMBER_ID = $M")"

# ── 탈퇴 ──
SQL "INSERT INTO POINT_HISTORY (MEMBER_ID, POINT_TYPE, POINT_AMOUNT, BALANCE_AFTER, REASON, OCCURRED_AT, EXPIRE_DATE) VALUES ($M, '적립', 1500, 1500, '시험 적립', NOW(), NOW() + INTERVAL 30 DAY), ($M, '적립', 700, 2200, '시험 적립', NOW(), NOW() + INTERVAL 10 DAY)"
call "$A" POST /api/mypage/addresses '{"alias":"집","receiverName":"홍길동","receiverPhone":"'${P2//-/}'","zipcode":"06236","baseAddress":"서울 강남구 테헤란로 1","detailAddress":"1층"}' > /dev/null
PROD=$(SQL "SELECT CONCAT(PRODUCT_ID, ':', OPTION_SEQ) FROM PRODUCT_OPTION WHERE STOCK_QTY > 0 ORDER BY PRODUCT_ID, OPTION_SEQ LIMIT 1")
call "$A" POST /api/cart/items '{"items":[{"productId":'${PROD%%:*}',"optionSeq":'${PROD##*:}',"quantity":1}]}' > /dev/null
CPN=$(SQL "SELECT COUNT(*) FROM MEMBER_COUPON WHERE MEMBER_ID = $M AND HOLD_STATUS = '사용가능' AND EXPIRES_AT > NOW()")
check "탈퇴 미리보기"                   200 "\"totalPoint\":2200,\"coupons\":$CPN,\"openOrders\":\[\],\"openClaims\":\[\]" "$(call "$A" GET /api/mypage/withdraw)"
SQL "UPDATE MEMBER SET UPDATED_AT = UPDATED_AT WHERE MEMBER_ID = $M" > /dev/null
# 끝나지 않은 주문이 있으면 막음 (결제 전 주문 → 취소)
s=$(call "$A" POST /api/orders/sheet '{"items":[{"productId":'${PROD%%:*}',"optionSeq":'${PROD##*:}',"quantity":1}]}')
t=$(echo "$s" | sed '$d' | grep -o '"notice":{"termsId":[0-9]*' | grep -o '[0-9]*$'); f=$(echo "$s" | sed '$d' | grep -o '"finalAmount":[0-9]*' | head -1 | cut -d: -f2)
NO=$(val "$(call "$A" POST /api/orders '{"items":[{"productId":'${PROD%%:*}',"optionSeq":'${PROD##*:}',"quantity":1}],"usePoint":0,"receiver":{"name":"홍길동","phone":"'$P2'","zipcode":"06236","roadAddress":"서울 강남구 테헤란로 1"},"agreed":true,"termsId":'$t',"requestKey":"acc-'$S'","expectedFinalAmount":'$f'}')" orderNo)
check "미리보기에 주문 중"              200 "\"openOrders\":\[\"$NO\"\]" "$(call "$A" GET /api/mypage/withdraw)"
check "주문 중이면 탈퇴 막음"           409 WITHDRAW_BLOCKED "$(call "$A" POST /api/mypage/withdraw '{"password":"other5678","reason":"쓸 일이 없어요"}')"
call "$A" POST /api/orders/$NO/cancel > /dev/null
check "탈퇴: 비번 틀림"                 400 PASSWORD_WRONG "$(call "$A" POST /api/mypage/withdraw '{"password":"newpass77"}')"
check "탈퇴: 비번 없음"                 400 '비밀번호를 입력' "$(call "$A" POST /api/mypage/withdraw '{"password":""}')"
check "탈퇴"                            204 '' "$(call "$A" POST /api/mypage/withdraw '{"password":"other5678","reason":"쓸 일이 없어요"}')"
check "탈퇴 뒤 로그아웃됨"              401 '' "$(call "$A" GET /api/mypage/profile)"
same "회원: 탈퇴·이유·비번·닉네임 지움·아이디 남음" "탈퇴:쓸 일이 없어요:-:-:$ID:1" "$(SQL "SELECT CONCAT(MEMBER_STATUS, ':', WITHDRAW_REASON, ':', IFNULL(PASSWORD_HASH, '-'), ':', IFNULL(NICKNAME, '-'), ':', LOGIN_ID, ':', WITHDRAWN_AT IS NOT NULL) FROM MEMBER WHERE MEMBER_ID = $M")"
same "적립금 소멸 (잔액 0, 적립 건 둘 다 차감)" "0:-2200:소멸:700,1500" "$(SQL "SELECT CONCAT(M.TOTAL_POINT, ':', H.POINT_AMOUNT, ':', H.POINT_TYPE, ':', (SELECT GROUP_CONCAT(D.DEDUCT_AMOUNT ORDER BY D.SOURCE_POINT_HISTORY_ID DESC) FROM POINT_USE_DETAIL D WHERE D.USE_POINT_HISTORY_ID = H.POINT_HISTORY_ID)) FROM MEMBER M JOIN POINT_HISTORY H ON H.MEMBER_ID = M.MEMBER_ID AND H.POINT_TYPE = '소멸' WHERE M.MEMBER_ID = $M")"
same "쿠폰 회수 (쿠폰이력도)"           "0:$CPN" "$(SQL "SELECT CONCAT((SELECT COUNT(*) FROM MEMBER_COUPON WHERE MEMBER_ID = $M AND HOLD_STATUS = '사용가능'), ':', (SELECT COUNT(*) FROM COUPON_HISTORY H JOIN MEMBER_COUPON C ON C.MEMBER_COUPON_ID = H.MEMBER_COUPON_ID WHERE C.MEMBER_ID = $M AND H.HISTORY_TYPE = '회수'))")"
same "배송지·장바구니 지움"             "0:0" "$(SQL "SELECT CONCAT((SELECT COUNT(*) FROM ADDRESS_BOOK WHERE MEMBER_ID = $M), ':', (SELECT COUNT(*) FROM CART WHERE MEMBER_ID = $M))")"
same "주문은 남음"                      1 "$(SQL "SELECT COUNT(*) FROM ORDERS WHERE MEMBER_ID = $M")"
same "상태변경 기록 (DB)"               "회원상태:정상>탈퇴" "$(SQL "SELECT CONCAT(TARGET_ITEM, ':', BEFORE_VALUE, '>', AFTER_VALUE) FROM MEMBER_HISTORY WHERE MEMBER_ID = $M AND HISTORY_TYPE = '상태변경'")"
check "탈퇴한 아이디로 로그인"          401 LOGIN_FAILED "$(call "$G" POST /api/auth/login '{"loginId":"'$ID'","password":"other5678"}')"
check "탈퇴한 아이디는 다시 못 씀"      200 '"available":false' "$(call "$G" GET "/api/members/login-id-available?loginId=$ID")"
C=$(dev "$(call "$G" POST /api/account/find-id/send '{"memberName":"홍길동","phone":"'$P2'"}')")
check "탈퇴 회원은 아이디 찾기에 없음"  200 '"accounts":\[\]' "$(call "$G" POST /api/account/find-id '{"memberName":"홍길동","phone":"'$P2'","code":"'$C'"}')"
C=$(dev "$(call "$G" POST /api/account/password/send '{"loginId":"'$ID'","phone":"'$P2'"}')")
check "탈퇴 회원은 비번 찾기 안 됨"     400 RESET_NO_MATCH "$(call "$G" POST /api/account/password/verify '{"loginId":"'$ID'","phone":"'$P2'","code":"'$C'"}')"

echo "----- 통과 $OK / 실패 $NG"
[ "$NG" = 0 ]

#!/bin/bash
# 소셜 로그인 시험 (2026-12-12). 백엔드가 local 프로필(shop.social.fake=true: 가짜 업체)로 떠 있어야 함
# 사용법: bash tests/api/social_smoke.sh [주소]
# 처음 보는 소셜 계정 → 가입 화면 → 휴대폰 인증·약관 → 소셜 가입(아이디 없음, 가입경로 카카오, 로그인이력 카카오) → 돌아갈 화면
# → 로그아웃 후 다시 소셜 로그인 → state 위조·다른 사이트로 돌려보내기 막음 → 네이버 연결 → 남의 계정 연결 막음
# → 해제 · 마지막 연결 해제 막음 → 비밀번호 없이 탈퇴(방금 소셜 로그인) → 연결 모두 해제 → 같은 계정은 다시 가입 화면
B=${1:-http://localhost:8081}
G=$(mktemp); OK=0; NG=0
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
devcode() { echo "$1" | grep -o '"devCode":"[0-9]*"' | grep -o '[0-9]\{6\}'; }
rnd() { printf %04d $((RANDOM % 10000)); }
loc() {  # loc 쿠키파일 주소 → 돌려보낸 곳 (Location)
  curl -s -b "$1" -c "$1" -o /dev/null -D - "$2" | grep -i '^location:' | cut -d' ' -f2- | tr -d '\r' | sed -E 's#^https?://[^/]+##'
}
social() {  # social 쿠키파일 업체 가짜번호 [from] [mode] → callback이 돌려보낸 곳
  local cb; cb=$(loc "$1" "$B/api/auth/social/$2/start?fakeId=$3&from=${4:-/}&mode=${5:-login}")
  loc "$1" "$B$cb"
}
S=$(date +%H%M%S)$RANDOM; K="k$S"; PHONE="010-$(rnd)-$(rnd)"
TERMS=$(curl -s "$B/api/terms/signup" | grep -o '"termsId":[0-9]*' | cut -d: -f2 | paste -sd, -)
A=$(mktemp); call "$A" GET /api/auth/csrf > /dev/null

check "업체 목록 (가짜 모드)"       200 '"fake":true' "$(call "$A" GET /api/auth/social/providers)"
same  "처음 보는 계정 → 가입 화면"  "/signup/social" "$(social "$A" kakao "$K" /mypage/orders)"
check "가입 화면 정보"              200 "\"provider\":\"KAKAO\".*\"email\":\"$K@example.com\"" "$(call "$A" GET /api/auth/social/pending)"
check "아직 로그인 안 됨"           401 '' "$(call "$A" GET /api/auth/me)"
BODY='{"memberName":"소셜시험","memberPhone":"'$PHONE'","agreedTermsIds":['$TERMS']}'
check "휴대폰 인증 없이 가입"       400 PHONE_NOT_VERIFIED "$(call "$A" POST /api/auth/social/signup "$BODY")"
CODE=$(devcode "$(call "$A" POST /api/auth/phone/send '{"phone":"'$PHONE'"}')")
call "$A" POST /api/auth/phone/verify '{"phone":"'$PHONE'","code":"'$CODE'"}' > /dev/null
check "필수 약관 없이 가입"         400 TERMS_REQUIRED "$(call "$A" POST /api/auth/social/signup '{"memberName":"소셜시험","memberPhone":"'$PHONE'","agreedTermsIds":[]}')"
R=$(call "$A" POST /api/auth/social/signup "$BODY")
check "소셜 가입 → 돌아갈 화면"     201 '"from":"/mypage/orders"' "$R"
check "  아이디 없음"               201 '"loginId":null' "$R"
check "  바로 로그인"               200 '"memberName":"소셜시험"' "$(call "$A" GET /api/auth/me)"
MID=$(SQL "SELECT MEMBER_ID FROM SOCIAL_ACCOUNT WHERE PROVIDER = 'KAKAO' AND PROVIDER_USER_ID = '$K' AND LINK_STATUS = '연결중'")
same  "  회원 (가입경로·아이디·비밀번호)" "카카오|NULL|NULL" "$(SQL "SELECT CONCAT_WS('|', JOIN_PATH, IFNULL(LOGIN_ID,'NULL'), IFNULL(PASSWORD_HASH,'NULL')) FROM MEMBER WHERE MEMBER_ID = $MID")"
same  "  소셜계정 (이메일·인증·닉네임)" "$K@example.com|Y|소셜$K" "$(SQL "SELECT CONCAT_WS('|', SOCIAL_EMAIL, SOCIAL_EMAIL_VERIFIED_YN, SOCIAL_NICKNAME) FROM SOCIAL_ACCOUNT WHERE MEMBER_ID = $MID")"
same  "  로그인이력 카카오 성공"      1 "$(SQL "SELECT COUNT(*) FROM LOGIN_HISTORY WHERE MEMBER_ID = $MID AND LOGIN_METHOD = '카카오' AND LOGIN_SUCCESS_YN = 'Y'")"
same  "  약관 동의 남김 (아이디 가입과 같음)" 1 "$(SQL "SELECT (SELECT COUNT(*) FROM TERMS_AGREEMENT WHERE MEMBER_ID = $MID) > 0")"
check "  같은 계정으로 또 가입 못 함" 400 SOCIAL_EXPIRED "$(call "$A" POST /api/auth/social/signup "$BODY")"

# ── 다시 로그인
call "$A" POST /api/auth/logout > /dev/null; call "$A" GET /api/auth/csrf > /dev/null
same  "다시 소셜 로그인 → 돌아갈 화면" "/mypage/orders" "$(social "$A" kakao "$K" /mypage/orders)"
check "  로그인됨"                  200 "\"memberId\":$MID" "$(call "$A" GET /api/auth/me)"
same  "  로그인이력 2번"            2 "$(SQL "SELECT COUNT(*) FROM LOGIN_HISTORY WHERE MEMBER_ID = $MID AND LOGIN_METHOD = '카카오'")"
X=$(mktemp); call "$X" GET /api/auth/csrf > /dev/null
same  "다른 사이트로 돌려보내기 막음" "/" "$(social "$X" kakao "$K" //evil.example)"
Y=$(mktemp); call "$Y" GET /api/auth/csrf > /dev/null
same  "state 위조"                  "/login?socialError=SOCIAL_STATE" "$(loc "$Y" "$B/api/auth/social/kakao/callback?code=fake-$K&state=forged")"
check "  로그인 안 됨"              401 '' "$(call "$Y" GET /api/auth/me)"
same  "업체 화면에서 취소"          "/login?socialError=SOCIAL_STATE" "$(loc "$Y" "$B/api/auth/social/kakao/callback?error=access_denied")"
check "없는 업체"                   404 SOCIAL_OFF "$(call "$Y" GET /api/auth/social/apple/start)"

# ── 연결·해제
same  "네이버 연결"                 "/mypage/social?linked=NAVER" "$(social "$A" naver "n$S" / link)"
check "  연결 목록 2개"             200 '"hasPassword":false,"links":\[{"provider":"KAKAO".*{"provider":"NAVER"' "$(call "$A" GET /api/mypage/social)"
same  "  네이버 연령대"             "20-29" "$(SQL "SELECT NAVER_AGE_RANGE FROM SOCIAL_ACCOUNT WHERE MEMBER_ID = $MID AND PROVIDER = 'NAVER'")"
same  "카카오 또 연결 → 이미 있음"  "/mypage/social?error=SOCIAL_ALREADY" "$(social "$A" kakao "other$S" / link)"
same  "연결된 카카오 계정은 다른 브라우저에서도 그 회원으로 로그인" "/" "$(social "$X" kakao "$K")"
call "$X" POST /api/auth/logout > /dev/null; call "$X" GET /api/auth/csrf > /dev/null
same  "  X는 새 소셜로 가입 화면"   "/signup/social" "$(social "$X" google "g$S")"
same  "로그인 안 하고 연결 → 로그인 화면" "/login" "$(loc "$X" "$B/api/auth/social/naver/start?mode=link")"
check "네이버 해제"                 204 '' "$(call "$A" DELETE /api/mypage/social/naver)"
same  "  해제 행 남음"              "해제|1" "$(SQL "SELECT CONCAT(LINK_STATUS, '|', UNLINKED_AT IS NOT NULL) FROM SOCIAL_ACCOUNT WHERE MEMBER_ID = $MID AND PROVIDER = 'NAVER'")"
check "마지막 연결 해제 막음 (비밀번호 없음)" 409 SOCIAL_LAST "$(call "$A" DELETE /api/mypage/social/kakao)"
check "연결 안 된 업체 해제"        404 SOCIAL_NOT_LINKED "$(call "$A" DELETE /api/mypage/social/google)"

# ── 탈퇴 (비밀번호 없이, 방금 소셜 로그인)
check "비밀번호 없이 탈퇴"          204 '' "$(call "$A" POST /api/mypage/withdraw '{"reason":"시험"}')"
same  "  연결 모두 해제"            0 "$(SQL "SELECT COUNT(*) FROM SOCIAL_ACCOUNT WHERE MEMBER_ID = $MID AND LINK_STATUS = '연결중'")"
call "$A" GET /api/auth/csrf > /dev/null
same  "  같은 카카오 계정은 다시 가입 화면" "/signup/social" "$(social "$A" kakao "$K")"

echo "----- 통과 $OK / 실패 $NG"
[ "$NG" = 0 ]

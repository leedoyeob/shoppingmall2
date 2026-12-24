#!/bin/bash
# 회원가입·로그인 API 흐름 시험 (2026-12-03). 백엔드가 local 프로필로 떠 있어야 함 (인증번호를 응답 devCode로 받음)
#   cd backend && ./mvnw spring-boot:run -Dspring-boot.run.profiles=local
# 사용법: bash tests/api/auth_smoke.sh [주소]   (기본 http://localhost:8081)
# 가입한 회원은 DB에 남음 (아이디는 실행할 때마다 새로: t + 시각)
B=${1:-http://localhost:8081}
J=$(mktemp); OK=0; NG=0
ID="t$(date +%H%M%S)$RANDOM"; ID=${ID:0:20}
PHONE="010-$(printf %04d $((RANDOM % 10000)))-$(printf %04d $((RANDOM % 10000)))"

xsrf() { awk '$6 == "XSRF-TOKEN" { print $7 }' "$J" | tail -1; }
call() {  # call 방법 경로 [본문] → 줄1 상태, 줄2 본문
  local m=$1 p=$2 d=$3
  # 본문은 파일로: Windows curl은 명령줄 글자를 CP949로 바꿔 한글이 깨짐
  if [ -n "$d" ]; then printf '%s' "$d" > "$J.body"
    curl -s -b "$J" -c "$J" -X "$m" -H "Content-Type: application/json; charset=UTF-8" -H "X-XSRF-TOKEN: $(xsrf)" --data-binary "@$J.body" -w '\n%{http_code}' "$B$p"
  else curl -s -b "$J" -c "$J" -X "$m" -H "X-XSRF-TOKEN: $(xsrf)" -w '\n%{http_code}' "$B$p"; fi
}
check() {  # check 이름 기대상태 기대글자 실제출력
  local name=$1 want=$2 grepfor=$3 out=$4
  local code=$(echo "$out" | tail -1) body=$(echo "$out" | sed '$d')
  if [ "$code" = "$want" ] && echo "$body" | grep -q -- "$grepfor"; then OK=$((OK+1)); echo "OK  $name"
  else NG=$((NG+1)); echo "NG  $name  (상태 $code, 기대 $want/$grepfor) $body"; fi
}

check "CSRF 쿠키 받기"            200 headerName "$(call GET /api/auth/csrf)"
check "CSRF 없이 POST는 막힘"      403 FORBIDDEN  "$(curl -s -X POST -H 'Content-Type: application/json' -d '{}' -w '\n%{http_code}' $B/api/auth/login)"
check "로그인 전 /me는 401"        401 LOGIN_REQUIRED "$(call GET /api/auth/me)"
check "가입 약관 목록"             200 이용약관   "$(call GET /api/terms/signup)"
TERMS=$(curl -s "$B/api/terms/signup" | grep -o '"termsId":[0-9]*' | cut -d: -f2 | paste -sd, -)
REQ=$(curl -s "$B/api/terms/signup" | grep -o '"termsId":[0-9]*,"termsType":"[^"]*","termsVersion":[0-9]*,"requiredYn":"Y"' | grep -o '"termsId":[0-9]*' | cut -d: -f2 | paste -sd, -)
check "아이디 사용 가능"           200 '"available":true' "$(call GET "/api/members/login-id-available?loginId=$ID")"

BODY='{"loginId":"'$ID'","password":"shop-test-77","memberName":"시험","memberPhone":"'$PHONE'","agreedTermsIds":['$TERMS']}'
check "휴대폰 인증 없이 가입"       400 PHONE_NOT_VERIFIED "$(call POST /api/members "$BODY")"
SEND=$(call POST /api/auth/phone/send '{"phone":"'${PHONE//-/}'"}')
check "인증번호 보내기"            200 devCode "$SEND"
CODE=$(echo "$SEND" | grep -o '"devCode":"[0-9]*"' | grep -o '[0-9]\{6\}')
check "틀린 인증번호"              400 PHONE_CODE_WRONG "$(call POST /api/auth/phone/verify '{"phone":"'$PHONE'","code":"000000"}')"
check "맞는 인증번호"              200 '"verified":true' "$(call POST /api/auth/phone/verify '{"phone":"'$PHONE'","code":"'$CODE'"}')"
check "비밀번호 규칙 (숫자 없음)"   400 VALIDATION "$(call POST /api/members '{"loginId":"'$ID'","password":"abcdefgh","memberName":"시험","memberPhone":"'$PHONE'","agreedTermsIds":['$TERMS']}')"
check "흔한 비밀번호 막힘"         400 PASSWORD_COMMON "$(call POST /api/members '{"loginId":"'$ID'","password":"Password1","memberName":"시험","memberPhone":"'$PHONE'","agreedTermsIds":['$TERMS']}')"
check "아이디가 든 비밀번호 막힘"    400 PASSWORD_COMMON "$(call POST /api/members '{"loginId":"'$ID'","password":"'$ID'-9x","memberName":"시험","memberPhone":"'$PHONE'","agreedTermsIds":['$TERMS']}')"
check "필수 약관 안 함"            400 TERMS_REQUIRED "$(call POST /api/members '{"loginId":"'$ID'","password":"shop-test-77","memberName":"시험","memberPhone":"'$PHONE'","agreedTermsIds":[]}')"
check "가입"                      201 memberId "$(call POST /api/members "$BODY")"
check "같은 세션으로 또 가입 (인증 다시 필요)" 400 PHONE_NOT_VERIFIED "$(call POST /api/members "$BODY")"
check "아이디 이제 사용 중"        200 '"available":false' "$(call GET "/api/members/login-id-available?loginId=$ID")"

# 같은 아이디로 다른 사람이 가입 → DB UNIQUE(UQ_MEMBER_LOGIN)가 막음
CODE2=$(call POST /api/auth/phone/send '{"phone":"'$PHONE'"}' | grep -o '"devCode":"[0-9]*"' | grep -o '[0-9]\{6\}')
call POST /api/auth/phone/verify '{"phone":"'$PHONE'","code":"'$CODE2'"}' > /dev/null
check "아이디 중복 → DB가 막음"     409 '"code":"LOGIN_ID_TAKEN"' "$(call POST /api/members "$BODY")"

check "로그인"                    200 '"gradeName"' "$(call POST /api/auth/login '{"loginId":"'$ID'","password":"shop-test-77"}')"
check "/me 로그인 상태"           200 "\"loginId\":\"$ID\"" "$(call GET /api/auth/me)"
check "로그아웃"                  204 '' "$(call POST /api/auth/logout)"
check "로그아웃 뒤 /me 401"        401 LOGIN_REQUIRED "$(call GET /api/auth/me)"
call GET /api/auth/csrf > /dev/null   # 로그아웃으로 세션이 바뀌어 새 토큰

check "없는 아이디"               401 LOGIN_FAILED "$(call POST /api/auth/login '{"loginId":"nobody'$RANDOM$RANDOM'","password":"shop-test-77"}')"
for i in 1 2 3 4; do
  check "비밀번호 틀림 $i (몇 번째인지 안 알려 줌)" 401 'LOGIN_FAILED.*맞지 않습니다."}' "$(call POST /api/auth/login '{"loginId":"'$ID'","password":"wrong999"}')"
done
check "비밀번호 틀림 5 → 잠김"     401 LOGIN_LOCKED "$(call POST /api/auth/login '{"loginId":"'$ID'","password":"wrong999"}')"
check "잠긴 뒤 맞는 비밀번호도 막힘" 401 LOGIN_LOCKED "$(call POST /api/auth/login '{"loginId":"'$ID'","password":"shop-test-77"}')"

echo "ID=$ID"
echo "결과: 통과 $OK, 실패 $NG"
rm -f "$J" "$J.body"
[ $NG -eq 0 ]

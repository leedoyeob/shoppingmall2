#!/bin/bash
# web/ 휴면 해제 + 소셜 로그인(데모 업체)·가입·연결·해제·탈퇴 시험 (user4·user5)
# 사용법: bash tests/web/social.sh   (web/ 8090, DB shopweb, SOCIAL_FAKE=true·PHONE_EXPOSE_CODE=true 기본값)
export MSYS_NO_PATHCONV=1
W=http://localhost:8090; OK=0; NG=0
new() { J=$(cygpath -m "$(mktemp)"); }
u() { printf '%s' "$1" | perl -pe 's/([^A-Za-z0-9_.~-])/sprintf("%%%02X",ord $1)/ge'; }
tok() { curl -s -b $J -c $J "$W$1" | grep -o 'name="_csrf" value="[^"]*"' | head -1 | sed 's/.*value="//;s/"//'; }
page() { curl -s -b $J -c $J "$W$1"; }
post() { local p=$1; shift; curl -s -b $J -c $J -o /dev/null -w '%{http_code} %{redirect_url}' "$@" "$W$p"; }
go() { curl -s -b $J -c $J -o /dev/null -L -w '%{url_effective}' "$W$1"; }   # 따라가서 마지막 주소
goflash() { curl -s -b $J -c $J -L "$W$1" | grep -o 'class="flash [a-z]*"[^>]*>[^<]*' | head -1 | sed 's/.*>//'; }   # 따라간 화면의 안내 문장
flash() { page "$1" | grep -o 'class="flash [a-z]*"[^>]*>[^<]*' | head -1 | sed 's/.*>//'; }
code() { echo "$1" | grep -o '인증번호 [0-9]\{6\}' | grep -o '[0-9]\{6\}'; }
ok() { if echo "$2" | grep -q -- "$3"; then OK=$((OK+1)); echo "OK  $1"; else NG=$((NG+1)); echo "NG  $1 → [$2] (기대 $3)"; fi; }
SQL() { printf "%s" "$1" | docker exec -i mysql84 mysql -uroot -proot -N --default-character-set=utf8mb4 shopweb 2>/dev/null; }
login() { local T=$(tok /login); post /login -d loginId=$1 -d password=${2:-user1234} -d _csrf=$(u $T); }

SQL "UPDATE SOCIAL_ACCOUNT SET LINK_STATUS='해제', UNLINKED_AT=NOW(), UPDATED_BY='TEST' WHERE MEMBER_ID=(SELECT MEMBER_ID FROM MEMBER WHERE LOGIN_ID='user5') AND LINK_STATUS='연결중'"   # 지난 시험이 남긴 연결
echo "── 휴면 해제 (user4)"
SQL "UPDATE MEMBER SET LAST_LOGIN_AT=NOW() - INTERVAL 7 MONTH, MEMBER_STATUS='휴면', DORMANT_AT=NOW(), DORMANT_RELEASED_AT=NULL, UPDATED_BY='TEST' WHERE LOGIN_ID='user4'"
ok "  준비: user4 휴면" "$(SQL "SELECT MEMBER_STATUS FROM MEMBER WHERE LOGIN_ID='user4'")" "휴면"
new; T=$(tok /login)
ok "틀린 비밀번호 → 휴면이라고 안 알려 줌" "$(post /login -d loginId=user4 -d password=wrong1234 -d _csrf=$(u $T); echo; flash '/login?next=%2F')" "맞지 않아요"
ok "휴면 해제 화면은 로그인 없이 못 들어감" "$(post /dormant -X GET)" "/login"
new; ok "맞는 비밀번호 → 휴면 해제 화면" "$(login user4)" "/dormant"
ok "  화면에 아이디" "$(page /dormant | grep -o 'user4 계정은')" "user4"
T=$(tok /dormant)
post /dormant/send -d phone=010-9999-0000 -d _csrf=$(u $T) >/dev/null
C=$(code "$(flash /dormant)")
ok "다른 번호 → 인증번호는 감" "$C" "^[0-9]\{6\}$"
ok "  맞혀도 가입한 번호가 아니면 막힘" "$(post /dormant/release -d code=$C -d _csrf=$(u $T); echo; flash /dormant)" "가입할 때 등록한 휴대폰 번호가 아니에요"
ok "  DB: 실패 이력 + 여전히 휴면" "$(SQL "SELECT CONCAT((SELECT AUTH_SUCCESS_YN FROM AUTH_HISTORY WHERE MEMBER_ID=4 AND AUTH_PURPOSE='휴면해제' ORDER BY AUTH_HISTORY_ID DESC LIMIT 1),'|',MEMBER_STATUS) FROM MEMBER WHERE MEMBER_ID=4")" "N|휴면"
post /dormant/send -d phone=010-4444-5555 -d _csrf=$(u $T) >/dev/null
C=$(code "$(flash /dormant)")
ok "틀린 인증번호 → 1/5" "$(post /dormant/release -d code=000000 -d _csrf=$(u $T); echo; flash /dormant)" "(1/5)"
ok "맞는 번호 → 풀고 로그인" "$(post /dormant/release -d code=$C -d _csrf=$(u $T))" "localhost:8090/$"
ok "  로그인됨 (마이페이지)" "$(post /my -X GET)" "^200"
ok "  DB: 정상 + 해제일시 + 성공 이력 + 로그인 이력" "$(SQL "SELECT CONCAT(MEMBER_STATUS,'|',DORMANT_RELEASED_AT IS NOT NULL,'|',(SELECT AUTH_SUCCESS_YN FROM AUTH_HISTORY WHERE MEMBER_ID=4 AND AUTH_PURPOSE='휴면해제' ORDER BY AUTH_HISTORY_ID DESC LIMIT 1),'|',(SELECT LOGIN_SUCCESS_YN FROM LOGIN_HISTORY WHERE MEMBER_ID=4 ORDER BY LOGIN_HISTORY_ID DESC LIMIT 1)) FROM MEMBER WHERE MEMBER_ID=4")" "정상|1|Y|Y"
ok "정지 회원은 휴면 화면 아님" "$(SQL "UPDATE MEMBER SET MEMBER_STATUS='정지', SUSPEND_START_AT=NOW(), SUSPEND_REASON='시험', UPDATED_BY='TEST' WHERE LOGIN_ID='user5'"; new; login user5; echo; flash '/login?next=%2F')" "정지된 계정"
SQL "UPDATE MEMBER SET MEMBER_STATUS='정상', SUSPEND_START_AT=NULL, SUSPEND_END_AT=NULL, SUSPEND_REASON=NULL, UPDATED_BY='TEST' WHERE LOGIN_ID='user5'"

echo "── 소셜 가입 (데모 카카오)"
F=t$RANDOM$RANDOM; PH=010-8$(printf '%03d' $((RANDOM % 1000)))-$(printf '%04d' $((RANDOM % 10000)))
new
ok "로그인 화면에 소셜 버튼 3개" "$(page /login | grep -c 'class="btn line \(kakao\|naver\|google\)"')" "^3$"
ok "state 없이 callback → 막힘" "$(post "/social/kakao/callback?code=fake-$F&state=x" -X GET; echo; flash /login)" "로그인 요청이 맞지 않거나"
ok "처음 보는 계정 → 가입 화면" "$(go "/social/kakao/start?fakeId=$F&next=/cart")" "/social/signup$"
ok "  업체 이메일·닉네임 채워 둠" "$(page /social/signup | grep -o "$F@example.com" | head -1)" "$F@example.com"
T=$(tok /social/signup)
ok "인증 전 가입 → 막힘" "$(post /social/signup -d name=x -d over14=true -d agreeTerms=true -d agreePrivacy=true -d _csrf=$(u $T); echo; flash /social/signup)" "휴대폰 인증을 해 주세요"
ok "이미 가입한 번호 → 막힘" "$(post /social/signup/phone/send -d phone=010-1111-2222 -d _csrf=$(u $T) >/dev/null; C=$(code "$(flash /social/signup)"); post /social/signup/phone/verify -d code=$C -d _csrf=$(u $T) >/dev/null; post /social/signup -d name=$(u 소셜손님) -d over14=true -d agreeTerms=true -d agreePrivacy=true -d _csrf=$(u $T); echo; flash /social/signup)" "이 휴대전화로 가입한 계정이 있어요"
post /social/signup/phone/reset -d _csrf=$(u $T) >/dev/null
post /social/signup/phone/send -d phone=$PH -d _csrf=$(u $T) >/dev/null
C=$(code "$(flash /social/signup)"); post /social/signup/phone/verify -d code=$C -d _csrf=$(u $T) >/dev/null
ok "필수 약관 빠지면 막힘" "$(post /social/signup -d name=$(u 소셜손님) -d over14=true -d agreeTerms=true -d _csrf=$(u $T); echo; flash /social/signup)" "필수 약관"
ok "가입 → 로그인 + 돌아갈 화면(/cart)" "$(post /social/signup -d name=$(u 소셜손님) -d over14=true -d agreeTerms=true -d agreePrivacy=true -d agreeMarketing=true -d _csrf=$(u $T))" "/cart$"
MID=$(SQL "SELECT MEMBER_ID FROM SOCIAL_ACCOUNT WHERE PROVIDER='KAKAO' AND PROVIDER_USER_ID='$F' AND LINK_STATUS='연결중'")
ok "  DB: 회원 (가입경로 카카오·아이디 없음·휴대폰 인증 Y)" "$(SQL "SELECT CONCAT(JOIN_PATH,'|',IFNULL(LOGIN_ID,'-'),'|',PHONE_VERIFIED_YN,'|',MEMBER_PHONE) FROM MEMBER WHERE MEMBER_ID='$MID'")" "카카오|-|Y|$PH"
ok "  DB: 가입 인증 이력·약관 3건·가입 적립금" "$(SQL "SELECT CONCAT((SELECT COUNT(*) FROM AUTH_HISTORY WHERE MEMBER_ID=$MID AND AUTH_PURPOSE='가입' AND AUTH_SUCCESS_YN='Y'),'|',(SELECT COUNT(*) FROM TERMS_AGREEMENT WHERE MEMBER_ID=$MID),'|',(SELECT TOTAL_POINT FROM MEMBER WHERE MEMBER_ID=$MID) > 0)")" "1|3|1"
ok "  DB: 로그인 이력 = 카카오" "$(SQL "SELECT LOGIN_METHOD FROM LOGIN_HISTORY WHERE MEMBER_ID=$MID ORDER BY LOGIN_HISTORY_ID DESC LIMIT 1")" "카카오"
ok "  정보 수정에 비밀번호 칸 없음" "$(page /my/profile | grep -c 'name="current"')" "^0$"

echo "── 소셜 로그인·연결·해제"
new
ok "같은 카카오 계정 → 바로 로그인" "$(go "/social/kakao/start?fakeId=$F")" "localhost:8090/$"
ok "  로그인됨" "$(post /my -X GET)" "^200"
ok "마이페이지 소셜 연결: 카카오 연결됨" "$(page /my/social | grep -o '연결 안 됨' | wc -l | tr -d ' ')" "^2$"
T=$(tok /my/social)
ok "마지막 연결 해제 → 막힘 (비밀번호 없음)" "$(post /my/social/kakao/unlink -d _csrf=$(u $T); echo; flash /my/social)" "마지막 연결은 해제할 수 없어요"
ok "네이버 연결" "$(go "/social/naver/start?link=1&fakeId=$F")" "/my/social$"
ok "  DB: 네이버 연결 + 연령대" "$(SQL "SELECT CONCAT(LINK_STATUS,'|',NAVER_AGE_RANGE) FROM SOCIAL_ACCOUNT WHERE MEMBER_ID=$MID AND PROVIDER='NAVER'")" "연결중|20-29"
ok "카카오 해제 (네이버가 남음)" "$(post /my/social/kakao/unlink -d _csrf=$(u $T); echo; flash /my/social)" "해제했어요"
ok "  DB: 카카오 해제" "$(SQL "SELECT CONCAT(LINK_STATUS,'|',UNLINKED_AT IS NOT NULL) FROM SOCIAL_ACCOUNT WHERE MEMBER_ID=$MID AND PROVIDER='KAKAO' ORDER BY SOCIAL_ACCOUNT_ID DESC LIMIT 1")" "해제|1"
new; login user5 >/dev/null; ok "user5에 남의 네이버 계정 연결 → 막힘" "$(goflash "/social/naver/start?link=1&fakeId=$F")" "다른 회원에 연결되어 있어요"
ok "user5 구글 연결" "$(goflash "/social/google/start?link=1&fakeId=u5$F")" "구글 계정을 연결했어요"
T=$(tok /my/social)
ok "  비밀번호 있으면 마지막 연결도 해제 가능" "$(post /my/social/google/unlink -d _csrf=$(u $T); echo; flash /my/social)" "해제했어요"

echo "── 휴면 소셜 회원 · 탈퇴"
SQL "UPDATE MEMBER SET JOINED_AT=NOW() - INTERVAL 7 MONTH, LAST_LOGIN_AT=NOW() - INTERVAL 7 MONTH, MEMBER_STATUS='휴면', DORMANT_AT=NOW(), UPDATED_BY='TEST' WHERE MEMBER_ID=$MID"
new
ok "휴면 소셜 회원 → 휴면 해제 화면" "$(go "/social/naver/start?fakeId=$F")" "/dormant$"
T=$(tok /dormant); post /dormant/send -d phone=$PH -d _csrf=$(u $T) >/dev/null; C=$(code "$(flash /dormant)")
ok "  풀고 로그인" "$(post /dormant/release -d code=$C -d _csrf=$(u $T))" "localhost:8090/$"
ok "  DB: 로그인 이력 = 네이버" "$(SQL "SELECT LOGIN_METHOD FROM LOGIN_HISTORY WHERE MEMBER_ID=$MID ORDER BY LOGIN_HISTORY_ID DESC LIMIT 1")" "네이버"
ok "탈퇴 화면: 비밀번호 칸 대신 안내" "$(page /my/withdraw | grep -c 'name="password"')" "^0$"
SQL "UPDATE MEMBER SET MEMBER_STATUS='정상', UPDATED_BY='TEST' WHERE MEMBER_ID=$MID AND MEMBER_STATUS<>'정상'"
new; go "/social/naver/start?fakeId=$F" >/dev/null
T=$(tok /my/withdraw)
ok "방금 소셜 로그인 → 탈퇴 됨" "$(post /my/withdraw -d confirm=true -d _csrf=$(u $T))" "localhost:8090/$"
ok "  DB: 탈퇴 + 소셜 연결 모두 해제" "$(SQL "SELECT CONCAT(MEMBER_STATUS,'|',(SELECT COUNT(*) FROM SOCIAL_ACCOUNT WHERE MEMBER_ID=$MID AND LINK_STATUS='연결중')) FROM MEMBER WHERE MEMBER_ID=$MID")" "탈퇴|0"

echo "결과: 통과 $OK, 실패 $NG"; [ $NG -eq 0 ]

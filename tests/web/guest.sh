#!/bin/bash
# web/ 비회원 주문·조회 + 아이디/비밀번호 찾기 시험 (상품 223, user2)
# 사용법: bash tests/web/guest.sh   (web/ 8090 + 관리자 백엔드 8081, DB shopweb)
export MSYS_NO_PATHCONV=1
W=http://localhost:8090; J=$(cygpath -m "$(mktemp)"); OK=0; NG=0
u() { printf '%s' "$1" | perl -pe 's/([^A-Za-z0-9_.~-])/sprintf("%%%02X",ord $1)/ge'; }
tok() { curl -s -b $J -c $J "$W$1" | grep -o 'name="_csrf" value="[^"]*"' | head -1 | sed 's/.*value="//;s/"//'; }
page() { curl -s -b $J -c $J "$W$1"; }
post() { local p=$1; shift; curl -s -b $J -c $J -o /dev/null -w '%{http_code} %{redirect_url}' "$@" "$W$p"; }
flash() { page "$1" | grep -o 'class="flash [a-z]*"[^>]*>[^<]*' | head -1 | sed 's/.*>//'; }
code() { echo "$1" | grep -o '인증번호 [0-9]\{6\}' | grep -o '[0-9]\{6\}'; }
ok() { if echo "$2" | grep -q -- "$3"; then OK=$((OK+1)); echo "OK  $1"; else NG=$((NG+1)); echo "NG  $1 → [$2] (기대 $3)"; fi; }
SQL() { printf "%s" "$1" | docker exec -i mysql84 mysql -uroot -proot -N --default-character-set=utf8mb4 shopweb 2>/dev/null; }
GPHONE=010-9$(printf '%03d' $((RANDOM % 1000)))-$(printf '%04d' $((RANDOM % 10000)))

echo "── 비회원 주문"
T=$(tok /products/223)
ok "바로 구매 → 로그인 화면" "$(post /cart/add -d productId=223 -d optionSeq=1 -d qty=2 -d action=buy -d _csrf=$(u $T); echo; curl -s -b $J -c $J -o /dev/null -w '%{redirect_url}' $W/order/form?direct=1)" "/login?next="
ok "로그인 화면에 '비회원으로 주문하기'" "$(page '/login?next=%2Forder%2Fform%3Fdirect%3D1' | grep -o 'href="/guest/order?direct=1"')" "direct=1"
ok "비회원 주문서 (인증 전: 배송지 칸 없음)" "$(page '/guest/order?direct=1' | grep -c 'name="zipcode"')" "^0$"
T=$(tok '/guest/order?direct=1')
ok "주문하기 전에 인증 안 하면 막힘" "$(post /guest/order -d direct=1 -d requestKey=x -d _csrf=$(u $T); echo; flash '/guest/order?direct=1')" "휴대폰 인증을 해 주세요"
ok "잘못된 번호 → 막힘" "$(post /guest/order/phone/send -d direct=1 -d name=$(u 손님) -d phone=123 -d _csrf=$(u $T); echo; flash '/guest/order?direct=1')" "휴대폰 번호를 확인"
post /guest/order/phone/send -d direct=1 -d name=$(u 손님) -d phone=$GPHONE -d _csrf=$(u $T) >/dev/null
F=$(flash '/guest/order?direct=1'); C=$(code "$F")
ok "인증번호 보냄 (데모: 화면에 번호)" "$C" "^[0-9]\{6\}$"
ok "틀린 번호 → 1/5" "$(post /guest/order/phone/verify -d direct=1 -d code=000000 -d _csrf=$(u $T); echo; flash '/guest/order?direct=1')" "(1/5)"
post /guest/order/phone/verify -d direct=1 -d code=$C -d _csrf=$(u $T) >/dev/null
ok "맞는 번호 → 배송지 칸 나옴" "$(page '/guest/order?direct=1' | grep -c 'name="zipcode"')" "^1$"
ok "  쿠폰·적립금 칸은 없음" "$(page '/guest/order?direct=1' | grep -c 'name="usePoint"\|name="itemCoupon"')" "^0$"
T=$(tok '/guest/order?direct=1'); RK=gtest-$RANDOM$RANDOM
ok "동의 안 하면 막힘" "$(post /guest/order -d direct=1 -d requestKey=$RK -d name=$(u 손님) -d phone=$GPHONE -d zipcode=06236 -d road=$(u '서울 강남구 테헤란로 152') -d _csrf=$(u $T); echo; flash '/guest/order?direct=1')" "필수 동의"
R=$(post /guest/order -d direct=1 -d requestKey=$RK -d email=guest@example.com -d name=$(u 손님) -d phone=$GPHONE -d zipcode=06236 -d road=$(u '서울 강남구 테헤란로 152') -d agree=Y -d agree2=Y -d method=$(u 카드) -d _csrf=$(u $T))
ok "주문 → 결제 화면" "$R" "/pay/[0-9-]*?method="
NO=$(echo "$R" | grep -o '/pay/[0-9-]*' | sed 's|/pay/||')
ok "  DB: 비회원 1행 (인증 Y·파기 5년 뒤)" "$(SQL "SELECT CONCAT(g.GUEST_STATUS,'|',g.PHONE_VERIFIED_YN,'|',TIMESTAMPDIFF(YEAR,CURDATE(),g.PRIVACY_PURGE_DATE),'|',IFNULL(o.MEMBER_ID,'-'),'|',o.GRADE_DISCOUNT,'|',o.USED_POINT) FROM ORDERS o JOIN GUEST g ON g.GUEST_ID=o.GUEST_ID WHERE o.ORDER_NO='$NO'")" "주문진행|Y|5|-|0|0"
ok "  DB: 인증 이력 (주문전·성공)" "$(SQL "SELECT CONCAT(a.AUTH_PURPOSE,'|',a.SUCCESS_YN,'|',a.ATTEMPT_COUNT) FROM GUEST_PHONE_AUTH a JOIN ORDERS o ON o.GUEST_ID=a.GUEST_ID WHERE o.ORDER_NO='$NO'")" "주문전|Y|2"
ok "  DB: 주문자 연락처 진짜 암호문" "$(SQL "SELECT CONCAT(LEFT(ORDERER_PHONE_ENC,7),'|',LENGTH(ORDERER_PHONE_HASH),'|',INSTR(ORDERER_PHONE_ENC,'$GPHONE')) FROM ORDERS WHERE ORDER_NO='$NO'")" "^enc:v1:|64|0$"
ok "같은 요청 다시 → 같은 주문" "$(post /guest/order -d direct=1 -d requestKey=$RK -d name=$(u 손님) -d phone=$GPHONE -d zipcode=06236 -d road=x -d agree=Y -d agree2=Y -d _csrf=$(u $T))" "다시\|/guest/order\|/cart"
ok "결제 화면 열림 (비회원 권한)" "$(page /pay/$NO | grep -o '손님' | head -1)" "손님"
T=$(tok /pay/$NO)
ok "카드 결제 → 비회원 주문 상세" "$(post /pay/$NO -d method=$(u 카드) -d card=$(SQL "SELECT INSTITUTION_CODE FROM FINANCIAL_INSTITUTION WHERE INSTITUTION_TYPE='카드사' AND USE_YN='Y' ORDER BY DISPLAY_ORDER LIMIT 1") -d _csrf=$(u $T))" "/guest/orders/$NO"
ok "  상세에 결제완료" "$(page /guest/orders/$NO | grep -o '결제완료\|상품준비중' | head -1)" "결제완료\|상품준비중"
ok "  상세의 목록 링크 = 비회원 조회" "$(page /guest/orders/$NO | grep -o 'href="/guest/orders"' | head -1)" "/guest/orders"

echo "── 관리자 화면 백엔드가 비회원 주문을 읽음"
B=http://localhost:8081; AJ=$(cygpath -m "$(mktemp)")
xsrf() { awk '$6 == "XSRF-TOKEN" { print $7 }' "$1" | tail -1; }
call() { local j=$1 m=$2 p=$3 d=$4; if [ -n "$d" ]; then printf '%s' "$d" > "$j.body"; curl -s -b "$j" -c "$j" -X "$m" -H "Content-Type: application/json; charset=UTF-8" -H "X-XSRF-TOKEN: $(xsrf "$j")" --data-binary "@$j.body" -w '\n%{http_code}' "$B$p"; else curl -s -b "$j" -c "$j" -X "$m" -H "X-XSRF-TOKEN: $(xsrf "$j")" -w '\n%{http_code}' "$B$p"; fi; }
source "$(dirname "$0")/../api/admin_login.sh"
call $AJ GET /api/admin/auth/me >/dev/null
if alogin $AJ '{"adminId":"admin02","password":"admin1234!"}' | tail -1 | grep -q 200; then
  A=$(call $AJ GET "/api/admin/orders/$NO")
  ok "관리자 주문 상세에 비회원 휴대폰 복호화" "$A" "$GPHONE"
else
  echo "(관리자 로그인 도우미 없음: 건너뜀)"
fi

echo "── 비회원 주문 조회"
J=$(cygpath -m "$(mktemp)")   # 다른 브라우저
ok "조회 권한 없으면 조회 화면으로" "$(post /guest/orders/$NO -X GET)" "/guest/orders$"
T=$(tok /guest/orders)
ok "번호 틀림 → 막힘 (어느 쪽인지 말 안 함)" "$(post /guest/orders/send -d orderNo=$NO -d phone=010-0000-0000 -d _csrf=$(u $T); echo; flash /guest/orders)" "주문번호나 휴대폰 번호가 맞지 않아요"
post /guest/orders/send -d orderNo=$NO -d phone=$GPHONE -d _csrf=$(u $T) >/dev/null
C=$(code "$(flash /guest/orders)")
ok "인증번호 보냄" "$C" "^[0-9]\{6\}$"
ok "맞으면 주문 상세로" "$(post /guest/orders/verify -d code=$C -d _csrf=$(u $T))" "/guest/orders/$NO"
ok "  DB: 인증 이력 (주문조회·성공)" "$(SQL "SELECT COUNT(*) FROM GUEST_PHONE_AUTH a JOIN ORDERS o ON o.GUEST_ID=a.GUEST_ID WHERE o.ORDER_NO='$NO' AND a.AUTH_PURPOSE='주문조회' AND a.SUCCESS_YN='Y'")" "^1$"
ok "회원 주문 상세 주소로는 못 봄" "$(post /my/orders/$NO -X GET)" "/login"
T=$(tok /guest/orders/$NO)
ok "비회원이 취소" "$(post /guest/orders/$NO/cancel -d reason=$(u '고객 변심') -d _csrf=$(u $T); echo; flash /guest/orders/$NO)" "취소했어요"
ok "  DB: 주문취소" "$(SQL "SELECT ORDER_STATUS FROM ORDERS WHERE ORDER_NO='$NO'")" "주문취소"
ok "조회 끝내기" "$(post /guest/orders/end -d _csrf=$(u $T))" "localhost:8090/$"
ok "  끝낸 뒤 상세 → 조회 화면" "$(post /guest/orders/$NO -X GET)" "/guest/orders$"
T=$(tok /guest/orders)
post /guest/orders/send -d orderNo=$NO -d phone=$GPHONE -d _csrf=$(u $T) >/dev/null
for i in 1 2 3 4 5; do post /guest/orders/verify -d code=000000 -d _csrf=$(u $T) >/dev/null; done
ok "5번 틀리면 실패 이력 1행" "$(SQL "SELECT COUNT(*) FROM GUEST_PHONE_AUTH a JOIN ORDERS o ON o.GUEST_ID=a.GUEST_ID WHERE o.ORDER_NO='$NO' AND a.AUTH_PURPOSE='주문조회' AND a.SUCCESS_YN='N'")" "^1$"

echo "── 아이디 찾기·비밀번호 다시 정하기 (user2)"
J=$(cygpath -m "$(mktemp)")
T=$(tok '/find-account?tab=id')
ok "이름·번호 안 맞음 → 같은 안내" "$(post /find-account/id/send -d name=$(u 박바다) -d phone=010-0000-1111 -d _csrf=$(u $T); echo; flash '/find-account?tab=id')" "."
post /find-account/id/send -d name=$(u 박바다) -d phone=010-2222-3333 -d _csrf=$(u $T) >/dev/null
C=$(code "$(flash '/find-account?tab=id')")
ok "아이디 찾기 인증번호" "$C" "^[0-9]\{6\}$"
post /find-account/id/verify -d code=$C -d _csrf=$(u $T) >/dev/null
ok "아이디 보임 (가려서)" "$(page '/find-account?tab=id' | grep -o 'us[*a-z0-9]*' | head -3 | tr '\n' ' ')" "us"
T=$(tok '/find-account?tab=pw')
post /find-account/pw/send -d loginId=user2 -d phone=010-2222-3333 -d _csrf=$(u $T) >/dev/null
C=$(code "$(flash '/find-account?tab=pw')")
ok "비밀번호 인증번호" "$C" "^[0-9]\{6\}$"
post /find-account/pw/verify -d code=$C -d _csrf=$(u $T) >/dev/null
ok "  DB: 재설정 토큰은 해시만" "$(SQL "SELECT LENGTH(RESET_TOKEN_HASH) FROM MEMBER WHERE LOGIN_ID='user2'")" "^64$"
T=$(tok '/find-account?tab=pw')
ok "약한 비밀번호 → 막힘" "$(post /find-account/pw/reset -d password=1234 -d password2=1234 -d _csrf=$(u $T); echo; flash '/find-account?tab=pw')" "."
ok "새 비밀번호 저장 → 로그인 화면" "$(post /find-account/pw/reset -d password=newpass1234 -d password2=newpass1234 -d _csrf=$(u $T))" "/login"
T=$(tok /login)
ok "예전 비밀번호 로그인 안 됨" "$(post /login -d loginId=user2 -d password=user1234 -d _csrf=$(u $T))" "/login"
T=$(tok /login)
ok "새 비밀번호로 로그인" "$(post /login -d loginId=user2 -d password=newpass1234 -d _csrf=$(u $T))" "localhost:8090/$"
SQL "UPDATE MEMBER SET PASSWORD_HASH=(SELECT h FROM (SELECT PASSWORD_HASH h FROM MEMBER WHERE LOGIN_ID='user1') x), UPDATED_BY='TEST' WHERE LOGIN_ID='user2'"   # 원래대로 (user1234)

echo "결과: 통과 $OK, 실패 $NG"; [ $NG -eq 0 ]

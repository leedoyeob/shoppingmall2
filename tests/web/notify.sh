#!/bin/bash
# web/ 알림함·재입고 알림·안내 페이지 시험 (user1, 품절 상품 219)
# 사용법: bash tests/web/notify.sh   (web/ 8090, DB shopweb)
export MSYS_NO_PATHCONV=1
W=http://localhost:8090; J=$(cygpath -m "$(mktemp)"); OK=0; NG=0
u() { printf '%s' "$1" | perl -pe 's/([^A-Za-z0-9_.~-])/sprintf("%%%02X",ord $1)/ge'; }
tok() { curl -s -b $J -c $J "$W$1" | grep -o 'name="_csrf" value="[^"]*"' | head -1 | sed 's/.*value="//;s/"//'; }
page() { curl -s -b $J -c $J "$W$1"; }
post() { local p=$1; shift; curl -s -b $J -c $J -o /dev/null -w '%{http_code} %{redirect_url}' "$@" "$W$p"; }
flash() { page "$1" | grep -o 'class="flash [a-z]*"[^>]*>[^<]*' | head -1 | sed 's/.*>//'; }
ok() { if echo "$2" | grep -q -- "$3"; then OK=$((OK+1)); echo "OK  $1"; else NG=$((NG+1)); echo "NG  $1 → [$2] (기대 $3)"; fi; }
SQL() { printf "%s" "$1" | docker exec -i mysql84 mysql -uroot -proot -N --default-character-set=utf8mb4 shopweb 2>/dev/null; }
UID1=$(SQL "SELECT MEMBER_ID FROM MEMBER WHERE LOGIN_ID='user1'")
SQL "UPDATE INTEREST SET ALERT_STATUS='취소', UPDATED_BY='TEST' WHERE MEMBER_ID=$UID1 AND INTEREST_TYPE='재입고알림' AND ALERT_STATUS='대기'"

echo "── 안내 페이지 (로그인 없이)"
ok "배송 안내: 기본 배송비·무료 기준" "$(page /guide/shipping | grep -o '[0-9,]*원 이상 구매하면 무료' | head -1)" "원 이상 구매하면 무료"
ok "  추가 배송비 지역 표" "$(page /guide/shipping | grep -c '<td class="num">')" "[1-9]"
ok "제주 우편번호 조회" "$(page '/guide/shipping?zip=63309' | grep -o '</span><b>[0-9,]*원</b>' | head -1)" "<b>[1-9]"
ok "서울 우편번호 → 추가 없음" "$(page '/guide/shipping?zip=06236' | grep -o '추가 배송비가 없는 지역')" "없는 지역"
ok "잘못된 우편번호 → 안내" "$(page '/guide/shipping?zip=12' | grep -o '우편번호 5자리를 넣어 주세요')" "5자리"
ok "등급 혜택: 사용 등급 모두" "$(page /guide/grades | grep -c '<td><b>')" "^$(SQL "SELECT COUNT(*) FROM MEMBER_GRADE WHERE GRADE_STATUS='사용'")$"
ok "약관: 종류 탭 4개" "$(page /terms | grep -o 'href="/terms?type=%[^"]*"' | sort -u | wc -l | tr -d ' ')" "^4$"
ok "약관: 주문 전 확인 사항" "$(page "/terms?type=$(u 주문고지)" | grep -o 'class="seg"\|v[0-9]* · [0-9-]* 시행' | tail -1)" "시행"
ok "없는 약관 종류 → 이용약관" "$(page '/terms?type=zzz' | grep -o 'href="/terms?type=[^"]*" class="on"' | head -1)" "type="
ok "푸터에 안내·비회원 조회 링크" "$(page / | grep -o 'href="/guide/shipping"\|href="/guide/grades"\|href="/guest/orders"' | sort -u | wc -l | tr -d ' ')" "^3$"

echo "── 재입고 알림"
T=$(tok /products/219)
ok "로그인 안 하고 신청 → 로그인" "$(post /restock/219 -d optionSeq=1 -d _csrf=$(u $T))" "/login?next=%2Fproducts%2F219"
T=$(tok /login); post /login -d loginId=user1 -d password=user1234 -d _csrf=$(u $T) >/dev/null
ok "품절 상품 화면에 재입고 버튼 준비" "$(page /products/219 | grep -o 'id="restockForm"')" "restockForm"
T=$(tok /products/219)
ok "품절 옵션 신청" "$(post /restock/219 -d optionSeq=1 -d _csrf=$(u $T); echo; flash /products/219)" "문자로 알려 드릴게요"
ok "  DB: 대기 1건" "$(SQL "SELECT COUNT(*) FROM INTEREST WHERE MEMBER_ID=$UID1 AND PRODUCT_ID=219 AND OPTION_SEQ=1 AND INTEREST_TYPE='재입고알림' AND ALERT_STATUS='대기'")" "^1$"
ok "같은 옵션 다시 → 이미 신청" "$(post /restock/219 -d optionSeq=1 -d _csrf=$(u $T); echo; flash /products/219)" "이미 신청"
ok "  DB: 여전히 1건" "$(SQL "SELECT COUNT(*) FROM INTEREST WHERE MEMBER_ID=$UID1 AND PRODUCT_ID=219 AND OPTION_SEQ=1 AND ALERT_STATUS='대기'")" "^1$"
ok "  상품 화면이 신청한 옵션을 앎" "$(page /products/219 | grep -o 'waits = \[[0-9, ]*\]')" "\[1\]"
ok "살 수 있는 옵션 → 막힘" "$(post /restock/223 -d optionSeq=1 -d _csrf=$(u $T); echo; flash /products/223)" "지금 살 수 있는"
ok "없는 옵션 → 막힘" "$(post /restock/219 -d optionSeq=99 -d _csrf=$(u $T); echo; flash /products/219)" "판매하지 않는"
ok "알림함에 재입고 1건" "$(page /my/notifications | grep -c '기다리는 중')" "^1$"
IID=$(SQL "SELECT INTEREST_ID FROM INTEREST WHERE MEMBER_ID=$UID1 AND PRODUCT_ID=219 AND OPTION_SEQ=1 AND ALERT_STATUS='대기'")
OTHER=$(SQL "SELECT IFNULL(MIN(INTEREST_ID), 999999) FROM INTEREST WHERE MEMBER_ID<>$UID1")
T=$(tok /my/notifications)
ok "남의 신청 취소 → 막힘" "$(post /my/restock/${OTHER:-999999}/cancel -d _csrf=$(u $T); echo; flash /my/notifications)" "기다리는 재입고 알림이 아니에요"
ok "내 신청 취소" "$(post /my/restock/$IID/cancel -d _csrf=$(u $T); echo; flash /my/notifications)" "취소했어요"
ok "  DB: 취소" "$(SQL "SELECT ALERT_STATUS FROM INTEREST WHERE INTEREST_ID=$IID")" "취소"

echo "── 받은 알림"
N=$(SQL "SELECT COUNT(*) FROM NOTIFICATION N WHERE N.MEMBER_ID=$UID1 AND NOT EXISTS (SELECT 1 FROM NOTIFICATION R WHERE R.RETRY_OF_ID=N.NOTIFICATION_ID) AND N.SENT_BODY<>'(파기)'")
ok "알림함에 내 알림 수 ($N)" "$(page /my/notifications | grep -c '<div class="body"')" "^$N$"
ok "마이페이지 메뉴에 알림함" "$(page /my | grep -o 'href="/my/notifications"')" "notifications"
J2=$J; J=$(cygpath -m "$(mktemp)")
ok "로그인 안 하면 알림함 → 로그인" "$(post /my/notifications -X GET)" "/login"
J=$J2

echo "결과: 통과 $OK, 실패 $NG"; [ $NG -eq 0 ]

#!/bin/bash
# web/ 후기·찜·문의 시험 (user2, 구매확정 줄 20261127-000002/1 상품 103)
# 사용법: bash tests/web/community.sh   (web/ 8090 + 백엔드 8081, DB shopweb)
export MSYS_NO_PATHCONV=1   # back=/my/wishes 같은 값을 Git Bash가 Windows 경로로 바꾸지 않게
W=http://localhost:8090; S=$(cd "$(dirname "$0")/fixtures" && pwd -W 2>/dev/null || pwd); J=$(cygpath -m "$(mktemp)"); OK=0; NG=0
u() { printf '%s' "$1" | perl -pe 's/([^A-Za-z0-9_.~-])/sprintf("%%%02X",ord $1)/ge'; }
tok() { curl -s -b $J -c $J "$W$1" | grep -o 'name="_csrf" value="[^"]*"' | head -1 | sed 's/.*value="//;s/"//'; }
page() { curl -s -b $J -c $J "$W$1"; }
post() { local p=$1; shift; curl -s -b $J -c $J -o /dev/null -w '%{http_code} %{redirect_url}' "$@" "$W$p"; }
flash() { page "$1" | grep -o 'class="flash [a-z]*"[^>]*>[^<]*' | head -1 | sed 's/.*>//'; }
ok() { if echo "$2" | grep -q -- "$3"; then OK=$((OK+1)); echo "OK  $1"; else NG=$((NG+1)); echo "NG  $1 → [$2] (기대 $3)"; fi; }
SQL() { printf "%s" "$1" | docker exec -i mysql84 mysql -uroot -proot -N --default-character-set=utf8mb4 shopweb 2>/dev/null; }
SQL "DELETE FROM REVIEW WHERE ORDER_NO='20261127-000002'; DELETE FROM INTEREST WHERE MEMBER_ID=(SELECT MEMBER_ID FROM MEMBER WHERE LOGIN_ID='user2') AND PRODUCT_ID=223; DELETE FROM CONSULTATION WHERE CREATED_BY='user2';"

ok "로그인 안 하고 찜 → 로그인 화면" "$(post /wish/223 -d _csrf=$(u $(tok /products/223)))" "/login?next=%2Fproducts%2F223"
T=$(tok /login); post /login -d loginId=user2 -d password=user1234 -d _csrf=$(u $T) >/dev/null
T=$(tok /products/223)
ok "찜하기" "$(post /wish/223 -d _csrf=$(u $T))" "/products/223"
ok "상품 화면에 찜한 하트" "$(page /products/223 | grep -o 'wish on')" "wish on"
ok "찜 목록에 보임" "$(page /my/wishes | grep -c 'products/223')" "[1-9]"
ok "찜 목록에서 빼기" "$(post /wish/223 -d back=/my/wishes -d _csrf=$(u $T))" "/my/wishes"
ok "찜 목록 비었음" "$(page /my/wishes | grep -o '찜한 상품이 없어요')" "없어요"
ok "남의 사이트 주소로 돌아가기 막힘" "$(post /wish/223 -d back=//evil.com -d _csrf=$(u $T))" "localhost:8090/$"
post /wish/223 -d _csrf=$(u $T) >/dev/null

ok "쓸 수 있는 후기 목록" "$(page /my/reviews | grep -o 'write?order=20261127-000002&amp;code=1')" "code=1"
ok "후기 쓰기 화면" "$(page '/my/reviews/write?order=20261127-000002&code=1' | grep -o 'enctype="multipart/form-data"')" "multipart"
ok "남의 주문 줄 → 막힘" "$(post '/my/reviews/write?order=20261127-000001&code=1' -X GET)" "/my/reviews"
ok "  안내 문장" "$(flash /my/reviews)" "찾을 수 없어요"
ok "_csrf 없이 사진 폼 → 403" "$(post /my/reviews -F order=20261127-000002 -F code=1 -F rating=5 -F "content=<$S/rv.txt")" "403"
ok "짧은 후기 → 막힘" "$(post "/my/reviews?_csrf=$(u $T)" -F order=20261127-000002 -F code=1 -F rating=5 -F "content=<$S/short.txt")" "write?order"
ok "  안내 문장" "$(flash '/my/reviews/write?order=20261127-000002&code=1')" "10자 이상"
ok "사진 아닌 파일 → 막힘" "$(post "/my/reviews?_csrf=$(u $T)" -F order=20261127-000002 -F code=1 -F rating=4 -F "content=<$S/rv.txt" -F "photo=@$S/fake.png")" "write?order"
ok "  안내 문장" "$(flash '/my/reviews/write?order=20261127-000002&code=1')" "JPG"
ok "후기 + 사진 올리기" "$(post "/my/reviews?_csrf=$(u $T)" -F order=20261127-000002 -F code=1 -F rating=4 -F "content=<$S/rv.txt" -F "size=<$S/fit.txt" -F height=175 -F weight=68 -F "photo=@$S/dot.png")" "/my/reviews$"
R=$(SQL "SELECT CONCAT(REVIEW_ID,'|',RATING,'|',SIZE_FEEDBACK,'|',HEIGHT,'|',IFNULL(PHOTO_URL_1,'-'),'|',DISPLAY_STATUS) FROM REVIEW WHERE ORDER_NO='20261127-000002' AND ORDER_CODE=1")
ok "DB에 후기 (별점4·정사이즈·175·사진·노출)" "$R" "|4|정사이즈|175|/api/files/reviews/.*\.png|노출"
RID=${R%%|*}; PH=$(echo "$R" | cut -d'|' -f5)
ok "사진 파일 web에서 보임" "$(curl -s -o /dev/null -w '%{http_code} %{content_type}' $W$PH)" "200 image/png"
ok "사진 파일 관리자 백엔드에서도 보임" "$(curl -s -o /dev/null -w '%{http_code}' http://localhost:8081$PH)" "200"
ok "같은 줄 두 번 → 막힘" "$(post "/my/reviews?_csrf=$(u $T)" -F order=20261127-000002 -F code=1 -F rating=5 -F "content=<$S/rv.txt")" "write?order"
S103=$(SQL "SELECT PRODUCT_STATUS FROM PRODUCT WHERE PRODUCT_ID=103"); SQL "UPDATE PRODUCT SET PRODUCT_STATUS='판매중' WHERE PRODUCT_ID=103"
ok "상품 103 화면에 후기" "$(page /products/103 | grep -c 'rv-item')" "[1-9]"
ok "사진 후기만 보기" "$(page '/products/103?rphoto=true' | grep -o "$PH" | head -1)" "reviews"
ok "사진 빼고 별점 바꾸기" "$(post "/my/reviews/$RID?_csrf=$(u $T)" -F rating=5 -F "content=<$S/rv.txt")" "/my/reviews$"
ok "  DB: 별점5·사진 없음" "$(SQL "SELECT CONCAT(RATING,'|',IFNULL(PHOTO_URL_1,'-')) FROM REVIEW WHERE REVIEW_ID=$RID")" "^5|-$"
ok "  뺀 사진 파일 지움" "$(curl -s -o /dev/null -w '%{http_code}' $W$PH)" "404"
SQL "UPDATE REVIEW SET ADMIN_REPLY='고맙습니다', REPLY_ADMIN_ID='admin02', DISPLAY_STATUS='숨김' WHERE REVIEW_ID=$RID"
ok "숨긴 후기는 상품 화면에 안 보임" "$(page /products/103 | grep -c '고맙습니다')" "^0$"
ok "내 후기에는 숨김·답변 보임" "$(page /my/reviews | grep -o '관리자가 가렸어요\|고맙습니다' | sort -u | tr '\n' ' ')" "고맙습니다 관리자가 가렸어요"
SQL "UPDATE PRODUCT SET PRODUCT_STATUS='$S103' WHERE PRODUCT_ID=103"
ok "후기 지우기" "$(post /my/reviews/$RID/delete -d _csrf=$(u $T))" "/my/reviews"
ok "  DB에서 빠짐" "$(SQL "SELECT COUNT(*) FROM REVIEW WHERE REVIEW_ID=$RID")" "^0$"

ok "상품 Q&A 쓰기 (공개)" "$(post /products/223/qna --data-urlencode "content@$S/q.txt" -d _csrf=$(u $T))" "/products/223#qna"
ok "  상품 화면에 내용" "$(page /products/223 | grep -c '세탁기에')" "[1-9]"
ok "1:1 문의 (주문 고름)" "$(post /my/inquiries -d type=$(u 배송) -d orderNo=20261127-000002 --data-urlencode "content@$S/q2.txt" -d _csrf=$(u $T))" "/my/inquiries"
ok "  목록에 2건" "$(page /my/inquiries | grep -c 'class="qa-item mine"')" "^2$"
ok "남의 주문 문의 → 막힘" "$(post /my/inquiries -d type=$(u 배송) -d orderNo=20261127-000001 --data-urlencode "content@$S/q2.txt" -d _csrf=$(u $T); echo; flash /my/inquiries)" "주문을 찾을 수 없어요"
ok "취소교환반품은 주문 필수" "$(post /my/inquiries -d type=$(u 취소교환반품) --data-urlencode "content@$S/q2.txt" -d _csrf=$(u $T); echo; flash /my/inquiries)" "주문을 골라"
CID=$(SQL "SELECT MAX(CONSULT_ID) FROM CONSULTATION WHERE CREATED_BY='user2' AND CONSULT_TYPE='배송'")
ok "대기 문의 고치기" "$(post /my/inquiries/$CID --data-urlencode "content@$S/q.txt" -d _csrf=$(u $T); echo; flash /my/inquiries)" "고쳤어요"
SQL "UPDATE CONSULTATION SET CONSULT_STATUS='완료', ANSWER_CONTENT='내일 출발해요', ADMIN_ID='admin02', ENDED_AT=NOW() WHERE CONSULT_ID=$CID"
ok "답변 달린 문의는 못 고침" "$(post /my/inquiries/$CID --data-urlencode "content@$S/q2.txt" -d _csrf=$(u $T); echo; flash /my/inquiries)" "고치거나 지울 수 없어요"
ok "답변 보임" "$(page /my/inquiries | grep -c '내일 출발해요')" "[1-9]"
QID=$(SQL "SELECT MAX(CONSULT_ID) FROM CONSULTATION WHERE CREATED_BY='user2' AND CONSULT_TYPE='상품문의'")
ok "대기 문의 지우기" "$(post /my/inquiries/$QID/delete -d _csrf=$(u $T); echo; flash /my/inquiries)" "지웠어요"
echo "== 통과 $OK · 실패 $NG"

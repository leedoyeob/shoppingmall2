#!/bin/bash
# 관리자 카테고리 관리·상품 일괄 등록(CSV) 시험 (2026-12-12). 백엔드가 local 프로필로 떠 있어야 함 (샘플 관리자 비밀번호 admin1234!)
# 사용법: bash tests/api/catalog_smoke.sh [주소]
# 카테고리: 대분류·소분류 만들기, 코드 모양·겹침, 3단계 막음, 이름·순서 고치기, 판매중 상품 있으면 숨김 막음, 쓰는 소분류 있는 대분류 숨김 막음, 숨긴 대분류 아래 보이기 막음
# 일괄 등록: 양식, 확인(dryRun)에서 문제 줄 알림·아무것도 안 넣음, 정상 파일 등록(판매중지·옵션·재고 0), 같은 파일 다시 → 상품코드 겹침, MS949(엑셀 CSV)도 읽음
B=${1:-http://localhost:8081}
. "$(dirname "$0")/admin_login.sh"
A=$(mktemp); OK=0; NG=0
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
J1=$(mktemp); J2=$(mktemp)
for j in $J1 $J2; do call "$j" GET /api/auth/csrf > /dev/null; done
alogin "$J1" '{"adminId":"admin01","password":"admin1234!"}' > /dev/null
alogin "$J2" '{"adminId":"admin02","password":"admin1234!"}' > /dev/null
S=$(date +%H%M%S)$((RANDOM % 90 + 10)); TOP="T$S"; LEAF="T$S-A"
wp() { cygpath -m "$1" 2>/dev/null || echo "$1"; }   # Git Bash: ";type=" 붙은 /tmp 경로를 curl이 못 읽음 → Windows 경로로
up() {  # up 파일 dryRun
  curl -s -b "$J2" -c "$J2" -H "X-XSRF-TOKEN: $(xsrf "$J2")" -F "file=@$(wp "$1");type=text/csv" -w '\n%{http_code}' "$B/api/admin/products/import?dryRun=$2"
}

# ── 카테고리
check "목록"                       200 '"categoryCode":"TOP-TS"' "$(call "$J2" GET /api/admin/categories/tree)"
check "코드 모양"                  400 'CATEGORY_CODE' "$(call "$J2" POST /api/admin/categories '{"code":"bad code","name":"x"}')"
check "대분류 만들기"              201 '' "$(call "$J2" POST /api/admin/categories '{"code":"'$TOP'","name":"시험 대분류"}')"
TID=$(SQL "SELECT CATEGORY_ID FROM CATEGORY WHERE CATEGORY_CODE = '$TOP'")
check "코드 겹침"                  409 'CATEGORY_CODE_TAKEN' "$(call "$J2" POST /api/admin/categories '{"code":"'$TOP'","name":"또"}')"
check "소분류 만들기 (소문자도 대문자로)" 201 '' "$(call "$J2" POST /api/admin/categories '{"parentId":'$TID',"code":"'${LEAF,,}'","name":"시험 소분류"}')"
LID=$(SQL "SELECT CATEGORY_ID FROM CATEGORY WHERE CATEGORY_CODE = '$LEAF'")
same "소분류 단계·상위"            "2|$TID" "$(SQL "SELECT CONCAT(DEPTH, '|', PARENT_CATEGORY_ID) FROM CATEGORY WHERE CATEGORY_ID = $LID")"
check "3단계 막음"                 400 'CATEGORY_DEPTH' "$(call "$J2" POST /api/admin/categories '{"parentId":'$LID',"code":"'$LEAF'-X","name":"x"}')"
check "조회 권한만(admin01)은 못 만듦" 403 '' "$(call "$J1" POST /api/admin/categories '{"code":"'$TOP'Z","name":"x"}')"
check "이름·순서 고치기"           204 '' "$(call "$J2" PUT /api/admin/categories/$LID '{"name":"시험 소분류2","sortOrder":7}')"
same "고친 값"                     "시험 소분류2|7" "$(SQL "SELECT CONCAT(CATEGORY_NAME, '|', SORT_ORDER) FROM CATEGORY WHERE CATEGORY_ID = $LID")"
SELL=$(SQL "SELECT P.CATEGORY_ID FROM PRODUCT P WHERE P.PRODUCT_STATUS = '판매중' LIMIT 1")
check "판매중 상품 있으면 숨김 막음" 409 'CATEGORY_SELLING' "$(call "$J2" PUT /api/admin/categories/$SELL '{"use":false}')"
check "쓰는 소분류 있는 대분류 숨김 막음" 409 'CATEGORY_CHILDREN' "$(call "$J2" PUT /api/admin/categories/$TID '{"use":false}')"
check "소분류 숨김"                204 '' "$(call "$J2" PUT /api/admin/categories/$LID '{"use":false}')"
check "그다음 대분류 숨김"         204 '' "$(call "$J2" PUT /api/admin/categories/$TID '{"use":false}')"
check "숨긴 대분류 아래 보이기 막음" 409 'CATEGORY_PARENT_HIDDEN' "$(call "$J2" PUT /api/admin/categories/$LID '{"use":true}')"
check "대분류 보이기"              204 '' "$(call "$J2" PUT /api/admin/categories/$TID '{"use":true}')"
check "소분류 보이기"              204 '' "$(call "$J2" PUT /api/admin/categories/$LID '{"use":true}')"
check "상품 등록 화면 카테고리에 나옴" 200 "\"categoryId\":$LID," "$(call "$J2" GET /api/admin/categories)"

# ── 일괄 등록
check "양식"                       200 '상품코드\*,카테고리코드\*' "$(call "$J2" GET /api/admin/products/import/template)"
P1="TS${S:0:6}"; F=$(mktemp --suffix=.csv)
H='상품코드*,카테고리코드*,판매구분*,상품명*,한줄설명,성별*,시즌,상세설명,정가*,판매가*,무료배송,소재*,제조국*,제조사*,제조연월*,세탁방법*,품질보증기준*,AS연락처*,옵션코드*,색상*,사이즈*,옵션추가금,원가,안전재고'
ROW="$P1,$LEAF,판매,\"일괄, 시험 티셔츠\",한 줄,공용,26SS,,29000,25000,N,면 100%,대한민국,아워브랜드,2026-03,찬물 손세탁,기준에 따라 보상,1588-0000"
printf '%s\r\n%s,%s-BK-M,블랙,M,0,9000,5\r\n%s,,,,,,,,,,,,,,,,,,%s-BK-L,블랙,L,1000,9000,5\r\nZZ1,NOPE,판매,x,,공용,,,1000,2000,N,a,b,c,2026-13,d,e,f,ZZ1-A,블랙,M,x,0,0\r\n' "$H" "$ROW" "$P1" "$P1" "$P1" > "$F"
R=$(up "$F" true)
check "확인: 문제 줄 알림"         200 '"dryRun":true.*"problems":\[{"line":4' "$R"
check "확인: 카테고리·숫자 문제"   200 'NOPE' "$R"
same "확인은 아무것도 안 넣음"     0 "$(SQL "SELECT COUNT(*) FROM PRODUCT WHERE PRODUCT_CODE = '$P1'")"
check "문제 있으면 등록도 안 함"   200 '"dryRun":true' "$(up "$F" false)"
same "여전히 0"                    0 "$(SQL "SELECT COUNT(*) FROM PRODUCT WHERE PRODUCT_CODE = '$P1'")"
head -3 "$F" > "$F.ok"; mv "$F.ok" "$F"
check "정상 파일 확인"             200 '"products":1,"options":2,"problems":\[\]' "$(up "$F" true)"
check "등록"                       200 '"dryRun":false,"products":1,"options":2' "$(up "$F" false)"
same "판매중지·이름(쉼표)·카테고리" "판매중지|일괄, 시험 티셔츠|$LID" "$(SQL "SELECT CONCAT(PRODUCT_STATUS, '|', PRODUCT_NAME, '|', CATEGORY_ID) FROM PRODUCT WHERE PRODUCT_CODE = '$P1'")"
same "옵션 2개·재고 0·추가금"      "2|0|1000" "$(SQL "SELECT CONCAT(COUNT(*), '|', SUM(O.STOCK_QTY), '|', MAX(O.ADD_PRICE)) FROM PRODUCT_OPTION O JOIN PRODUCT P ON P.PRODUCT_ID = O.PRODUCT_ID WHERE P.PRODUCT_CODE = '$P1'")"
same "가격·상태 이력"              2 "$(SQL "SELECT COUNT(*) FROM PRODUCT_HISTORY H JOIN PRODUCT P ON P.PRODUCT_ID = H.PRODUCT_ID WHERE P.PRODUCT_CODE = '$P1'")"
check "같은 파일 다시 → 겹침"      200 '이미 있는 상품코드' "$(up "$F" true)"
P2="TS${S:2:5}8"; iconv -f UTF-8 -t CP949 "$F" 2>/dev/null | sed "s/$P1/$P2/g" > "$F.949"
if [ -s "$F.949" ]; then check "엑셀 CSV(MS949)도 읽음" 200 '"products":1,"options":2,"problems":\[\]' "$(up "$F.949" true)"; fi
check "조회 권한만(admin01)은 못 올림" 403 '' "$(curl -s -b "$J1" -c "$J1" -H "X-XSRF-TOKEN: $(xsrf "$J1")" -F "file=@$(wp "$F");type=text/csv" -w '\n%{http_code}' "$B/api/admin/products/import?dryRun=true")"

# ── 정리: 시험 대분류가 고객 화면 카테고리 줄에 남지 않게 숨김 (넣은 상품은 판매중지라 숨길 수 있음)
check "정리: 소분류 숨김"          204 '' "$(call "$J2" PUT /api/admin/categories/$LID '{"use":false}')"
check "정리: 대분류 숨김"          204 '' "$(call "$J2" PUT /api/admin/categories/$TID '{"use":false}')"

echo "----- 통과 $OK / 실패 $NG"
[ "$NG" = 0 ]

#!/bin/bash
# 비회원 1:1 문의 시험 (2026-12-12). 백엔드가 local 프로필로 떠 있어야 함 (샘플 관리자 비밀번호 admin1234!)
# 사용법: bash tests/api/guest_inquiry_smoke.sh [주소]
# 비회원 주문 → 인증 없는 브라우저 막음 → 문의 쓰기(종류·길이·주문에 없는 상품·상품문의는 상품 필수) → 늘 비밀글·비회원 행
# → 내 목록 → 관리자 목록에 '비회원' → 담당하면 못 지움 → 답변이 비회원 화면에 보임 → 대기 문의 지우기 → 상품 Q&A에 내용 안 나옴
# 샘플 재고가 줄어든 채로 남음 → tests/mysql/run.sh로 되돌림
B=${1:-http://localhost:8081}
. "$(dirname "$0")/admin_login.sh"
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
PHONE="010-$(rnd)-$(rnd)"
RK="gs-$(date +%H%M%S)$RANDOM"
ADDR='"receiver":{"name":"비회원시험","phone":"010-7777-8888","zipcode":"06236","roadAddress":"서울 강남구 테헤란로 1"}'
ORDERER='"orderer":{"name":"비회원시험","phone":"'$PHONE'","email":"guest@example.com"}'
TN() { echo "$1$(date +%H%M%S)$(printf %05d $RANDOM)"; }

call "$G" GET /api/auth/csrf > /dev/null
J2=$(mktemp); call "$J2" GET /api/auth/csrf > /dev/null
alogin "$J2" '{"adminId":"admin02","password":"admin1234!"}' > /dev/null
N=$(mktemp); call "$N" GET /api/auth/csrf > /dev/null

# ── 비회원 주문 (결제 전이어도 문의는 됨)
R=$(call "$G" POST /api/cart/items '{"items":[{"productId":101,"optionSeq":1,"quantity":1}]}')
C1=$(echo "$R" | sed '$d' | grep -o '"cartId":[0-9]*' | cut -d: -f2 | paste -sd, -)
S=$(call "$G" POST /api/guest/orders/sheet '{"cartIds":['$C1'],"zipcode":"06236"}')
T=$(echo "$S" | sed '$d' | grep -o '"notice":{"termsId":[0-9]*' | grep -o '[0-9]*$')
F=$(echo "$S" | sed '$d' | grep -o '"pricing":{[^}]*' | grep -o '"finalAmount":[0-9]*' | cut -d: -f2)
CODE=$(devcode "$(call "$G" POST /api/guest/phone/send '{"phone":"'$PHONE'"}')")
call "$G" POST /api/guest/phone/verify '{"phone":"'$PHONE'","code":"'$CODE'"}' > /dev/null
BODY='{"cartIds":['$C1'],'$ORDERER','$ADDR',"agreed":true,"termsId":'$T',"requestKey":"'$RK'-a","expectedFinalAmount":'$F'}'
R=$(call "$G" POST /api/guest/orders "$BODY")
check "비회원 주문" 201 '"orderNo"' "$R"
NA=$(val "$R" orderNo)
GID=$(SQL "SELECT GUEST_ID FROM ORDERS WHERE ORDER_NO = '$NA'")
OTHER=$(SQL "SELECT PRODUCT_ID FROM PRODUCT WHERE PRODUCT_ID <> 101 AND PRODUCT_STATUS = '판매중' LIMIT 1")
Q="/api/guest/orders/$NA/inquiries"

# ── 쓰기
check "조회 인증 없는 브라우저"     401 GUEST_AUTH_REQUIRED "$(call "$N" GET "$Q")"
check "  쓰기도 막음"               401 GUEST_AUTH_REQUIRED "$(call "$N" POST "$Q" '{"consultType":"배송","content":"언제 오나요? 빨리 받고 싶어요"}')"
check "빈 목록"                     200 '^\[\]$' "$(call "$G" GET "$Q")"
check "종류 틀림"                   400 '문의 종류' "$(call "$G" POST "$Q" '{"consultType":"기타","content":"언제 오나요? 빨리 받고 싶어요"}')"
check "너무 짧음"                   400 '10자 이상' "$(call "$G" POST "$Q" '{"consultType":"배송","content":"언제요"}')"
check "상품문의는 상품 필수"        400 '어떤 상품' "$(call "$G" POST "$Q" '{"consultType":"상품문의","content":"사이즈가 어떻게 나오나요? 알려 주세요"}')"
check "주문에 없는 상품"            400 '그 주문에 담긴' "$(call "$G" POST "$Q" '{"consultType":"상품문의","productId":'$OTHER',"content":"사이즈가 어떻게 나오나요? 알려 주세요"}')"
R=$(call "$G" POST "$Q" '{"consultType":"상품문의","productId":101,"secret":false,"content":"사이즈가 어떻게 나오나요? 알려 주세요"}')
check "상품 문의 쓰기"              201 '"consultStatus":"대기"' "$R"
check "  비밀글 고르지 않아도 비밀글" 201 '"secretYn":"Y"' "$R"
Q1=$(val "$R" consultId)
R=$(call "$G" POST "$Q" '{"consultType":"배송","content":"언제 오나요? 빨리 받고 싶어요"}')
check "배송 문의 쓰기"              201 "\"orderNo\":\"$NA\"" "$R"
Q2=$(val "$R" consultId)
same "비회원 행 (회원 없음·비회원·게시판·GUEST)" "NULL|$GID|게시판|GUEST" \
  "$(SQL "SELECT CONCAT_WS('|', IFNULL(MEMBER_ID,'NULL'), GUEST_ID, CONSULT_CHANNEL, CREATED_BY) FROM CONSULTATION WHERE CONSULT_ID = $Q2")"
check "내 목록 2건"                 200 "\"consultId\":$Q2.*\"consultId\":$Q1" "$(call "$G" GET "$Q")"
check "남(인증 없는 브라우저)은 못 지움" 401 '' "$(call "$N" DELETE "$Q/$Q2")"
check "상품 Q&A에 내용 안 나옴"     200 '"writer":"비회원"' "$(call "$N" GET /api/products/101/qna)"
same "  비밀글 내용 가림" 0 "$(call "$N" GET /api/products/101/qna | grep -c '사이즈가 어떻게 나오나요')"

# ── 관리자
check "관리자 목록에 비회원"        200 "\"consultId\":$Q2,[^}]*\"writer\":\"비회원\"" "$(call "$J2" GET "/api/admin/inquiries?q=$NA")"
check "담당하기"                    200 '"consultStatus":"진행중"' "$(call "$J2" POST /api/admin/inquiries/$Q2/take)"
check "담당한 문의는 못 지움"       409 INQUIRY_ANSWERED "$(call "$G" DELETE "$Q/$Q2")"
check "답변"                        200 '"consultStatus":"완료"' "$(call "$J2" PUT /api/admin/inquiries/$Q2/answer '{"answer":"내일 출고 예정입니다. 감사합니다."}')"
check "비회원 화면에 답변"          200 '"answerContent":"내일 출고 예정입니다' "$(call "$G" GET "$Q")"
check "대기 문의 지우기"            204 '' "$(call "$G" DELETE "$Q/$Q1")"
same "  지워짐"                     0 "$(SQL "SELECT COUNT(*) FROM CONSULTATION WHERE CONSULT_ID = $Q1")"
check "없는 문의 지우기"            404 '' "$(call "$G" DELETE "$Q/$Q1")"

echo "----- 통과 $OK / 실패 $NG"
[ "$NG" = 0 ]

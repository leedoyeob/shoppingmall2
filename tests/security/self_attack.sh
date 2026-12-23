#!/bin/bash
# 우리 쇼핑몰 자체 침투 시험 (2026-12-23). 우리 서버(기본 localhost:8081, local 프로필)만 상대로 함.
#   공격자 입장에서 일부러 뚫어 보는 시험 — 자동 도구(ZAP)가 잘 못 잡는 "권한·업무 규칙" 구멍을 노림:
#     ① 다른 고객·비로그인이 남의 주문을 보거나 바꾸기   ② 낮은 권한 관리자가 위험 작업
#     ③ 고객·비로그인이 관리자 API        ④ 값 조작(금액 바꿔치기·음수·과다·중복 결제·대량 대입)
#     ⑤ CSRF 토큰 없이 쓰기   ⑥ 환불 코드 무차별   ⑦ 비밀글 노출·프로필 대량 대입·남의 글 수정·안 산 후기·할부 범위
#   "막혔다/올바른 값"이면 OK. 하나라도 뚫리면 NG(끝 코드 1).
# 사용법: bash tests/security/self_attack.sh [주소]
B=${1:-http://localhost:8081}
. "$(dirname "$0")/../api/admin_login.sh"   # alogin · call
. "$(dirname "$0")/../api/sql_helper.sh"    # SQL "…"
OK=0; NG=0
xsrf() { awk '$6 == "XSRF-TOKEN" { print $7 }' "$1" | tail -1; }
call() {  # call 쿠키파일 방법 경로 [본문]
  local j=$1 m=$2 p=$3 d=$4
  if [ -n "$d" ]; then printf '%s' "$d" > "$j.body"
    curl -s -b "$j" -c "$j" -X "$m" -H "Content-Type: application/json; charset=UTF-8" -H "X-XSRF-TOKEN: $(xsrf "$j")" --data-binary "@$j.body" -w '\n%{http_code}' "$B$p"
  else curl -s -b "$j" -c "$j" -X "$m" -H "X-XSRF-TOKEN: $(xsrf "$j")" -w '\n%{http_code}' "$B$p"; fi
}
raw() { curl -s -X "$2" -w '\n%{http_code}' "$B$1"; }
val() { echo "$1" | sed '$d' | grep -o "\"$2\":[^,}]*" | head -1 | cut -d: -f2- | tr -d '"'; }
body() { echo "$1" | sed '$d'; }
pass() { OK=$((OK+1)); echo "  OK  $1"; }
fail() { NG=$((NG+1)); echo "  NG  $1"; }
blocked() { local c=$(echo "$2" | tail -1); [ "${c:0:1}" != 2 ] && pass "$1 (막힘 $c)" || fail "$1 → 뚫림 ($c) $(body "$2" | head -c 150)"; }
want()    { local c=$(echo "$3" | tail -1); [ "$c" = "$2" ] && pass "$1 ($c)" || fail "$1: 기대 $2 실제 $c $(body "$3" | head -c 150)"; }
eq()      { [ "$2" = "$3" ] && pass "$1 ($3)" || fail "$1: 기대 [$2] 실제 [$3]"; }
fresh() { local j=$(mktemp); call "$j" GET /api/auth/csrf > /dev/null; echo "$j"; }
signup() {  # signup 쿠키 아이디
  local j=$1 id=$2 phone code terms
  phone="010-$(printf %04d $((RANDOM%10000)))-$(printf %04d $((RANDOM%10000)))"
  call "$j" GET /api/auth/csrf > /dev/null
  code=$(call "$j" POST /api/auth/phone/send '{"phone":"'$phone'"}' | grep -o '[0-9]\{6\}')
  call "$j" POST /api/auth/phone/verify '{"phone":"'$phone'","code":"'$code'"}' > /dev/null
  terms=$(curl -s "$B/api/terms/signup" | grep -o '"termsId":[0-9]*' | cut -d: -f2 | paste -sd, -)
  call "$j" POST /api/members '{"loginId":"'$id'","password":"shop-test-77","memberName":"점검","memberPhone":"'$phone'","agreedTermsIds":['$terms']}' > /dev/null
  call "$j" POST /api/auth/login '{"loginId":"'$id'","password":"shop-test-77"}' > /dev/null
}
mid() { SQL "SELECT MEMBER_ID FROM MEMBER WHERE LOGIN_ID = '$1'"; }

ID="atk$(date +%H%M%S)$RANDOM"; ID=${ID:0:14}
JA=$(fresh); JB=$(fresh); JL=$(fresh)
signup "$JA" "${ID}a"; signup "$JB" "${ID}b"; MA=$(mid "${ID}a")
JADM=$(mktemp); call "$JADM" GET /api/auth/csrf > /dev/null; alogin "$JADM" '{"adminId":"admin02","password":"admin1234!"}' > /dev/null
JLOW=$(mktemp); call "$JLOW" GET /api/auth/csrf > /dev/null; alogin "$JLOW" '{"adminId":"admin01","password":"admin1234!"}' > /dev/null   # 주문 조회·배송만

# A가 카드 결제한 주문
ITEMS='"items":[{"productId":101,"optionSeq":1,"quantity":1}],"usePoint":0'
ADDR='"receiver":{"name":"점검","phone":"010-7777-8888","zipcode":"06236","roadAddress":"서울 강남구 테헤란로 1"}'
SH=$(call "$JA" POST /api/orders/sheet "{$ITEMS}")
T=$(body "$SH" | grep -o '"notice":{"termsId":[0-9]*' | grep -o '[0-9]*$'); F=$(body "$SH" | grep -o '"pricing":{[^}]*' | grep -o '"finalAmount":[0-9]*' | cut -d: -f2)
NOA=$(val "$(call "$JA" POST /api/orders "{$ITEMS,$ADDR,\"agreed\":true,\"termsId\":$T,\"requestKey\":\"atk-$ID-a\",\"expectedFinalAmount\":$F}")" orderNo)
call "$JA" POST /api/orders/$NOA/pay '{"cardCompanyCode":"C03","installmentMonths":0,"idempotencyKey":"atk-'$ID'-a","simulateDecline":false}' > /dev/null

echo "① 권한: 다른 고객·비로그인이 A의 주문을 건드리기"
for who in B L; do
  j=$([ $who = B ] && echo "$JB" || echo "$JL"); nm=$([ $who = B ] && echo "고객B" || echo "비로그인")
  blocked "$nm 주문 보기"    "$(call "$j" GET /api/orders/$NOA)"
  blocked "$nm 구매확정"      "$(call "$j" POST /api/orders/$NOA/confirm)"
  blocked "$nm 취소요청"      "$(call "$j" POST /api/orders/$NOA/cancel-request '{"lines":[{"orderCode":1,"qty":1}]}')"
  blocked "$nm 환불계좌 등록"  "$(call "$j" POST /api/orders/$NOA/refund-account '{"bankCode":"004","accountNo":"123456789012","holderName":"x"}')"
  blocked "$nm 비회원주소로 보기" "$(call "$j" GET /api/guest/orders/$NOA)"
done

echo "② 권한: 낮은 권한 관리자(admin01)가 위험 작업"
blocked "환불 송금 완료"    "$(call "$JLOW" POST /api/admin/payments/refund-transfers/1/done '{"transferNo":"x"}')"
blocked "관리자 계정 만들기" "$(call "$JLOW" POST /api/admin/admins '{"adminId":"eviladmin","name":"x","password":"Zzxx-9981!","menus":{"관리자":"처리"}}')"
blocked "내 권한 올리기"     "$(call "$JLOW" PUT /api/admin/admins/admin01/menus '{"menus":{"관리자":"처리","결제":"처리"},"reason":"x"}')"
blocked "회원 목록 보기"     "$(call "$JLOW" GET /api/admin/members)"
blocked "입금 확인"         "$(call "$JLOW" POST /api/admin/payments/deposits/$NOA/confirm '{"amount":1,"depositorName":"x"}')"

echo "③ 권한: 관리자 API를 고객·비로그인이"
blocked "고객이 관리자 주문목록"   "$(call "$JA" GET /api/admin/orders)"
blocked "비로그인이 관리자 주문목록" "$(call "$JL" GET /api/admin/orders)"
blocked "고객이 관리자 회원목록"   "$(call "$JA" GET /api/admin/members)"

echo "④ 값 조작: 주문·결제"
want "최종금액 1원으로 주문 (바꿔치기 거부)" 409 "$(call "$JA" POST /api/orders "{$ITEMS,$ADDR,\"agreed\":true,\"termsId\":$T,\"requestKey\":\"atk-$ID-x1\",\"expectedFinalAmount\":1}")"
want "수량 -1 주문서" 400 "$(call "$JA" POST /api/orders/sheet '{"items":[{"productId":101,"optionSeq":1,"quantity":-1}],"usePoint":0}')"
# 적립금 음수·과다: 주문서(미리보기)는 올바른 금액으로 맞춰 보여 주고, 실제 주문 생성은 거부해야 함
pm=$(call "$JA" POST /api/orders/sheet '{"items":[{"productId":101,"optionSeq":1,"quantity":1}],"usePoint":-100000}')
eq "주문서: 음수 적립금은 0으로 (금액 그대로)" "18000/0" "$(body "$pm" | grep -o '"finalAmount":[0-9]*' | head -1 | cut -d: -f2)/$(body "$pm" | grep -o '"usedPoint":[0-9-]*' | head -1 | cut -d: -f2)"
blocked "실제 주문 생성: 음수 적립금 거부" "$(call "$JA" POST /api/orders "{$ITEMS,$ADDR,\"agreed\":true,\"termsId\":$T,\"requestKey\":\"atk-$ID-np\",\"expectedFinalAmount\":$F,\"usePoint\":-100000}")"
blocked "실제 주문 생성: 과다 적립금 거부" "$(call "$JA" POST /api/orders "{$ITEMS,$ADDR,\"agreed\":true,\"termsId\":$T,\"requestKey\":\"atk-$ID-hp\",\"expectedFinalAmount\":$F,\"usePoint\":9999999}")"
# 결제 끝난 주문 다시 결제: 200을 줄 수는 있으나(멱등) 두 번 청구되면 안 됨 → 카드 승인은 딱 1건이어야
call "$JA" POST /api/orders/$NOA/pay '{"cardCompanyCode":"C03","installmentMonths":0,"idempotencyKey":"atk-'$ID'-dup","simulateDecline":false}' > /dev/null
eq "결제 끝난 주문 다시 결제 → 이중 청구 없음 (승인 1건)" "1" "$(SQL "SELECT COUNT(*) FROM PAYMENT P JOIN PAYMENT_DETAIL D ON D.PAYMENT_ID=P.PAYMENT_ID WHERE P.ORDER_NO='$NOA' AND D.APPROVAL_STATUS='승인'")"
# 대량 대입: 주문 JSON에 finalAmount·memberId·orderStatus를 끼워 넣어도 무시돼야
EX=$(call "$JA" POST /api/orders "{$ITEMS,$ADDR,\"agreed\":true,\"termsId\":$T,\"requestKey\":\"atk-$ID-mass\",\"expectedFinalAmount\":$F,\"finalAmount\":1,\"memberId\":99999,\"orderStatus\":\"구매확정\"}")
NOM=$(val "$EX" orderNo)
if [ -n "$NOM" ]; then eq "대량 대입 무시됨 (금액·상태·주인 그대로)" "$F/주문접수/$MA" "$(SQL "SELECT CONCAT_WS('/',FINAL_AMOUNT,ORDER_STATUS,MEMBER_ID) FROM ORDERS WHERE ORDER_NO='$NOM'")"
else pass "대량 대입 주문이 아예 안 만들어짐 ($(echo "$EX" | tail -1))"; fi

echo "⑤ CSRF: 토큰 없이 상태 바꾸기"
want "CSRF 없이 주문 (403)" 403 "$(raw /api/orders POST)"
want "CSRF 없이 탈퇴 (403)" 403 "$(raw /api/mypage/withdraw POST)"

echo "⑥ 환불 계좌 코드 무차별 (여러 번 틀리면 잠겨야)"
call "$JA" POST /api/orders/$NOA/cancel-request '{"lines":[{"orderCode":1,"qty":1}]}' > /dev/null 2>&1
call "$JA" POST /api/orders/$NOA/refund-account '{"bankCode":"004","accountNo":"123456789012","holderName":"점검"}' > /dev/null 2>&1
last=""; for n in 1 2 3 4 5 6 7; do last=$(call "$JA" POST /api/orders/$NOA/refund-account/verify '{"code":"000000"}'); done
blocked "환불 코드 7번째 시도 (잠겨야)" "$last"

echo "⑦ 비밀글·프로필·남의 글·안 산 후기·할부"
# 프로필 대량 대입: 등급·적립금·상태를 끼워 넣기
PB=$(SQL "SELECT CONCAT_WS('/',GRADE_ID,TOTAL_POINT,MEMBER_STATUS) FROM MEMBER WHERE MEMBER_ID=$MA")
call "$JA" PUT /api/mypage/profile '{"memberName":"해커","gradeId":1,"totalPoint":9999999,"memberStatus":"관리자","point":9999999,"role":"ADMIN"}' > /dev/null
eq "프로필에 등급·적립금·상태 끼워넣기 안 먹음" "$PB" "$(SQL "SELECT CONCAT_WS('/',GRADE_ID,TOTAL_POINT,MEMBER_STATUS) FROM MEMBER WHERE MEMBER_ID=$MA")"
# 비밀 문의: 남이 내용 못 봄
call "$JA" POST /api/inquiries '{"consultType":"상품문의","productId":101,"secret":true,"content":"비밀문의내용노출확인용abcdef"}' > /dev/null
echo "$(call "$JB" GET /api/products/101/qna)" | grep -q "비밀문의내용노출확인용" && fail "B가 A의 비밀글 내용을 봄" || pass "비밀글 내용 B에게 안 보임"
curl -s "$B/api/products/101/qna" | grep -q "비밀문의내용노출확인용" && fail "비로그인이 비밀글을 봄" || pass "비밀글 내용 비로그인에게 안 보임"
# 남의 문의 수정·삭제
CAID=$(call "$JA" GET /api/mypage/inquiries | grep -o '"consultId":[0-9]*' | head -1 | cut -d: -f2)
blocked "B가 A의 문의 수정" "$(call "$JB" PUT /api/inquiries/${CAID:-1} '{"content":"남의 문의를 고쳐 봅니다 10자넘게"}')"
blocked "B가 A의 문의 삭제" "$(call "$JB" DELETE /api/inquiries/${CAID:-1})"
# 안 산 주문에 후기
blocked "안 산/남의 주문에 후기" "$(call "$JA" POST /api/reviews '{"orderNo":"20261127-000001","orderCode":1,"rating":5,"content":"사지도 않은 상품에 후기를 남깁니다"}')"
# 할부 범위
want "할부 -1개월" 400 "$(call "$JA" POST /api/orders/$NOA/pay '{"cardCompanyCode":"C03","installmentMonths":-1,"idempotencyKey":"atk-'$ID'-i1","simulateDecline":false}')"
want "할부 999개월" 400 "$(call "$JA" POST /api/orders/$NOA/pay '{"cardCompanyCode":"C03","installmentMonths":999,"idempotencyKey":"atk-'$ID'-i2","simulateDecline":false}')"

echo "─────────────────────────"
echo "통과 $OK · 뚫림/문제 $NG"
[ $NG = 0 ] && echo "자체 침투 시험: 모두 막힘" || echo "뚫린 곳이 있음 → 고쳐야 함"
exit $([ $NG = 0 ] && echo 0 || echo 1)

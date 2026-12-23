#!/bin/bash
# PG 대사 시험 (2026-12-21). 백엔드가 local 프로필로 떠 있어야 함 (가짜 PG 개발 API로 사고를 만듦)
# 사용법: bash tests/api/recon_smoke.sh [주소]
#   ① 정상 카드 결제 → 대사 실행 → 일치 (처리완료)
#   ② 결제 회사에만 있는 승인 (승인 받고 우리 서버가 기록 전에 죽은 것처럼, 15분 전) → 자동 승인취소 + 우리에없음(처리완료)
#      다음 대사: 그 자동 취소는 정상으로 기록 / 방금 생긴 같은 사고는 아직 처리 중일 수 있어 기다림
#   ③ 우리는 승인으로 아는데 결제 회사엔 없음 → PG에없음 (미처리, 관리자 확인) → 메모 없이 닫기 400 → 메모와 닫기 → 다시 닫기 409
#   ④ 처리완료된 대사 줄은 DB에서 고칠 수 없음 (-20031)
B=${1:-http://localhost:8081}
. "$(dirname "$0")/admin_login.sh"
. "$(dirname "$0")/sql_helper.sh"
OK=0; NG=0
xsrf() { awk '$6 == "XSRF-TOKEN" { print $7 }' "$1" | tail -1; }
call() {  # call 쿠키파일 방법 경로 [본문]
  local j=$1 m=$2 p=$3 d=$4
  if [ -n "$d" ]; then printf '%s' "$d" > "$j.body"
    curl -s -b "$j" -c "$j" -X "$m" -H "Content-Type: application/json; charset=UTF-8" -H "X-XSRF-TOKEN: $(xsrf "$j")" --data-binary "@$j.body" -w '\n%{http_code}' "$B$p"
  else curl -s -b "$j" -c "$j" -X "$m" -H "X-XSRF-TOKEN: $(xsrf "$j")" -w '\n%{http_code}' "$B$p"; fi
}
same() { if [ "$2" = "$3" ]; then OK=$((OK+1)); echo "OK  $1 ($3)"; else NG=$((NG+1)); echo "NG  $1: 기대 [$2] 실제 [$3]"; fi; }
has() { if echo "$3" | grep -q -- "$2"; then OK=$((OK+1)); echo "OK  $1"; else NG=$((NG+1)); echo "NG  $1: [$2] 없음 ${3:0:300}"; fi; }
val() { echo "$1" | sed '$d' | grep -o "\"$2\":[^,}]*" | head -1 | cut -d: -f2- | tr -d '"'; }
code() { echo "$1" | tail -1; }
signup() {
  local j=$1 id=$2 phone c terms
  phone="010-$(printf %04d $((RANDOM % 10000)))-$(printf %04d $((RANDOM % 10000)))"
  call "$j" GET /api/auth/csrf > /dev/null
  c=$(call "$j" POST /api/auth/phone/send '{"phone":"'$phone'"}' | grep -o '"devCode":"[0-9]*"' | grep -o '[0-9]\{6\}')
  call "$j" POST /api/auth/phone/verify '{"phone":"'$phone'","code":"'$c'"}' > /dev/null
  terms=$(curl -s "$B/api/terms/signup" | grep -o '"termsId":[0-9]*' | cut -d: -f2 | paste -sd, -)
  call "$j" POST /api/members '{"loginId":"'$id'","password":"shop-test-77","memberName":"대사시험","memberPhone":"'$phone'","agreedTermsIds":['$terms']}' > /dev/null
  call "$j" POST /api/auth/login '{"loginId":"'$id'","password":"shop-test-77"}' > /dev/null
}
P=1010; O=1
ITEMS='"items":[{"productId":'$P',"optionSeq":'$O',"quantity":1}],"usePoint":0'
ADDR='"receiver":{"name":"대사시험","phone":"010-7777-8888","zipcode":"06236","roadAddress":"서울 강남구 테헤란로 1"}'
orderpay() {  # orderpay 쿠키파일 키 → 카드 결제까지 한 주문번호
  local s t f no
  s=$(call "$1" POST /api/orders/sheet "{$ITEMS}")
  t=$(echo "$s" | sed '$d' | grep -o '"notice":{"termsId":[0-9]*' | grep -o '[0-9]*$')
  f=$(echo "$s" | sed '$d' | grep -o '"pricing":{[^}]*' | grep -o '"finalAmount":[0-9]*' | cut -d: -f2)
  no=$(val "$(call "$1" POST /api/orders "{$ITEMS,$ADDR,\"agreed\":true,\"termsId\":$t,\"requestKey\":\"recon-$2\",\"expectedFinalAmount\":$f}")" orderNo)
  call "$1" POST /api/orders/$no/pay '{"cardCompanyCode":"C03","installmentMonths":0,"idempotencyKey":"recon-'$2'","simulateDecline":false}' > /dev/null
  echo "$no"
}
tidof() { SQL "SELECT D.PG_TID FROM PAYMENT_DETAIL D JOIN PAYMENT P ON P.PAYMENT_ID = D.PAYMENT_ID WHERE P.ORDER_NO = '$1' AND D.APPROVAL_STATUS = '승인'"; }
reconof() { SQL "SELECT CONCAT(RECON_RESULT, '|', PROCESS_STATUS) FROM PG_RECONCILIATION WHERE PG_TID = '$1'"; }

JADM=$(mktemp); call "$JADM" GET /api/auth/csrf > /dev/null
alogin "$JADM" '{"adminId":"admin02","password":"admin1234!"}' > /dev/null
ID="q$(date +%H%M%S)$RANDOM"; ID=${ID:0:16}
JM=$(mktemp); signup "$JM" "$ID"

# 앞서 쌓인 것 정리 (다른 시험이 남긴 승인·취소를 먼저 맞춰 둠)
call "$JADM" POST /api/admin/payments/recon/run > /dev/null

# ① 정상 결제 → 일치
N1=$(orderpay "$JM" "${ID}1"); T1=$(tidof "$N1")
same "준비: 카드 결제 승인" "1" "$([ -n "$T1" ] && echo 1)"
R=$(call "$JADM" POST /api/admin/payments/recon/run)
same "대사 실행 200" 200 "$(code "$R")"
has "대사 결과: 일치 1건 이상 · 관리자 확인 0" '"needCheck":0' "$R"
same "정상 결제 → 일치 · 처리완료" "일치|처리완료" "$(reconof "$T1")"
same "다시 돌려도 같은 거래는 한 줄" 1 "$(code "$(call "$JADM" POST /api/admin/payments/recon/run)" >/dev/null; SQL "SELECT COUNT(*) FROM PG_RECONCILIATION WHERE PG_TID = '$T1'")"

# ② 결제 회사에만 있는 승인 → 자동 승인취소
T2=$(val "$(call "$JADM" POST "/api/dev/fake-pg/orphan-approval?orderNo=ORPHAN-$ID&amount=45000&minutesAgo=15")" tid)
T3=$(val "$(call "$JADM" POST "/api/dev/fake-pg/orphan-approval?orderNo=ORPHAN-${ID}n&amount=12000&minutesAgo=0")" tid)
R=$(call "$JADM" POST /api/admin/payments/recon/run)
has "대사 결과: 자동 취소 1 · 기다림 1" '"autoCanceled":1,"needCheck":0,"normal":0,"waiting":1' "$R"
same "우리 기록 없는 승인 → 우리에없음 · 처리완료 (자동 취소)" "우리에없음|처리완료" "$(reconof "$T2")"
same "메모에 주문번호·자동 취소 금액·취소번호" 1 "$(SQL "SELECT (PROCESS_MEMO LIKE '주문 ORPHAN-$ID 결제 회사 승인 45000원 — 우리 결제 기록 없음, 45000원 승인 자동 취소 (취소번호 FAKEC-%') + 0 FROM PG_RECONCILIATION WHERE PG_TID = '$T2'")"
same "방금 생긴 승인은 아직 줄 없음 (우리 서버가 기록 중일 수 있음)" 0 "$(SQL "SELECT COUNT(*) FROM PG_RECONCILIATION WHERE PG_TID = '$T3'")"
R=$(call "$JADM" POST /api/admin/payments/recon/run)
has "다음 대사: 자동 취소한 취소 거래는 정상으로 기록" '"normal":1' "$R"
same "자동 취소 거래 줄: 정상 메모" 1 "$(SQL "SELECT COUNT(*) FROM PG_RECONCILIATION WHERE TX_TYPE = '취소' AND PROCESS_MEMO LIKE '정상: 대사가 한 자동 취소 (원 거래 $T2)'")"

# ③ 우리만 승인으로 앎 → PG에없음
N4=$(orderpay "$JM" "${ID}4"); T4=$(tidof "$N4")
call "$JADM" POST "/api/dev/fake-pg/forget?tid=$T4" > /dev/null
R=$(call "$JADM" POST /api/admin/payments/recon/run)
has "대사 결과: 관리자 확인 1" '"needCheck":1' "$R"
same "결제 회사에 없는 우리 승인 → PG에없음 · 미처리" "PG에없음|미처리" "$(reconof "$T4")"
L=$(call "$JADM" GET "/api/admin/payments/recon?status=%EB%AF%B8%EC%B2%98%EB%A6%AC")
has "목록: 미처리에 주문번호 · 우리 금액 · 설명" "\"orderNo\":\"$N4\".*\"result\":\"PG에없음\".*결제 회사에 확인" "$L"
has "목록: 미처리 수" '"unresolved":[1-9]' "$L"
RID=$(SQL "SELECT PG_RECONCILIATION_ID FROM PG_RECONCILIATION WHERE PG_TID = '$T4'")
same "메모 없이 닫기 → 400" 400 "$(code "$(call "$JADM" POST /api/admin/payments/recon/$RID/resolve '{"memo":""}')")"
same "메모와 닫기 → 204" 204 "$(code "$(call "$JADM" POST /api/admin/payments/recon/$RID/resolve '{"memo":"결제 회사 확인: 승인 있음 (정산 파일 늦게 옴)"}')")"
same "닫힌 줄: 처리완료 · 메모 · 닫은 관리자" "처리완료|결제 회사 확인: 승인 있음 (정산 파일 늦게 옴)|admin02" "$(SQL "SELECT CONCAT(PROCESS_STATUS, '|', PROCESS_MEMO, '|', UPDATED_BY) FROM PG_RECONCILIATION WHERE PG_RECONCILIATION_ID = $RID")"
same "다시 닫기 → 409" 409 "$(code "$(call "$JADM" POST /api/admin/payments/recon/$RID/resolve '{"memo":"한 번 더"}')")"
same "관리자 작업 기록" 1 "$(SQL "SELECT COUNT(*) FROM ADMIN_LOG WHERE ADMIN_ID = 'admin02' AND TARGET_TYPE = 'PG대사' AND TARGET_KEY = '$RID'")"

# ④ DB가 막음
same "처리완료된 줄 메모 고치기 → DB가 막음 (-20031)" 1 "$(SQL "UPDATE PG_RECONCILIATION SET PROCESS_MEMO = '덮어쓰기' WHERE PG_RECONCILIATION_ID = $RID" | grep -c -- '-20031')"
same "일치는 같은 금액만 (-20036)" 1 "$(SQL "INSERT INTO PG_RECONCILIATION (PAYMENT_DETAIL_ID, PG_PROVIDER, SETTLEMENT_DATE, TX_TYPE, PG_TID, PG_AMOUNT, RECON_RESULT, PROCESS_STATUS, PROCESSED_AT) SELECT D.PAYMENT_DETAIL_ID, D.PG_PROVIDER, CURDATE(), '승인', CONCAT(D.PG_TID, 'x'), D.PAY_AMOUNT + 1, '일치', '처리완료', NOW() FROM PAYMENT_DETAIL D WHERE D.PG_TID = '$T4'" | grep -c -- '-20036')"

call "$JADM" POST "/api/dev/fake-pg/forget?tid=$T3" > /dev/null   # 기다리게 한 승인은 지움 (10분 뒤 다른 시험의 대사에 자동 취소로 잡히지 않게)
rm -f "$JM" "$JADM" "$JM.body" "$JADM.body"
echo "----- 통과 $OK / 실패 $NG"
[ $NG -eq 0 ]

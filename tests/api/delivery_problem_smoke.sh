#!/bin/bash
# 배송 문제 API 시험 (2026-12-16). 백엔드가 local 프로필로 떠 있어야 함 (샘플 관리자 비밀번호 admin1234!)
# 사용법: bash tests/api/delivery_problem_smoke.sh [주소]
B=${1:-http://localhost:8081}
. "$(dirname "$0")/admin_login.sh"
# 관리자: admin01 배송 처리 / admin03 배송 권한 없음. 주문: 티셔츠 101 ×1 + 셔츠 105 ×1 한 상자로 보냄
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
ADDR='"receiver":{"name":"문제시험","phone":"010-7777-9999","zipcode":"06236","roadAddress":"서울 강남구 테헤란로 1"}'
order() {  # order 요청키 본문(items 등) → 주문번호 (결제 전)
  local s t f
  s=$(call "$A" POST /api/orders/sheet "{$2}")
  t=$(echo "$s" | sed '$d' | grep -o '"notice":{"termsId":[0-9]*' | grep -o '[0-9]*$')
  f=$(echo "$s" | sed '$d' | grep -o '"pricing":{[^}]*' | grep -o '"finalAmount":[0-9]*' | cut -d: -f2)
  val "$(call "$A" POST /api/orders "{$2,$ADDR,\"agreed\":true,\"termsId\":$t,\"requestKey\":\"dp-$ID-$1\",\"expectedFinalAmount\":$f}")" orderNo
}
pay() { call "$A" POST /api/orders/$1/pay '{"cardCompanyCode":"C03","installmentMonths":0,"idempotencyKey":"dp-'$ID'-'$1'","simulateDecline":false}' > /dev/null; }
stock() { SQL "SELECT STOCK_QTY FROM PRODUCT_OPTION WHERE PRODUCT_ID = $1 AND OPTION_SEQ = 1"; }

call "$A" GET /api/auth/csrf > /dev/null
fresh() { local j=$(mktemp); call "$j" GET /api/auth/csrf > /dev/null; echo "$j"; }   # 새 브라우저 (CSRF 쿠키만)
ID="a$(date +%H%M%S)$RANDOM"; ID=${ID:0:20}; PHONE="010-$(printf %04d $((RANDOM % 10000)))-$(printf %04d $((RANDOM % 10000)))"
CODE=$(call "$A" POST /api/auth/phone/send '{"phone":"'$PHONE'"}' | grep -o '"devCode":"[0-9]*"' | grep -o '[0-9]\{6\}')
call "$A" POST /api/auth/phone/verify '{"phone":"'$PHONE'","code":"'$CODE'"}' > /dev/null
TERMS=$(curl -s "$B/api/terms/signup" | grep -o '"termsId":[0-9]*' | cut -d: -f2 | paste -sd, -)
call "$A" POST /api/members '{"loginId":"'$ID'","password":"abcd1234","memberName":"문제시험","memberPhone":"'$PHONE'","agreedTermsIds":['$TERMS']}' > /dev/null
call "$A" POST /api/auth/login '{"loginId":"'$ID'","password":"abcd1234"}' > /dev/null

# 관리자 두 명 (쿠키 따로)
J1=$(mktemp); J2=$(mktemp); J3=$(mktemp)
for j in $J1 $J2 $J3; do call "$j" GET /api/auth/csrf > /dev/null; done
J1=$(mktemp); J3=$(mktemp)
for j in $J1 $J3; do call "$j" GET /api/auth/csrf > /dev/null; done
alogin "$J1" '{"adminId":"admin01","password":"admin1234!"}' > /dev/null
alogin "$J3" '{"adminId":"admin03","password":"admin1234!"}' > /dev/null
P=/api/admin/delivery-problems

NO=$(order 1 '"items":[{"productId":101,"optionSeq":1,"quantity":1},{"productId":105,"optionSeq":1,"quantity":1}],"usePoint":0')
pay "$NO"
BOX=$(val "$(call "$J1" POST /api/admin/orders/$NO/boxes '{"lines":[{"orderCode":1,"qty":1},{"orderCode":2,"qty":1}]}')" dispatchId)
ITEM=$(SQL "SELECT DISPATCH_ITEM_ID FROM DISPATCH_ITEM WHERE DISPATCH_ID = $BOX AND ORDER_CODE = 2")
TRK="7$(date +%H%M%S)$(printf %05d $RANDOM)"
call "$J1" PUT /api/admin/boxes/$BOX/tracking '{"carrierCode":"04","trackingNo":"'$TRK'"}' > /dev/null

check "권한 없는 관리자(admin03) → 목록 못 봄" 403 'ADMIN_MENU' "$(call "$J3" GET $P)"
check "문제 종류·처리단계" 200 '"code":"PRODUCT_DAMAGED".*"steps":{.*"PRODUCT_LOST":\[{' "$(call "$J1" GET $P/types)"
check "보내기 전 상자에 분실(발송 뒤에만)" 409 'BOX_NOT_SENT' "$(call "$J1" POST $P '{"dispatchId":'$BOX',"typeCode":"PRODUCT_LOST"}')"
check "보내기 전에도 되는 문제(주소오류)" 201 '"problemId"' "$(call "$J1" POST $P '{"dispatchId":'$BOX',"typeCode":"INVALID_ADDRESS","detail":"동 호수 없음"}')"
call "$J1" POST /api/admin/boxes/$BOX/ship > /dev/null

check "없는 문제 종류" 400 '문제 종류' "$(call "$J1" POST $P '{"dispatchId":'$BOX',"typeCode":"NOPE"}')"
check "상품 문제인데 상품을 안 고름" 400 '상품을 골라' "$(call "$J1" POST $P '{"dispatchId":'$BOX',"typeCode":"PRODUCT_DAMAGED"}')"
check "생긴 때가 미래" 400 '지금보다 뒤' "$(call "$J1" POST $P '{"dispatchId":'$BOX',"typeCode":"RECIPIENT_ABSENT","occurredAt":"2099-01-01T00:00:00"}')"
check "없는 상자" 404 '' "$(call "$J1" POST $P '{"dispatchId":999999999,"typeCode":"RECIPIENT_ABSENT"}')"
check "다른 상자의 상품 (DB -20114)" 409 '' "$(call "$J1" POST $P '{"dispatchId":'$BOX',"dispatchItemId":1,"typeCode":"PRODUCT_DAMAGED"}')"
R=$(call "$J1" POST $P '{"dispatchId":'$BOX',"dispatchItemId":'$ITEM',"typeCode":"PRODUCT_DAMAGED","detail":"셔츠 단추 깨짐 (고객 사진)"}')
check "파손 접수 (상품 하나)" 201 '"problemId"' "$R"; P1=$(val "$R" problemId)
same "접수 · 담당 · 기본 책임(택배사)" "접수	admin01	택배사	$ITEM" "$(SQL "SELECT PROBLEM_STATUS, ADMIN_ID, RESPONSIBLE, DISPATCH_ITEM_ID FROM DELIVERY_PROBLEM WHERE DELIVERY_PROBLEM_ID = $P1")"
check "같은 상자·상품에 처리 중인 같은 문제" 409 'PROBLEM_DUP' "$(call "$J1" POST $P '{"dispatchId":'$BOX',"dispatchItemId":'$ITEM',"typeCode":"PRODUCT_DAMAGED"}')"
R=$(call "$J1" POST $P '{"dispatchId":'$BOX',"typeCode":"RECIPIENT_ABSENT","dispatchItemId":'$ITEM'}')
check "상자 문제(수취인부재)는 상품을 골라도 상자로" 201 '"problemId"' "$R"; P2=$(val "$R" problemId)
same "상자 문제 → 발송상품 비움" "NULL" "$(SQL "SELECT IFNULL(DISPATCH_ITEM_ID, 'NULL') FROM DELIVERY_PROBLEM WHERE DELIVERY_PROBLEM_ID = $P2")"

check "목록(처리 안 끝난 것): 주문번호로" 200 "\"problemId\":$P1.*\"orderNo\":\"$NO\"" "$(call "$J1" GET "$P?q=$NO")"
check "목록 숫자" 200 '"summary":{"open":[1-9]' "$(call "$J1" GET $P)"
check "상세: 처리단계·기록(접수)" 200 '"status":"접수".*"steps":\[{"stepNo":1.*"history":\[{.*"newStatus":"접수"' "$(call "$J1" GET $P/$P1)"

check "모르는 할 일" 400 '한 일을' "$(call "$J1" POST $P/$P1/actions '{"actionType":"춤추기","content":"x"}')"
check "내용 없이 기록" 400 '무엇을 했는지' "$(call "$J1" POST $P/$P1/actions '{"actionType":"원인확인"}')"
check "보류하지 않은 문제를 재개" 409 '보류한 문제만' "$(call "$J1" POST $P/$P1/actions '{"actionType":"재개","content":"x"}')"
check "원인 확인 기록" 204 '' "$(call "$J1" POST $P/$P1/actions '{"actionType":"원인확인","content":"택배사 집하 사진에 이미 파손"}')"
check "증빙 등록 기록 (파손의 1단계)" 204 '' "$(call "$J1" POST $P/$P1/actions '{"actionType":"증빙등록","content":"고객 사진 3장 받음"}')"
same "처리중 + 배송이력(관리자·할일)" "처리중|관리자	원인확인	admin01	택배사 집하 사진에 이미 파손" "$(SQL "SELECT PROBLEM_STATUS FROM DELIVERY_PROBLEM WHERE DELIVERY_PROBLEM_ID = $P1")|$(SQL "SELECT SOURCE, ACTION_TYPE, ADMIN_ID, CONTENT FROM SHIPMENT_HISTORY WHERE DELIVERY_PROBLEM_ID = $P1 AND ACTION_TYPE = '원인확인'")"
check "보류는 다음 할 일 시각이 있어야" 400 '다음 할 일 시각' "$(call "$J1" POST $P/$P1/actions '{"actionType":"보류","content":"택배사 답 기다림"}')"
NEXT=$(date -d '+1 day' '+%Y-%m-%dT10:00:00')
check "보류 (내일 다시)" 204 '' "$(call "$J1" POST $P/$P1/actions '{"actionType":"보류","content":"택배사 답 기다림","nextActionAt":"'$NEXT'"}')"
same "보류 · 다음 할 일 시각" "보류	${NEXT/T/ }" "$(SQL "SELECT PROBLEM_STATUS, NEXT_ACTION_AT FROM DELIVERY_PROBLEM WHERE DELIVERY_PROBLEM_ID = $P1")"
check "목록: 보류 숫자" 200 '"held":[1-9]' "$(call "$J1" GET $P)"
check "재개" 204 '' "$(call "$J1" POST $P/$P1/actions '{"actionType":"재개","content":"택배사 보상 승인"}')"
check "단계 완료 표시 (1단계 증빙등록)" 200 '"actionType":"증빙등록","required":[a-z]*,"guide":[^}]*"done":true' "$(call "$J1" GET $P/$P1)"

check "보상은 책임이 있어야 (책임 비움)" 400 '누구 책임' "$(call "$J1" POST $P/$P1/resolve '{"resolutionType":"보상","responsible":""}')"
check "모르는 해결방법" 400 '해결방법' "$(call "$J1" POST $P/$P1/resolve '{"resolutionType":"없음"}')"
check "해결 (재발송, 택배사 책임, 메모)" 204 '' "$(call "$J1" POST $P/$P1/resolve '{"resolutionType":"재발송","responsible":"택배사","note":"새 셔츠 다시 보냄"}')"
same "해결 · 해결방법 · 해결일시 · 다음 할 일 없음" "해결	재발송	택배사	1	NULL" "$(SQL "SELECT PROBLEM_STATUS, RESOLUTION_TYPE, RESPONSIBLE, RESOLVED_AT IS NOT NULL, IFNULL(NEXT_ACTION_AT, 'NULL') FROM DELIVERY_PROBLEM WHERE DELIVERY_PROBLEM_ID = $P1")"
check "해결한 문제에 기록" 409 'PROBLEM_CLOSED' "$(call "$J1" POST $P/$P1/actions '{"actionType":"전화","content":"x"}')"
check "해결한 문제 취소" 409 'PROBLEM_CLOSED' "$(call "$J1" POST $P/$P1/cancel '{"reason":"x"}')"

check "취소는 이유가 있어야" 400 '왜 취소' "$(call "$J1" POST $P/$P2/cancel '{"reason":" "}')"
check "잘못 접수 취소" 204 '' "$(call "$J1" POST $P/$P2/cancel '{"reason":"다른 상자와 헷갈림"}')"
same "취소 · 이유" "취소	다른 상자와 헷갈림" "$(SQL "SELECT PROBLEM_STATUS, CANCEL_REASON FROM DELIVERY_PROBLEM WHERE DELIVERY_PROBLEM_ID = $P2")"
check "목록(해결)에 보임" 200 "\"problemId\":$P1" "$(call "$J1" GET "$P?status=%ED%95%B4%EA%B2%B0&q=$NO")"
check "상태 값 확인" 400 '상태' "$(call "$J1" GET "$P?status=zzz")"
check "권한 없는 관리자 → 접수 못 함" 403 'ADMIN_MENU' "$(call "$J3" POST $P '{"dispatchId":'$BOX',"typeCode":"TRANSIT_DELAYED"}')"
same "상태 바뀔 때마다 배송이력 (접수·처리중·보류·처리중·해결)" "5" "$(SQL "SELECT COUNT(*) FROM SHIPMENT_HISTORY WHERE DELIVERY_PROBLEM_ID = $P1 AND ACTION_TYPE = '상태변경'")"
same "관리자기록 (등록·수정)" "1	5" "$(SQL "SELECT SUM(LOG_TYPE = '등록'), SUM(LOG_TYPE = '수정') FROM ADMIN_LOG WHERE MENU = '배송' AND TARGET_TYPE = '배송문제' AND TARGET_KEY = '$P1'")"

rm -f "$A" "$A.body" "$J1" "$J1.body" "$J3" "$J3.body"
echo "결과: 통과 $OK, 실패 $NG"
[ "$NG" = 0 ]

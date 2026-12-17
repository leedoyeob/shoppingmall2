#!/bin/bash
# 기타비용 API 시험 (2026-12-16). 백엔드가 local 프로필로 떠 있어야 함 (샘플 관리자 비밀번호 admin1234!)
# 사용법: bash tests/api/cost_smoke.sh [주소]
B=${1:-http://localhost:8081}
. "$(dirname "$0")/admin_login.sh"
# 관리자: admin02 비용관리 처리 / admin01 비용관리 권한 없음. 넣은 비용은 시험 뒤 취소로 남김 (지우기 없음)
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
call "$A" GET /api/auth/csrf > /dev/null
J1=$(mktemp); J2=$(mktemp)
for j in $J1 $J2; do call "$j" GET /api/auth/csrf > /dev/null; done
alogin "$J1" '{"adminId":"admin01","password":"admin1234!"}' > /dev/null
alogin "$J2" '{"adminId":"admin02","password":"admin1234!"}' > /dev/null
C=/api/admin/costs
TODAY=$(date +%F); YDAY=$(date -d '-1 day' +%F); TMRW=$(date -d '+1 day' +%F)
MEMO="시험 $(date +%H%M%S)$RANDOM"

check "권한 없는 관리자(admin01) → 목록 못 봄" 403 'ADMIN_MENU' "$(call "$J1" GET $C)"
check "목록 (이번 달 기본) · 종류" 200 '"types":\["택배운임","포장재","광고비","인건비","임대료","기타"\].*"from":"'${TODAY:0:8}'01"' "$(call "$J2" GET $C)"
BEFORE=$(val "$(call "$J2" GET "$C?from=$YDAY&to=$YDAY")" total)

check "종류 없음" 400 '종류를 골라' "$(call "$J2" POST $C '{"costDate":"'$YDAY'","costType":"커피","amount":1000}')"
check "0원" 400 '1원 이상' "$(call "$J2" POST $C '{"costDate":"'$YDAY'","costType":"광고비","amount":0}')"
check "내일 비용" 400 '오늘보다 뒤' "$(call "$J2" POST $C '{"costDate":"'$TMRW'","costType":"광고비","amount":1000}')"
check "날짜 없음" 400 '생긴 날' "$(call "$J2" POST $C '{"costType":"광고비","amount":1000}')"
check "자릿수 실수" 400 '너무 큽니다' "$(call "$J2" POST $C '{"costDate":"'$YDAY'","costType":"광고비","amount":99999999999}')"
check "권한 없는 관리자 → 못 넣음" 403 'ADMIN_MENU' "$(call "$J1" POST $C '{"costDate":"'$YDAY'","costType":"광고비","amount":1000}')"
R=$(call "$J2" POST $C '{"costDate":"'$YDAY'","costType":"광고비","amount":120000,"memo":"'"$MEMO"'"}')
check "넣기 (어제 광고비 12만)" 201 '"costId"' "$R"; ID=$(val "$R" costId)
same "DB: 정상 · 입력관리자 · 날짜" "정상	admin02	$YDAY 00:00:00	120000" "$(SQL "SELECT COST_STATUS, ADMIN_ID, COST_DATE, AMOUNT FROM OTHER_COST WHERE COST_ID = $ID")"
same "이력(등록) + 관리자기록(DB가 남김)" "등록|1" "$(SQL "SELECT GROUP_CONCAT(CHANGE_TYPE) FROM OTHER_COST_HISTORY WHERE COST_ID = $ID")|$(SQL "SELECT COUNT(*) FROM ADMIN_LOG WHERE MENU = '비용관리' AND LOG_TYPE = '등록' AND TARGET_KEY = '$ID'")"
check "어제 합계에 더해짐" 200 "\"total\":$((BEFORE + 120000))" "$(call "$J2" GET "$C?from=$YDAY&to=$YDAY")"
check "목록: 종류별 합계 · 행" 200 '"byType":\[.*"costType":"광고비".*"costId":'$ID',' "$(call "$J2" GET "$C?from=$YDAY&to=$YDAY&type=%EA%B4%91%EA%B3%A0%EB%B9%84")"

check "고치기: 이유 없음" 400 '왜 고치는지' "$(call "$J2" PUT $C/$ID '{"costDate":"'$YDAY'","costType":"광고비","amount":100000,"memo":"'"$MEMO"'"}')"
check "고치기: 바뀐 것 없음" 400 '바뀐 내용이 없' "$(call "$J2" PUT $C/$ID '{"costDate":"'$YDAY'","costType":"광고비","amount":120000,"memo":"'"$MEMO"'","reason":"x"}')"
check "고치기: 금액·날짜 (이유 남김)" 204 '' "$(call "$J2" PUT $C/$ID '{"costDate":"'$TODAY'","costType":"광고비","amount":100000,"memo":"'"$MEMO"'","reason":"영수증 다시 보니 10만"}')"
same "이력(수정): 전·후·이유" "수정	120000	100000	$YDAY	$TODAY	영수증 다시 보니 10만" "$(SQL "SELECT CHANGE_TYPE, BEFORE_AMOUNT, AFTER_AMOUNT, DATE(BEFORE_COST_DATE), DATE(AFTER_COST_DATE), CHANGE_REASON FROM OTHER_COST_HISTORY WHERE COST_ID = $ID AND CHANGE_TYPE = '수정'")"
check "어제 합계에서 빠짐" 200 "\"total\":$BEFORE," "$(call "$J2" GET "$C?from=$YDAY&to=$YDAY")"
check "상세: 이력 2줄" 200 '"cost":{"costId":'$ID'.*"history":\[{"changeType":"등록".*{"changeType":"수정"' "$(call "$J2" GET $C/$ID)"

check "취소: 이유 없음" 400 '왜 취소' "$(call "$J2" POST $C/$ID/cancel '{"reason":""}')"
check "취소" 204 '' "$(call "$J2" POST $C/$ID/cancel '{"reason":"시험 비용"}')"
same "취소 · 취소관리자 · 이유" "취소	admin02	시험 비용" "$(SQL "SELECT COST_STATUS, CANCEL_ADMIN_ID, CANCEL_REASON FROM OTHER_COST WHERE COST_ID = $ID")"
check "다시 취소" 409 'COST_CANCELED' "$(call "$J2" POST $C/$ID/cancel '{"reason":"또"}')"
check "취소한 비용 고치기" 409 'COST_CANCELED' "$(call "$J2" PUT $C/$ID '{"costDate":"'$TODAY'","costType":"기타","amount":1,"reason":"x"}')"
check "취소 목록에 보임 · 합계에는 없음" 200 '"costId":'$ID',.*"status":"취소"' "$(call "$J2" GET "$C?from=$TODAY&to=$TODAY&status=%EC%B7%A8%EC%86%8C")"
check "없는 비용" 404 '' "$(call "$J2" GET $C/999999999)"
check "기간 거꾸로" 400 '기간' "$(call "$J2" GET "$C?from=$TODAY&to=$YDAY")"
check "직접 고치면 DB가 막음 (-20609)" 0 '' "$(SQL "UPDATE OTHER_COST SET AMOUNT = 1 WHERE COST_ID = $ID" | grep -q 20609 && printf '\n0')"

rm -f "$A" "$A.body" "$J1" "$J1.body" "$J2" "$J2.body"
echo "결과: 통과 $OK, 실패 $NG"
[ "$NG" = 0 ]

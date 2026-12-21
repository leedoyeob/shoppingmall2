#!/bin/bash
# 택배사 · 택배계약 관리 시험 (2026-12-21, 메뉴 '배송')
# 사용법: bash tests/api/carrier_smoke.sh [주소]   (백엔드 local 프로필)
B=${1:-http://localhost:8081}
OK=0; NG=0
SQL() { docker exec ${MYSQL_C:-mysql84} mysql -uroot -proot --default-character-set=utf8mb4 --init-command="SET collation_connection = utf8mb4_0900_as_cs" -N shop -e "$1" 2>&1 | grep -v "Using a password"; }
xsrf() { awk '$6 == "XSRF-TOKEN" { print $7 }' "$1" | tail -1; }
call() {  # call 쿠키파일 방법 경로 [본문]
  local j=$1 m=$2 p=$3 d=$4
  if [ -n "$d" ]; then printf '%s' "$d" > "$j.body"
    curl -s -b "$j" -c "$j" -X "$m" -H "Content-Type: application/json; charset=UTF-8" -H "X-XSRF-TOKEN: $(xsrf "$j")" --data-binary "@$j.body" -w '\n%{http_code}' "$B$p"
  else curl -s -b "$j" -c "$j" -X "$m" -H "X-XSRF-TOKEN: $(xsrf "$j")" -w '\n%{http_code}' "$B$p"; fi
}
. "$(dirname "$0")/admin_login.sh"
check() {
  local name=$1 want=$2 grepfor=$3 out=$4
  local code=$(echo "$out" | tail -1) body=$(echo "$out" | sed '$d')
  if [ "$code" = "$want" ] && echo "$body" | grep -q -- "$grepfor"; then OK=$((OK+1)); echo "OK  $name"
  else NG=$((NG+1)); echo "NG  $name  (상태 $code, 기대 $want/$grepfor) ${body:0:400}"; fi
}
same() { if [ "$2" = "$3" ]; then OK=$((OK+1)); echo "OK  $1 ($3)"; else NG=$((NG+1)); echo "NG  $1: 기대 [$2] 실제 [$3]"; fi; }
val() { echo "$1" | sed '$d' | grep -o "\"$2\":[^,}]*" | head -1 | cut -d: -f2- | tr -d '"'; }
fresh() { local j; j=$(mktemp); call "$j" GET /api/auth/csrf > /dev/null; echo "$j"; }
d() { date -d "$1 day" +%F; }

S=$(date +%H%M%S)
CODE="T$S"
JA=$(fresh); JO=$(fresh)
alogin "$JA" '{"adminId":"admin02","password":"admin1234!"}' > /dev/null   # 배송 처리
alogin "$JO" '{"adminId":"admin03","password":"admin1234!"}' > /dev/null   # 주문 조회만

contract() {  # contract 시작일 [끝일] [상자운임] [담당자]
  local end=${2:+\"$2\"}
  printf '{"startDate":"%s","endDate":%s,"boxFare":%s,"pickupFare":2500,"jejuExtraFare":3000,"islandExtraFare":5000,"pickupCutoff":"16:00","pickupVisitDays":2,"lossLimit":500000,"settleCycle":"월말","managerName":"%s","managerPhone":"010-1234-5678","memo":null}' \
    "$1" "${end:-null}" "${3:-2300}" "${4:-김담당}"
}

echo "── 권한·목록"
check "배송 권한 없으면 못 봄" 403 '' "$(call "$JO" GET /api/admin/carriers)"
R=$(call "$JA" GET /api/admin/carriers)
check "목록 (CJ대한통운, 지금 계약 있음)" 200 '"carrierCode":"04"' "$R"
echo "$R" | grep -q '"carrierCode":"04"[^}]*}[^]]*"currentContractId":1' && { OK=$((OK+1)); echo "OK  CJ 지금 계약 = #1"; } || { NG=$((NG+1)); echo "NG  CJ 지금 계약이 #1이 아님"; }

echo "── 택배사"
check "코드 형식 틀림" 400 'CARRIER_CODE' "$(call "$JA" POST /api/admin/carriers '{"carrierCode":"a b","carrierName":"x","carrierType":"택배"}')"
check "조회 주소에 {운송장번호} 없음" 400 'TRACKING_URL' "$(call "$JA" POST /api/admin/carriers "{\"carrierCode\":\"$CODE\",\"carrierName\":\"시험택배$S\",\"carrierType\":\"택배\",\"trackingUrlTemplate\":\"https://x.example/track\"}")"
check "택배사 추가" 201 "\"carrierCode\":\"$CODE\"" "$(call "$JA" POST /api/admin/carriers "{\"carrierCode\":\"$CODE\",\"carrierName\":\"시험택배$S\",\"carrierType\":\"택배\",\"csPhone\":\"1588-0000\",\"trackingUrlTemplate\":\"https://x.example/t?no={운송장번호}\"}")"
check "같은 코드 다시" 400 'CARRIER_DUP' "$(call "$JA" POST /api/admin/carriers "{\"carrierCode\":\"$CODE\",\"carrierName\":\"다른이름$S\",\"carrierType\":\"택배\"}")"
check "같은 이름 다시" 400 'CARRIER_NAME_DUP' "$(call "$JA" POST /api/admin/carriers "{\"carrierCode\":\"U$S\",\"carrierName\":\"시험택배$S\",\"carrierType\":\"택배\"}")"
check "택배사 고치기 (고객센터 번호)" 204 '' "$(call "$JA" PUT /api/admin/carriers/$CODE "{\"carrierName\":\"시험택배$S\",\"carrierType\":\"퀵\",\"csPhone\":\"1588-9999\",\"trackingUrlTemplate\":null,\"useYn\":\"Y\"}")"
same "고쳐도 종류는 그대로 (택배)" "택배|1588-9999" "$(SQL "SELECT CONCAT(CARRIER_TYPE, '|', CS_PHONE) FROM CARRIER WHERE CARRIER_CODE = '$CODE'")"
check "퀵업체에는 계약 못 넣음" 400 'CONTRACT_QUICK' "$(call "$JA" POST /api/admin/carriers/QUICK1/contracts "$(contract "$(d 1)")")"

echo "── 계약 넣기"
R=$(call "$JA" POST /api/admin/carriers/$CODE/contracts "$(contract "$(d -30)")")
check "첫 계약 (30일 전부터, 끝 없음)" 201 '"contractId"' "$R"; KA=$(val "$R" contractId)
check "운임 음수" 400 'CONTRACT_FARE' "$(call "$JA" POST /api/admin/carriers/$CODE/contracts "$(contract "$(d 10)" '' -1)")"
check "집하 마감 형식" 400 'CONTRACT_CUTOFF' "$(call "$JA" POST /api/admin/carriers/$CODE/contracts "$(contract "$(d 10)" | sed 's/"16:00"/"4pm"/')")"
R=$(call "$JA" POST /api/admin/carriers/$CODE/contracts "$(contract "$(d 10)" '' 2500)")
check "새 계약 (10일 뒤부터, 운임 2500)" 201 '"contractId"' "$R"; KB=$(val "$R" contractId)
same "이어지던 계약은 새 계약 전날로 끝남" "$(d 9)" "$(SQL "SELECT DATE(END_DATE) FROM CARRIER_CONTRACT WHERE CONTRACT_ID = $KA")"
same "끝낸 것도 작업 기록에" 1 "$(SQL "SELECT COUNT(*) FROM ADMIN_LOG WHERE TARGET_TYPE = '택배계약' AND TARGET_KEY = '$CODE #$KA' AND LOG_TYPE = '수정' AND NEW_VALUE LIKE '%새 계약 시작%'")"
check "새 계약보다 앞서 시작하는 또 다른 계약 → 겹침" 400 'CONTRACT_OVERLAP' "$(call "$JA" POST /api/admin/carriers/$CODE/contracts "$(contract "$(d 5)")")"
same "겹침으로 막히면 아무것도 안 바뀜" "$(d 9)|2" "$(SQL "SELECT CONCAT(DATE(MAX(CASE WHEN CONTRACT_ID = $KA THEN END_DATE END)), '|', COUNT(*)) FROM CARRIER_CONTRACT WHERE CARRIER_CODE = '$CODE'")"

echo "── 계약 고치기·지우기"
check "시작한 계약의 운임은 못 바꿈" 400 'CONTRACT_STARTED' "$(call "$JA" PUT /api/admin/carriers/contracts/$KA "$(contract "$(d -30)" "$(d 9)" 9999)")"
check "시작한 계약의 담당자는 바꿈" 204 '' "$(call "$JA" PUT /api/admin/carriers/contracts/$KA "$(contract "$(d -30)" "$(d 9)" 2300 박담당)")"
check "끝일이 시작일보다 앞" 400 'CONTRACT_END' "$(call "$JA" PUT /api/admin/carriers/contracts/$KA "$(contract "$(d -30)" "$(d -31)" 2300 박담당)")"
check "시작 전 계약은 운임도 바꿈" 204 '' "$(call "$JA" PUT /api/admin/carriers/contracts/$KB "$(contract "$(d 10)" '' 2600)")"
check "시작 전 계약을 지난날로 옮길 수 없음" 400 'CONTRACT_START' "$(call "$JA" PUT /api/admin/carriers/contracts/$KB "$(contract "$(d -1)" '' 2600)")"
check "시작한 계약은 못 지움" 400 'CONTRACT_STARTED' "$(call "$JA" DELETE /api/admin/carriers/contracts/$KA)"
check "시작 전 계약은 지움" 204 '' "$(call "$JA" DELETE /api/admin/carriers/contracts/$KB)"
check "끝일을 비워 다시 계속" 204 '' "$(call "$JA" PUT /api/admin/carriers/contracts/$KA "$(contract "$(d -30)" '' 2300 박담당)")"
same "계약 하나, 끝 없음, 담당자 바뀜" "1|1|박담당" "$(SQL "SELECT CONCAT(COUNT(*), '|', SUM(END_DATE IS NULL), '|', MAX(MANAGER_NAME)) FROM CARRIER_CONTRACT WHERE CARRIER_CODE = '$CODE'")"
check "조회만 권한은 못 고침" 403 '' "$(call "$JO" PUT /api/admin/carriers/contracts/$KA "$(contract "$(d -30)")")"

echo "── 이미 보낸 상자보다 계약끝일을 앞으로 못 당김"
LAST=$(SQL "SELECT DATE(MAX(IFNULL(TRACKING_REGISTERED_AT, CREATED_AT))) FROM DISPATCH WHERE CARRIER_CODE = '04' AND DELIVERY_METHOD = '계약택배'")
if [ -n "$LAST" ] && [ "$LAST" != "NULL" ]; then
  K1=$(SQL "SELECT CONCAT(DATE(START_DATE), '|', BOX_FARE, '|', PICKUP_FARE, '|', JEJU_EXTRA_FARE, '|', ISLAND_EXTRA_FARE, '|', PICKUP_CUTOFF, '|', PICKUP_VISIT_DAYS, '|', LOSS_LIMIT, '|', SETTLE_CYCLE, '|', MANAGER_NAME, '|', MANAGER_PHONE) FROM CARRIER_CONTRACT WHERE CONTRACT_ID = 1")
  IFS='|' read -r ST BF PF JF IF CO VD LL SC MN MP <<< "$K1"
  BODY="{\"startDate\":\"$ST\",\"endDate\":\"$(date -d "$LAST -1 day" +%F)\",\"boxFare\":$BF,\"pickupFare\":$PF,\"jejuExtraFare\":$JF,\"islandExtraFare\":$IF,\"pickupCutoff\":\"$CO\",\"pickupVisitDays\":$VD,\"lossLimit\":$LL,\"settleCycle\":\"$SC\",\"managerName\":\"$MN\",\"managerPhone\":\"$MP\",\"memo\":null}"
  check "CJ 계약끝일을 마지막 계약택배($LAST) 전날로 → 막힘" 400 'CONTRACT_USED' "$(call "$JA" PUT /api/admin/carriers/contracts/1 "$BODY")"
  same "CJ 계약은 그대로 (끝 없음)" "NULL" "$(SQL "SELECT IFNULL(END_DATE, 'NULL') FROM CARRIER_CONTRACT WHERE CONTRACT_ID = 1")"
else
  echo "--  CJ 계약택배 상자가 없어 건너뜀"
fi

echo "── 작업 기록"
same "택배사 등록·수정 기록" 2 "$(SQL "SELECT COUNT(*) FROM ADMIN_LOG WHERE TARGET_TYPE = '택배사' AND TARGET_KEY = '$CODE' AND MENU = '배송'")"
same "계약 등록 2·삭제 1 기록" "2|1" "$(SQL "SELECT CONCAT(SUM(LOG_TYPE = '등록'), '|', SUM(LOG_TYPE = '취소')) FROM ADMIN_LOG WHERE TARGET_TYPE = '택배계약' AND TARGET_KEY LIKE '$CODE #%'")"

# 정리: 시험 택배사는 상자가 없으니 지움 (기록은 남김)
SQL "DELETE FROM CARRIER_CONTRACT WHERE CARRIER_CODE = '$CODE'; DELETE FROM CARRIER WHERE CARRIER_CODE = '$CODE'"
same "시험 택배사 정리" 0 "$(SQL "SELECT COUNT(*) FROM CARRIER WHERE CARRIER_CODE = '$CODE'")"

echo "── 결과: 통과 $OK / 실패 $NG"
[ "$NG" -eq 0 ]

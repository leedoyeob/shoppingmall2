#!/bin/bash
# 관리자 대시보드·통계 API 시험 (2026-12-09). 백엔드가 local 프로필로 떠 있어야 함 (샘플 관리자 비밀번호 admin1234!)
# 사용법: bash tests/api/stats_smoke.sh [주소]
# 권한(샘플): admin01 통계 조회만 / admin02 통계·손익통계 처리 / admin03 통계 없음
# 주문 하나를 결제하고 새로 고침 → 오늘 숫자·일별 매출·상품 순위에 들어오는지. 샘플 재고가 줄어듦 → tests/mysql/run.sh로 되돌림
B=${1:-http://localhost:8081}
. "$(dirname "$0")/admin_login.sh"
A=$(mktemp); OK=0; NG=0
. "$(dirname "$0")/sql_helper.sh"   # SQL "…" (출력 잃어버림 다시 조회)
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
same() { if [ "$2" = "$3" ]; then OK=$((OK+1)); echo "OK  $1 ($3)"; else NG=$((NG+1)); echo "NG  $1: 기대 [$2] 실제 [$3]"; fi; }
val() { echo "$1" | sed '$d' | grep -o "\"$2\":[^,}]*" | head -1 | cut -d: -f2- | tr -d '"'; }
total() { awk '{s+=$1} END {print s+0}'; }
TODAY=$(SQL "SELECT CURDATE()")

J1=$(mktemp); J2=$(mktemp); J3=$(mktemp)
for j in $A $J1 $J2 $J3; do call "$j" GET /api/auth/csrf > /dev/null; done
for i in 1 2 3; do eval j=\$J$i; alogin "$j" '{"adminId":"admin0'$i'","password":"admin1234!"}' > /dev/null; done

# ── 권한
check "로그인 안 하면 막음" 401 'LOGIN_REQUIRED' "$(call "$A" GET /api/admin/stats/overview)"
check "통계 권한 없는 관리자(admin03) 막음" 403 "'통계' 메뉴를 볼 권한" "$(call "$J3" GET /api/admin/stats/overview)"
check "조회 권한(admin01): 대시보드" 200 '"today":{"baseDate":"'$TODAY'"' "$(call "$J1" GET /api/admin/stats/overview)"
check "조회 권한(admin01): 새로 고침 못 함" 403 '조회만 가능' "$(call "$J1" POST /api/admin/stats/refresh)"
check "손익통계 권한 없음(admin01)" 403 "'손익통계' 메뉴" "$(call "$J1" GET /api/admin/stats/profit)"
check "손익통계(admin02)" 200 '"daily":\[' "$(call "$J2" GET /api/admin/stats/profit)"

# ── 기간
R=$(call "$J1" GET /api/admin/stats/sales)
check "기본 기간 = 오늘까지 30일" 200 '"to":"'$TODAY'","days":30' "$R"
check "시작일 > 끝날" 400 '시작일이 끝날보다' "$(call "$J1" GET "/api/admin/stats/sales?from=2026-12-05&to=2026-12-01")"
check "1년 넘는 기간" 400 '1년(366일)' "$(call "$J1" GET "/api/admin/stats/sales?from=2025-01-01&to=2026-12-01")"
check "날짜 모양 틀림" 400 '' "$(call "$J1" GET "/api/admin/stats/sales?from=2026-13-01")"

# ── 숫자가 요약 표와 같은지 (샘플 기간 11-26~12-01)
R=$(call "$J1" GET "/api/admin/stats/sales?from=2026-11-26&to=2026-12-01")
check "샘플 기간 매출" 200 '"daily":\[{"salesDate":"2026-11-26"' "$R"
SUMNET=$(echo "$R" | sed '$d' | grep -o '"daily":\[[^]]*\]' | grep -o '"netSales":-\?[0-9]*' | cut -d: -f2 | total)
same "일별 순매출 합 = 요약 표" "$(SQL "SELECT SUM(NET_SALES) FROM MV_DAILY_SALES WHERE SALES_DATE BETWEEN '2026-11-26' AND '2026-12-01'")" "$SUMNET"
SUMM=$(echo "$R" | sed '$d' | grep -o '"byMethod":\[[^]]*\]' | grep -o '"net":-\?[0-9]*' | cut -d: -f2 | total)
same "결제수단별 순매출 합 = 일별 합" "$SUMNET" "$SUMM"
SUMC=$(echo "$R" | sed '$d' | grep -o '"byChannel":\[[^]]*\]' | grep -o '"net":-\?[0-9]*' | cut -d: -f2 | total)
same "판매경로별 순매출 합 = 일별 합" "$SUMNET" "$SUMC"
check "상품 순위 (금액순)" 200 '"products":\[{"productId":' "$R"
check "상품 순위 (수량순)" 200 '"products":\[{"productId":' "$(call "$J1" GET "/api/admin/stats/sales?from=2026-11-26&to=2026-12-01&sort=qty")"
check "장바구니 통계" 200 '"conversion":\[' "$(call "$J1" GET /api/admin/stats/cart)"

# ── 주문 하나 결제 → 새로 고침 전엔 기간 통계에 없고(오늘 숫자는 바로), 새로 고침 뒤엔 들어옴
ID="st$(date +%H%M%S)$RANDOM"; ID=${ID:0:20}; PHONE="010-$(printf %04d $((RANDOM % 10000)))-$(printf %04d $((RANDOM % 10000)))"
CODE=$(call "$A" POST /api/auth/phone/send '{"phone":"'$PHONE'"}' | grep -o '"devCode":"[0-9]*"' | grep -o '[0-9]\{6\}')
call "$A" POST /api/auth/phone/verify '{"phone":"'$PHONE'","code":"'$CODE'"}' > /dev/null
TERMS=$(curl -s "$B/api/terms/signup" | grep -o '"termsId":[0-9]*' | cut -d: -f2 | paste -sd, -)
call "$A" POST /api/members '{"loginId":"'$ID'","password":"shop-test-77","memberName":"통계시험","memberPhone":"'$PHONE'","agreedTermsIds":['$TERMS']}' > /dev/null
call "$A" POST /api/auth/login '{"loginId":"'$ID'","password":"shop-test-77"}' > /dev/null
before=$(val "$(call "$J1" GET /api/admin/stats/overview)" payAmount)
# 기준을 새로 고친 뒤 잼 (앞서 다른 시험이 만든 오늘 주문이 섞이지 않게).
#   기준값은 아래 비교와 같은 출처(오늘 매출 통계 API)에서 읽음. DB 직접 조회는 드물게 값 줄을 잃어 0으로 읽힌 적 있음 (12-21)
check "기준 새로 고침 성공" 200 '"lastRunStatus":"성공"' "$(call "$J2" POST /api/admin/stats/refresh)"
R0=$(call "$J1" GET "/api/admin/stats/sales?from=$TODAY&to=$TODAY")
beforeDay=$(echo "$R0" | sed '$d' | grep -o '"daily":\[[^]]*\]' | grep -o '"netSales":-\?[0-9]*' | cut -d: -f2)
beforeDay=${beforeDay:-0}
ITEMS='"items":[{"productId":101,"optionSeq":1,"quantity":1}],"usePoint":0'
S=$(call "$A" POST /api/orders/sheet "{$ITEMS}")
T=$(echo "$S" | sed '$d' | grep -o '"notice":{"termsId":[0-9]*' | grep -o '[0-9]*$')
F=$(echo "$S" | sed '$d' | grep -o '"pricing":{[^}]*' | grep -o '"finalAmount":[0-9]*' | cut -d: -f2)
NO=$(val "$(call "$A" POST /api/orders "{$ITEMS,\"receiver\":{\"name\":\"통계시험\",\"phone\":\"010-7777-9999\",\"zipcode\":\"06236\",\"roadAddress\":\"서울 강남구 테헤란로 1\"},\"agreed\":true,\"termsId\":$T,\"requestKey\":\"st-$ID\",\"expectedFinalAmount\":$F}")" orderNo)
call "$A" POST /api/orders/$NO/pay '{"cardCompanyCode":"C03","installmentMonths":0,"idempotencyKey":"st-'$ID'","simulateDecline":false}' > /dev/null
same "시험 주문 결제됨" "결제완료" "$(SQL "SELECT PAY_STATUS FROM PAYMENT WHERE ORDER_NO = '$NO'")"
same "오늘 결제금액은 바로 늘어남" "$((before + F))" "$(val "$(call "$J1" GET /api/admin/stats/overview)" payAmount)"
R=$(call "$J2" POST /api/admin/stats/refresh)
check "새로 고침(admin02)" 200 '"lastRunStatus":"성공"' "$R"
check "새로 고침 뒤 지연 아님" 200 '"delayedYn":"N"' "$R"
same "새로 고침 기록 (처리자 이름)" 1 "$(SQL "SELECT CASE WHEN COUNT(*) > 0 THEN 1 ELSE 0 END FROM STATS_REFRESH_LOG WHERE JOB_NAME = '관리자 admin02' AND RUN_STATUS = '성공' AND STARTED_AT >= NOW() - INTERVAL 1 MINUTE")"
R=$(call "$J1" GET "/api/admin/stats/sales?from=$TODAY&to=$TODAY")
same "새로 고침 뒤 오늘 순매출에 들어옴" "$((beforeDay + F))" "$(echo "$R" | sed '$d' | grep -o '"daily":\[[^]]*\]' | grep -o '"netSales":-\?[0-9]*' | cut -d: -f2)"
check "오늘 상품 순위에 101" 200 '"productId":101' "$R"
check "시간대별 결제: 24칸" 200 '"hourOfDay":23' "$(call "$J1" GET /api/admin/stats/overview)"

# ── 관리자기록
same "조회 기록 (대시보드)" 1 "$(SQL "SELECT CASE WHEN COUNT(*) > 0 THEN 1 ELSE 0 END FROM ADMIN_LOG WHERE ADMIN_ID = 'admin01' AND LOG_TYPE = '조회' AND MENU = '통계' AND TARGET_TYPE = '대시보드' AND OCCURRED_AT >= NOW() - INTERVAL 5 MINUTE")"
same "새로 고침 기록" 1 "$(SQL "SELECT CASE WHEN COUNT(*) > 0 THEN 1 ELSE 0 END FROM ADMIN_LOG WHERE ADMIN_ID = 'admin02' AND MENU = '통계' AND TARGET_TYPE = '통계새로고침' AND OCCURRED_AT >= NOW() - INTERVAL 1 MINUTE")"
# 더 보기 (2026-12-22): 지난 기간 · 주문 상태 · 배송 · 택배사 · 달별 회원 · 등급
check "운영통계 권한 없음(admin03)" 403 "'통계' 메뉴를 볼 권한" "$(call "$J3" GET /api/admin/stats/insights)"
R=$(call "$J1" GET "/api/admin/stats/insights?from=2026-11-26&to=2026-12-01")
check "운영통계: 지난 기간 = 바로 앞 6일" 200 '"prevPeriod":{"from":"2026-11-20","to":"2026-11-25","days":6}' "$R"
check "운영통계: 등급별 회원" 200 '"grades":\[{"gradeName":"브론즈"' "$R"
same "운영통계: 주문 상태 합 = 그 기간 주문 수" "$(SQL "SELECT COUNT(*) FROM ORDERS WHERE ORDERED_AT >= '2026-11-26' AND ORDERED_AT < '2026-12-02'")" \
  "$(printf '%s' "$R" | grep -o '"orderStatus":\[[^]]*\]' | grep -o '"count":[0-9]*' | cut -d: -f2 | awk '{s+=$1} END{print s+0}')"
same "운영통계: 발송 합 = 요약 표" "$(SQL "SELECT IFNULL(SUM(SHIP_COUNT),0) FROM MV_DAILY_DELIVERY WHERE STAT_DATE BETWEEN '2026-11-26' AND '2026-12-01'")" \
  "$(printf '%s' "$R" | grep -o '"delivery":\[[^]]*\]' | grep -o '"shipCount":[0-9]*' | cut -d: -f2 | awk '{s+=$1} END{print s+0}')"
same "운영통계 조회 기록" 1 "$(SQL "SELECT CASE WHEN COUNT(*) > 0 THEN 1 ELSE 0 END FROM ADMIN_LOG WHERE ADMIN_ID = 'admin01' AND TARGET_TYPE = '운영통계' AND OCCURRED_AT >= NOW() - INTERVAL 5 MINUTE")"
same "손익 조회 기록 메뉴" 1 "$(SQL "SELECT CASE WHEN COUNT(*) > 0 THEN 1 ELSE 0 END FROM ADMIN_LOG WHERE ADMIN_ID = 'admin02' AND MENU = '손익통계' AND OCCURRED_AT >= NOW() - INTERVAL 5 MINUTE")"

# 재고 (2026-12-29): MV_DAILY_STOCK. 위에서 결제한 101-1 한 개가 새로 고침 뒤 오늘 '나간 수'에 들어 있어야 함
check "재고통계 권한 없음(admin03)" 403 "'통계' 메뉴를 볼 권한" "$(call "$J3" GET /api/admin/stats/stock)"
R=$(call "$J1" GET "/api/admin/stats/stock?from=2026-11-01&to=$TODAY")
same "재고통계: 시작 전날(10-31) 끝 재고 = 요약 표 (상품 250개를 넣었으면 그 입고)" "$(SQL "SELECT IFNULL(SUM(SALEABLE_DELTA), 0) FROM MV_DAILY_STOCK WHERE STAT_DATE < '2026-11-01'")" "$(val "$R" saleable)"
check "재고통계: 11-01 입고" 200 '"daily":\[{"statDate":"2026-11-01","inQty":' "$R"
same "재고통계: 마지막 끝 재고 = 요약 표 앞 행 대비 합" "$(SQL "SELECT SUM(SALEABLE_DELTA) FROM MV_DAILY_STOCK WHERE STAT_DATE <= '$TODAY'")" \
  "$(printf '%s' "$R" | grep -o '"saleableEnd":-\?[0-9]*' | tail -1 | cut -d: -f2)"
same "재고통계: 오늘 나간 수 = 요약 표 (시험 주문 포함)" "$(SQL "SELECT SUM(OUT_QTY) FROM MV_DAILY_STOCK WHERE STAT_DATE = '$TODAY' HAVING SUM(OUT_QTY) >= 1")" \
  "$(printf '%s' "$R" | grep -o '{"statDate":"'$TODAY'"[^}]*' | grep -o '"outQty":[0-9]*' | cut -d: -f2)"
R=$(call "$J1" GET "/api/admin/stats/stock?from=2026-11-02&to=2026-11-02")
same "재고통계: 시작 전날 끝 재고 = 11-01 입고 합" "$(SQL "SELECT SUM(SALEABLE_DELTA) FROM MV_DAILY_STOCK WHERE STAT_DATE < '2026-11-02'")" "$(val "$R" saleable)"
same "재고통계 조회 기록" 1 "$(SQL "SELECT CASE WHEN COUNT(*) > 0 THEN 1 ELSE 0 END FROM ADMIN_LOG WHERE ADMIN_ID = 'admin01' AND TARGET_TYPE = '재고통계' AND OCCURRED_AT >= NOW() - INTERVAL 5 MINUTE")"

echo "통과 $OK / 실패 $NG"
rm -f "$A" "$A.body" "$J1" "$J1.body" "$J2" "$J2.body" "$J3" "$J3.body"
[ $NG -eq 0 ]

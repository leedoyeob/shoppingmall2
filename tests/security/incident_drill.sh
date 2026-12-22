#!/bin/bash
# 사고 대응 연습: '관리자 계정 탈취' (docs/사고_대응.md 상황 A를 실제로, 2026-12-22)
#   deploy/ 서버(demo 프로필: 인증번호를 응답에 보여 줌)에서만. 운영 서버 금지 (연습용 관리자 계정이 남음 — 퇴사 처리로 끝냄)
#   사용: bash tests/security/incident_drill.sh https://localhost:8443   (내 PC 임시 서버는 자체 인증서라 -k로 붙음)
#   흐름: 연습 계정 만들기(90일 동안 다른 곳 203.0.113.x에서만 쓴 것으로) → '공격자'가 그 계정으로 로그인
#         → 대시보드 경보 → 다른 관리자가 잠금 → 공격자 세션 즉시 끊김·다시 로그인 못 함 → 작업 기록으로 증거 확인
#         + 프록시 앞에서 X-Forwarded-For로 IP를 속여도 기록에는 진짜 IP가 남는지
set -uo pipefail
B=${1:?주소 (예: https://localhost:8443)}
cd "$(dirname "$0")/../.."
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
ok=0; ng=0
pass() { ok=$((ok+1)); echo "OK  $1"; }
fail() { ng=$((ng+1)); echo "NG  $1"; }
xsrf() { awk '$6 == "XSRF-TOKEN" { print $7 }' "$1" | tail -1; }
call() {  # call <쿠키파일> <방법> <주소> [본문] [추가 헤더] → 본문 + 마지막 줄 상태코드
  local j=$1 m=$2 p=$3 d=${4:-} h=${5:-X-Drill: 1}
  [ -f "$j" ] || curl -sk -c "$j" -o /dev/null "$B/api/auth/csrf"
  if [ -n "$d" ]; then printf '%s' "$d" > "$j.body"
    curl -sk -b "$j" -c "$j" -X "$m" -H "Content-Type: application/json; charset=UTF-8" -H "X-XSRF-TOKEN: $(xsrf "$j")" -H "$h" --data-binary "@$j.body" -w '\n%{http_code}' "$B$p"
  else curl -sk -b "$j" -c "$j" -X "$m" -H "X-XSRF-TOKEN: $(xsrf "$j")" -H "$h" -w '\n%{http_code}' "$B$p"; fi
}
code() { sed '$d' | grep -o '"devCode":"[0-9]*"' | cut -d'"' -f4; }
status() { tail -1; }
sql() { (cd deploy && docker compose exec -T db sh -c 'MYSQL_PWD=$MYSQL_ROOT_PASSWORD mysql -uroot -N -B --default-character-set=utf8mb4 shop' <<< "$1"); }
stepup() {  # 위험 작업 전 다시 인증. 같은 30초 칸 번호는 한 번만 쓰여서 실패하면 다음 칸까지 기다렸다 다시
  for _ in 1 2; do
    local c; c=$(call "$1" GET /api/admin/auth/step-up | code)
    [ "$(call "$1" POST /api/admin/auth/step-up "{\"code\":\"$c\"}" | status)" = 200 ] && return 0
    sleep 31
  done; return 1
}

ID="drill$(date +%H%M%S)"; PW1="Drill-temp-1234"; PW2="Drill-pass-5678!"
echo "== 사고 대응 연습 (관리자 계정 탈취) $(date '+%F %T') · $B · 연습 계정 $ID"

echo "── 0. 준비: 보안 담당 관리자(admin02) 로그인, 연습 계정 만들기"
A=$T/a
c=$(call "$A" POST /api/admin/auth/login '{"adminId":"admin02","password":"admin1234!"}' | code)
[ "$(call "$A" POST /api/admin/auth/otp "{\"code\":\"$c\"}" | status)" = 200 ] && pass "admin02 로그인" || { fail "admin02 로그인"; exit 1; }
stepup "$A" || fail "admin02 다시 인증"
r=$(call "$A" POST /api/admin/admins "{\"adminId\":\"$ID\",\"name\":\"연습계정\",\"password\":\"$PW1\",\"menus\":{\"주문\":\"조회\",\"회원\":\"조회\"}}")
[ "$(echo "$r" | status)" = 201 ] && pass "연습 계정 만듦 (주문·회원 조회)" || { fail "연습 계정 못 만듦: $r"; exit 1; }
sql "INSERT INTO ADMIN_LOG (ADMIN_LOG_ID, ADMIN_ID, LOG_TYPE, ACCESS_IP, OCCURRED_AT, CREATED_BY) VALUES (NEXTVAL('SEQ_ADMIN_LOG'), '$ID', '로그인', '203.0.113.7', NOW() - INTERVAL 10 DAY, 'DRILL')" > /dev/null \
  && pass "이 계정은 90일 동안 203.0.113.x에서만 로그인한 것으로"

echo "── 1. 사고: 공격자가 훔친 비밀번호·인증 앱으로 다른 곳에서 로그인"
X=$T/x
r=$(call "$X" POST /api/admin/auth/login "{\"adminId\":\"$ID\",\"password\":\"$PW1\"}")
r=$(call "$X" POST /api/admin/auth/otp "{\"code\":\"$(echo "$r" | code)\"}")
[ "$(call "$X" POST /api/admin/auth/password "{\"password\":\"$PW2\"}" | status)" = 200 ] && pass "공격자 로그인 끝 (인증 앱 등록·비밀번호 변경까지)" || fail "공격자 로그인 못 함"
[ "$(call "$X" GET "/api/admin/members?size=1" | status)" = 200 ] && pass "공격자가 회원 목록을 볼 수 있는 상태" || fail "공격자 세션이 이상함"
t0=$(date +%s)

echo "── 2. 알아채기"
r=$(call "$A" GET /api/admin/stats/overview)
echo "$r" | grep -q '관리자낯선곳로그인' && pass "대시보드 '운영 확인'에 관리자 낯선 곳 로그인 경보" || fail "경보 없음"
r=$(call "$A" GET "/api/admin/logs?adminId=$ID&type=%EB%A1%9C%EA%B7%B8%EC%9D%B8")
echo "$r" | grep -q '낯선IP' && pass "작업 기록: 누가·언제·어느 IP에서 (낯선IP 표시)" || fail "작업 기록에 낯선IP 없음"

echo "── 3. 막기: 다른 관리자가 그 계정을 잠금"
stepup "$A" > /dev/null
r=$(call "$A" POST "/api/admin/admins/$ID/status" '{"status":"잠금","reason":"사고 대응 연습: 낯선 곳 로그인, 본인 아님"}')
[ "$(echo "$r" | status)" = 204 ] && pass "잠금 ($(( $(date +%s) - t0 ))초 만에)" || fail "잠금 못 함: $r"
[ "$(call "$X" GET "/api/admin/members?size=1" | status)" = 401 ] && pass "공격자 세션 즉시 끊김 (다시 로그인 안 해도)" || fail "공격자 세션이 살아 있음"
FAKE=198.51.100.99
r=$(call "$T/y" POST /api/admin/auth/login "{\"adminId\":\"$ID\",\"password\":\"$PW2\"}" "X-Forwarded-For: $FAKE")
[ "$(echo "$r" | status)" != 200 ] || echo "$r" | grep -q '잠' && pass "잠긴 계정으로 다시 로그인 안 됨" || fail "잠긴 계정 로그인 됨: $r"

echo "── 4. 증거·범위"
last_ip=$(sql "SELECT ACCESS_IP FROM ADMIN_LOG WHERE ADMIN_ID = '$ID' ORDER BY ADMIN_LOG_ID DESC LIMIT 1")
[ -n "$last_ip" ] && [ "$last_ip" != "$FAKE" ] && pass "X-Forwarded-For로 IP를 속여도 기록은 진짜 IP ($last_ip)" || fail "속인 IP가 기록됨 ($last_ip)"
n=$(sql "SELECT COUNT(*) FROM ADMIN_LOG WHERE ADMIN_ID = '$ID' AND LOG_TYPE IN ('조회','다운로드') AND OCCURRED_AT >= NOW() - INTERVAL 1 HOUR")
pass "공격자가 본 화면 기록 ${n}건 (조회·다운로드) → 개인정보를 봤으면 사고_대응.md 6절(알리기·신고) 판단"
sql "SELECT CONCAT(DATE_FORMAT(OCCURRED_AT, '%H:%i:%s'), ' ', LOG_TYPE, ' ', IFNULL(MENU,''), ' ', IFNULL(TARGET_KEY,''), ' ', ACCESS_IP) FROM ADMIN_LOG WHERE ADMIN_ID = '$ID' OR TARGET_ADMIN_ID = '$ID' ORDER BY ADMIN_LOG_ID" | sed 's/^/    /'

echo "── 5. 정리: 연습 계정 퇴사 (기록은 지울 수 없어 남음)"
stepup "$A" > /dev/null
[ "$(call "$A" POST "/api/admin/admins/$ID/status" '{"status":"퇴사","reason":"사고 대응 연습 끝"}' | status)" = 204 ] && pass "퇴사 처리" || fail "퇴사 처리 못 함"
echo "결과: 통과 $ok · 실패 $ng"
[ "$ng" = 0 ]

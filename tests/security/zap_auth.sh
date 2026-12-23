#!/bin/bash
# ZAP 로그인한 채 능동 검사 (2026-12-22): 고객·관리자로 로그인한 세션 쿠키를 모든 요청에 붙여 로그인 뒤 화면·API까지 공격 요청을 보냄
#   bash tests/security/zap_auth.sh [customer|admin|both(기본)] [분(능동 검사 최대, 기본 15)]
#   내 PC 임시 서버(deploy/, demo 프로필 — 인증번호를 응답에 보여 줌)에서만. 데이터를 많이 만들고 바꿈 → 끝나면 deploy/reset.sh 권장
#   요청 제한은 검사 동안만 끔 (tests/security/zap.override.yml), 끝나면 원래대로 켬
#   both는 고객·관리자를 동시에 검사 (세션이 따로라 서로 독립). ZAP마다 메모리 상한을 둬서 Docker가 멈추지 않게 — 다른 시험과는 같이 돌리지 말 것
#   결과: out/zap/auth-<역할>.html·.json·.log
set -uo pipefail
cd "$(dirname "$0")/../.."
who=${1:-both}; mins=${2:-15}
B=https://localhost:8443
mkdir -p out/zap && chmod 777 out/zap
wrk=$(pwd)/out/zap; command -v cygpath >/dev/null && wrk=$(cygpath -m "$wrk")
dc() { (cd deploy && docker compose "$@"); }
up() { dc -f docker-compose.yml "$@" up -d app > /dev/null 2>&1; for _ in $(seq 60); do curl -sfk $B/api/health > /dev/null && return; sleep 3; done; }

echo "── 요청 제한 끄고 앱 다시 켬"
up -f ../tests/security/zap.override.yml
trap 'echo "── 요청 제한 다시 켬"; up' EXIT

T=$(mktemp -d)
xsrf() { awk '$6 == "XSRF-TOKEN" { print $7 }' "$1" | tail -1; }
call() { local j=$1 m=$2 p=$3 d=${4:-}
  [ -f "$j" ] || curl -sk -c "$j" -o /dev/null "$B/api/auth/csrf"
  if [ -n "$d" ]; then curl -sk -b "$j" -c "$j" -X "$m" -H "Content-Type: application/json" -H "X-XSRF-TOKEN: $(xsrf "$j")" --data-binary "$d" "$B$p"
  else curl -sk -b "$j" -c "$j" -X "$m" -H "X-XSRF-TOKEN: $(xsrf "$j")" "$B$p"; fi; }
dev() { grep -o '"devCode":"[0-9]*"' | cut -d'"' -f4; }

login_customer() {  # 시험용 회원을 새로 만들어 로그인
  local j=$1 id="zap$(date +%H%M%S)" ph="010-$(printf %04d $((RANDOM % 10000)))-$(printf %04d $((RANDOM % 10000)))"
  local c; c=$(call "$j" POST /api/auth/phone/send "{\"phone\":\"$ph\"}" | dev)
  call "$j" POST /api/auth/phone/verify "{\"phone\":\"$ph\",\"code\":\"$c\"}" > /dev/null
  local terms; terms=$(curl -sk "$B/api/terms/signup" | grep -o '"termsId":[0-9]*' | cut -d: -f2 | paste -sd, -)
  call "$j" POST /api/members "{\"loginId\":\"$id\",\"password\":\"shop-test-77\",\"memberName\":\"ZAP\",\"memberPhone\":\"$ph\",\"memberEmail\":\"$id@example.com\",\"agreedTermsIds\":[$terms]}" > /dev/null
  call "$j" POST /api/auth/login "{\"loginId\":\"$id\",\"password\":\"shop-test-77\"}" | grep -q memberName
}
login_admin() {
  local j=$1 c; c=$(call "$j" POST /api/admin/auth/login '{"adminId":"admin02","password":"admin1234!"}' | dev)
  call "$j" POST /api/admin/auth/otp "{\"code\":\"$c\"}" | grep -q '"DONE"'
}

scan() {  # scan <역할> <시작 화면>
  local role=$1 start=$2 j=$T/$1
  "login_$role" "$j" || { echo "NG  $role 로그인 못 함"; return 1; }
  call "$j" GET /api/auth/csrf > /dev/null
  local sid tok; sid=$(awk '$6 == "JSESSIONID" { print $7 }' "$j" | tail -1); tok=$(xsrf "$j")
  [ -n "$sid" ] || { echo "NG  세션 쿠키 없음"; return 1; }
  sed -e "s#@ROLE@#$role#g" -e "s#@START@#$start#g" -e "s#@SID@#$sid#g" -e "s#@TOK@#$tok#g" -e "s#@MINS@#$mins#g" tests/security/zap_auth_plan.yaml > out/zap/plan-$role.yaml
  echo "── $role: ajax 검사 4분 + 능동 검사 최대 ${mins}분"
  MSYS_NO_PATHCONV=1 docker run --rm --name "zap-$role" --memory 2500m --cpus 3 --network deploy_default --add-host "shop.internal:$(docker inspect -f '{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}' deploy-web-1)" \
    -v "$wrk:/zap/wrk:rw" ghcr.io/zaproxy/zaproxy:stable zap.sh -Xmx1g -cmd -autorun /zap/wrk/plan-$role.yaml > out/zap/auth-$role.log 2>&1
  rm -f out/zap/plan-$role.yaml   # 세션 값이 들어 있으므로
  # 검사 뒤에도 그 세션이 로그인 상태였는지 (중간에 로그아웃되면 뒷부분은 로그인 안 한 검사)
  local still; still=$(curl -sk -b "JSESSIONID=$sid" "$B/api/$([ "$role" = admin ] && echo admin/auth/me || echo auth/session)")
  echo "   끝난 뒤 세션: $(echo "$still" | grep -q -E '"adminId"|"memberId"' && echo '로그인 유지' || echo '끊김 (주의: 뒷부분은 로그인 없이 검사됨)')"
  grep -E 'Job .* (started|finished)|URLs found|scanned|ERROR' out/zap/auth-$role.log | tail -6 | sed 's/^/   /'
}

[ "$who" = customer ] || [ "$who" = both ] && scan customer /mypage/orders &
[ "$who" = admin ] || [ "$who" = both ] && scan admin /admin/dashboard &
wait
rm -rf "$T"

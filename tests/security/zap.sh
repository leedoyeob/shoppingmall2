#!/bin/bash
# ZAP 보안 검사 (보안 기준서 15, 2026-12-22): deploy/ 서버(docker compose)가 떠 있을 때 같은 네트워크에서 검사
#   bash tests/security/zap.sh            → 수동 검사(baseline): 화면을 브라우저로 돌며(ajax spider) 응답 헤더·쿠키 등을 봄. 1~3분
#   bash tests/security/zap.sh full       → + 능동 검사(active scan): 찾은 주소·파라미터에 SQL 삽입·XSS·경로 조작 등을 실제로 보냄. 15~30분
#   결과: out/zap/<종류>.html·.json·.txt. 받아들인 경고는 tests/security/zap_rules.tsv (이유와 함께)
#   능동 검사는 데이터를 만들고 바꿈 → 내 PC 임시 서버나 시험 서버에서만 (운영 서버 금지)
#   서버 이름: deploy/.env의 DOMAIN에 shop.internal을 넣어 둬야 함 (예: DOMAIN=localhost, shop.internal) — Caddy가 자체 인증서를 만들어 줌
set -uo pipefail
cd "$(dirname "$0")/../.."
kind=${1:-baseline}
net=$(docker inspect -f '{{range $k, $v := .NetworkSettings.Networks}}{{$k}}{{end}}' deploy-web-1 2>/dev/null) || { echo "deploy 서버가 안 떠 있음 (cd deploy && docker compose up -d)"; exit 2; }
ip=$(docker inspect -f '{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}' deploy-web-1)
mkdir -p out/zap && chmod 777 out/zap
cp tests/security/zap_rules.tsv out/zap/rules.tsv
wrk=$(pwd)/out/zap; command -v cygpath >/dev/null && wrk=$(cygpath -m "$wrk")
script=zap-baseline.py; extra=""
[ "$kind" = full ] && { script=zap-full-scan.py; extra="-T 40"; }
MSYS_NO_PATHCONV=1 docker run --rm --network "$net" --add-host "shop.internal:$ip" -v "$wrk:/zap/wrk:rw" ghcr.io/zaproxy/zaproxy:stable \
  $script -t https://shop.internal -j -m 3 $extra -c rules.tsv -r "$kind.html" -J "$kind.json" -I > "out/zap/$kind.txt" 2>&1
grep -E '^(FAIL|WARN)' "out/zap/$kind.txt"
tail -1 "out/zap/$kind.txt"
# 끝 코드: 받아들이지 않은 경고나 실패가 있으면 1
! grep -qE '^(FAIL-NEW|WARN-NEW): [^0]' <(tail -1 "out/zap/$kind.txt" | tr '\t' '\n')

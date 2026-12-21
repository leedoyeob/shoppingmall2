#!/bin/bash
# API 시험 전부 차례로 (2026-12-09). 묶음마다 시작 전에 시험 상품 재고를 출발점으로 되돌림
# 사용법: bash tests/api/run_all.sh [주소]   → 묶음별 마지막 줄(통과/실패 수), 실패한 묶음은 NG 줄도 보여 줌
#   실패가 하나라도 있으면 끝 코드 1 (CI용). DB 컨테이너 이름은 MYSQL_C (기본 mysql84)
cd "$(dirname "$0")"
bad=0
for f in *_smoke.sh; do
  [ "$f" = deploy_smoke.sh ] && continue   # 공개 데모 서버 주소로 따로 돌리는 것 (bash tests/api/deploy_smoke.sh https://...)
  bash reset_stock.sh "$1"
  out=$(bash "$f" "$1" 2>&1)
  last=$(echo "$out" | tail -1)
  echo "$f: $last"
  ng=$(echo "$last" | grep -oE '실패 [0-9]+|[0-9]+ 실패' | grep -oE '[0-9]+')
  if [ -z "$ng" ] || [ "$ng" != 0 ]; then
    bad=1
    # NG 줄과 그 뒤 이어지는 줄(여러 줄 기대값·실제값)까지. 아래 결과 줄은 빼고
    echo "$out" | sed '$d' | awk '/^NG/ { on = 1; print; next } /^(OK|NG|──|--|==)/ { on = 0 } on' | head -30 | cut -c1-400 | sed 's/^/    /'
  fi
done
[ $bad = 0 ] && echo "전부 통과" || echo "실패한 묶음이 있음"
exit $bad

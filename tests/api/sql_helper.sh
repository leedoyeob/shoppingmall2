#!/bin/bash
# 시험에서 DB를 직접 보는 SQL 도우미 (2026-12-21, 각 시험에 복사돼 있던 것을 모음)
#   Windows의 docker exec가 아주 드물게(수천 번에 한 번) 출력을 잃어버려 빈 값이 돌아오고, 그 시험이 가끔 실패했음
#   (promo_smoke 주문 줄 비교·deposit_smoke lastcancel이 '실제 []'). 그래서 쿼리 뒤에 끝 표시를 붙여
#   끝 표시가 안 왔으면 출력을 잃어버린 것으로 보고, 읽기만 하는 쿼리(SELECT)는 다시 조회함.
#   쓰는 쿼리는 이미 실행됐을 수 있어 다시 하지 않음. SQL 오류(ERROR …)는 그대로 돌려줌.
# 사용: . "$(dirname "$0")/sql_helper.sh"  → SQL "SELECT …"
#   SQL_CS=1 이면 연결 정렬을 utf8mb4_0900_as_cs로 (DB 기본과 같게: 대소문자·악센트 구분 비교)
SQL_END=__SQL_END__
SQL() {
  local args=(-uroot -proot --default-character-set=utf8mb4 -N)
  [ -n "$SQL_CS" ] && args+=(--init-command="SET collation_connection = utf8mb4_0900_as_cs")
  local out try
  for try in 1 2 3 4 5; do
    out=$(docker exec ${MYSQL_C:-mysql84} mysql "${args[@]}" ${SQL_DB:-shop} -e "$1
; SELECT '$SQL_END'" 2>&1 | grep -v "Using a password")
    if printf '%s\n' "$out" | grep -qx "$SQL_END"; then
      printf '%s\n' "$out" | grep -vx "$SQL_END"
      return 0
    fi
    if printf '%s\n' "$out" | grep -q "^ERROR" || ! printf '%s' "$1" | grep -qiE '^[[:space:]]*(SELECT|WITH|SHOW)'; then
      [ -n "$out" ] && printf '%s\n' "$out"
      return 0
    fi
    echo "[SQL] 출력이 없어 다시 조회 ($try)" >&2
    sleep 0.3
  done
  [ -n "$out" ] && printf '%s\n' "$out"
}

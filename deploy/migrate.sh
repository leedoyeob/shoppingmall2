#!/bin/bash
# DB 구조 바꾸기 (2026-12-23, 보안 기준서 10.1): sql/migrations/NNN_*.sql 중 아직 안 한 것을 번호 순서로
#   bash migrate.sh          할 것이 있으면: 백업 → 앱 멈춤 → 변경 → 앱 켬
#   bash migrate.sh --list   무엇을 할지만 봄
# root가 아니라 구조 변경 전용 계정 migrator로 함 (shop DB만, 다른 DB·계정·서버 설정은 못 건드림).
#   평소에는 잠겨 있고, 이 명령이 도는 동안만 무작위 비밀번호로 풀었다가 다시 잠금 → 새어 나갈 비밀번호가 없음
# MySQL의 구조 변경은 되돌리기(ROLLBACK)가 안 됨 → 중간에 실패하면 거기서 멈춤. 앞에서 뜬 백업으로 되돌리거나 남은 문장을 고쳐 다시
# 시험용: DB_CONTAINER=mysql84 DB_NAME=shopmig NO_APP=1 bash migrate.sh  (백업·앱 멈춤 없이 그 DB에만)
set -euo pipefail
export MSYS_NO_PATHCONV=1
cd "$(dirname "$0")"
DB=${DB_NAME:-shop}
C=${DB_CONTAINER:-$(docker compose ps -q db)}
[ -n "$C" ] || { echo "DB 컨테이너가 없음 (docker compose up -d db)"; exit 2; }
case "$DB" in *[!a-zA-Z0-9_]*) echo "DB 이름이 이상함"; exit 2 ;; esac
# 원본(tools/mysql_build.sh)과 같은 연결 설정: 트리거는 만들 때의 정렬과 sql_mode를 기억함 (빠지면 비교 오류·메시지의 || 가 '또는'이 됨)
CONN='--default-character-set=utf8mb4 --init-command="SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs, SESSION sql_mode = CONCAT(@@SESSION.sql_mode, 0x2C50495045535F41535F434F4E434154)"'   # 0x2C… = ,PIPES_AS_CONCAT
root() { docker exec -i "$C" sh -c "MYSQL_PWD=\$MYSQL_ROOT_PASSWORD exec mysql -uroot -N $CONN $*"; }

root "$DB" <<< "CREATE TABLE IF NOT EXISTS SCHEMA_MIGRATION (VERSION VARCHAR(100) NOT NULL PRIMARY KEY, APPLIED_AT DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP) COMMENT '적용한 DB 변경 파일 (deploy/migrate.sh)';"
done_list=$(root "$DB" <<< "SELECT VERSION FROM SCHEMA_MIGRATION" | tr -d '\r')
todo=()
for f in ../sql/migrations/[0-9]*.sql; do
  v=$(basename "$f" .sql)
  grep -qxF "$v" <<< "$done_list" || todo+=("$v")
done
[ ${#todo[@]} -gt 0 ] || { echo "할 것 없음 (DB가 최신)"; exit 0; }
printf '할 것: %s\n' "${todo[@]}"
[ "${1:-}" = --list ] && exit 0

app=""
if [ -z "${NO_APP:-}" ]; then
  bash ./backup.sh < /dev/null
  app=$(docker compose ps -q --status running app)
fi
PW=$(openssl rand -hex 24)
finish() {
  root <<< "REVOKE IF EXISTS SYSTEM_USER ON *.* FROM 'migrator'@'localhost'; ALTER USER 'migrator'@'localhost' IDENTIFIED BY RANDOM PASSWORD ACCOUNT LOCK;" > /dev/null || echo "migrator 계정을 못 잠금: 직접 잠그고 SYSTEM_USER를 거둬 주세요"
  if [ -n "$app" ]; then docker compose start app; fi
}
trap finish EXIT
if [ -n "$app" ]; then docker compose stop app; fi
root <<SQL
CREATE USER IF NOT EXISTS 'migrator'@'localhost' ACCOUNT LOCK;
GRANT SELECT, INSERT, UPDATE, DELETE, CREATE, ALTER, DROP, INDEX, REFERENCES, TRIGGER, CREATE VIEW, SHOW VIEW, CREATE ROUTINE, ALTER ROUTINE, EXECUTE, EVENT, LOCK TABLES ON \`$DB\`.* TO 'migrator'@'localhost';
-- 도는 동안만 (끝나면 finish가 거둠): root가 만든 트리거·프로시저·EVENT를 바꾸려면 필요 (MySQL 8: 정의자가 SYSTEM_USER면 같은 권한이 있어야 지움, 2026-12-29 004에서 발견).
--   계정·서버 설정 권한(CREATE USER 등)은 여전히 없음 → shop DB 밖은 못 건드림
GRANT SYSTEM_USER ON *.* TO 'migrator'@'localhost';
ALTER USER 'migrator'@'localhost' IDENTIFIED BY '$PW' ACCOUNT UNLOCK;
SQL
for v in "${todo[@]}"; do
  echo "── $v"
  docker exec -i -e MYSQL_PWD="$PW" "$C" sh -c "exec mysql -umigrator $CONN $DB" < "../sql/migrations/$v.sql" \
    || { echo "실패: $v (여기서 멈춤. 앞의 문장은 이미 적용됐을 수 있음)"; exit 1; }
  root "$DB" <<< "INSERT INTO SCHEMA_MIGRATION (VERSION) VALUES ('$v');"
done
echo "끝: ${#todo[@]}개 적용"

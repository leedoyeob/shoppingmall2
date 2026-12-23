#!/bin/bash
# 암호화 백업 되살리기 (backup 컨테이너 안에서 돎). 비밀키는 복구할 때만 /key/age.txt로 넣어 줌
#   restore <시각 또는 latest> [--host 대상DB(기본 db)] [--password 그 DB root 비밀번호] [--uploads 풀 곳] --yes
#   대상 DB의 shop을 통째로 지우고 백업 시점으로 되돌림 → --yes 없으면 안 함
#   계정(shop)·권한은 DB 단위라 shop을 지웠다 만들어도 그대로 남음
set -euo pipefail
stamp=${1:?사용: restore <시각|latest> [--host H] [--password P] [--uploads DIR] --yes}; shift
host=db; pw=${MYSQL_ROOT_PASSWORD:-}; up=""; yes=""
while [ $# -gt 0 ]; do
  case "$1" in
    --host) host=$2; shift 2 ;;
    --password) pw=$2; shift 2 ;;
    --uploads) up=$2; shift 2 ;;
    --yes) yes=1; shift ;;
    *) echo "모르는 옵션 $1"; exit 2 ;;
  esac
done
KEY=/key/age.txt
[ -r "$KEY" ] || { echo "비밀키가 없음: -v <비밀키 파일>:$KEY:ro 로 넣어 주세요"; exit 2; }
[ "$stamp" = latest ] && stamp=$(ls /backups/shop-*.sql.gz.age 2>/dev/null | sort | tail -1 | sed 's#.*/shop-##; s#\.sql\.gz\.age##')
base=/backups/shop-$stamp
[ -f "$base.sql.gz.age" ] || { echo "백업 없음: $base.sql.gz.age"; exit 2; }
[ -n "$yes" ] || { echo "$host 의 shop DB를 $stamp 시점으로 덮어씁니다. 맞으면 --yes"; exit 2; }

# 1) 옮기다 깨진 파일인지 (만든 때 해시와 같은지)
while IFS='|' read -r k ext h; do
  [ "$k" = SHA256 ] || continue
  [ "$(sha256sum "$base$ext" | cut -d' ' -f1)" = "$h" ] || { echo "해시가 다름: $base$ext (옮기다 깨졌거나 바뀜)"; exit 3; }
done < "$base.manifest"

# 2) 먼저 끝까지 풀어 봄 (열쇠가 틀렸거나 파일이 바뀌었으면 age가 거절 → DB는 손대기 전에 멈춤)
age -d -i "$KEY" "$base.sql.gz.age" | gunzip -t || { echo "복호화·압축 풀기 실패: 열쇠가 다르거나 파일이 바뀜. DB는 그대로"; exit 3; }

# 3) DB 되돌리기
export MYSQL_PWD="$pw"
mysql -h "$host" -uroot -e "DROP DATABASE IF EXISTS shop"
# migrate.sh로 바꾼 트리거·프로시저는 migrator 이름으로 만들어져 있음 → 그 계정이 없으면 돌지 않음 (initdb/zzy_migrator.sql과 같게, 잠긴 채)
mysql -h "$host" -uroot -e "CREATE USER IF NOT EXISTS 'migrator'@'localhost' ACCOUNT LOCK;
  GRANT SELECT, INSERT, UPDATE, DELETE, CREATE, ALTER, DROP, INDEX, REFERENCES, TRIGGER, CREATE VIEW, SHOW VIEW, CREATE ROUTINE, ALTER ROUTINE, EXECUTE, EVENT, LOCK TABLES ON shop.* TO 'migrator'@'localhost'"
age -d -i "$KEY" "$base.sql.gz.age" | gunzip | mysql -h "$host" -uroot --default-character-set=utf8mb4
echo "DB 되돌림: $host ← $stamp"

# 4) 후기 사진
if [ -n "$up" ] && [ -f "$base.uploads.tgz.age" ]; then
  mkdir -p "$up" && find "$up" -mindepth 1 -delete
  age -d -i "$KEY" "$base.uploads.tgz.age" | tar -C "$up" -xzf -
  echo "사진 되돌림: $up ($(find "$up" -type f | wc -l)개)"
fi

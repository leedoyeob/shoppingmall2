#!/bin/bash
# DB + 후기 사진을 암호화해서 /backups에 (backup 컨테이너 안에서 돎)
#   암호화: age 공개키(BACKUP_AGE_RECIPIENT). 서버에는 공개키만 있음 → 서버·백업 폴더를 통째로 뺏겨도 백업은 못 엶
#           여는 비밀키는 운영자 PC·금고(비밀번호 관리자, 종이)에만. 복구 때만 꺼내 씀
#   결과: shop-<시각>.sql.gz.age (DB 전부: 표·트리거·프로시저·이벤트·뷰)
#         shop-<시각>.uploads.tgz.age (후기 사진)
#         shop-<시각>.manifest (표마다 줄 수·트리거 등 개수·파일 해시 — 개인정보 없음, 복구 연습 때 맞춰 봄)
#   보관: BACKUP_KEEP_DAYS일(기본 14) 지난 것은 지움. 다른 곳으로 옮기기는 deploy/backup.sh의 BACKUP_COPY_CMD
set -euo pipefail
: "${MYSQL_ROOT_PASSWORD:?MYSQL_ROOT_PASSWORD 없음}"
: "${BACKUP_AGE_RECIPIENT:?.env에 BACKUP_AGE_RECIPIENT(age 공개키)를 적어 주세요 — deploy/README.md '백업·복구'}"
DB_HOST=${DB_HOST:-db}
OUT=/backups
KEEP=${BACKUP_KEEP_DAYS:-14}
export MYSQL_PWD="$MYSQL_ROOT_PASSWORD"     # 명령줄(-p)에 비밀번호를 안 남김
ts=$(date +%Y%m%d-%H%M%S)
p="$OUT/.part-$ts"; final="$OUT/shop-$ts"
trap 'rm -f "$p".*' EXIT
mkdir -p "$OUT"
q() { mysql -h "$DB_HOST" -uroot -N -B shop -e "$1"; }

# 1) 지금 줄 수·개체 수 (복구 뒤 맞춰 볼 기준)
{
  echo "# 백업 $ts · MySQL $(q 'SELECT VERSION()')"
  q "SELECT CONCAT('TABLE|', TABLE_NAME) FROM information_schema.TABLES WHERE TABLE_SCHEMA = 'shop' AND TABLE_TYPE = 'BASE TABLE' ORDER BY TABLE_NAME" |
    while IFS='|' read -r _ t; do echo "ROWS|$t|$(q "SELECT COUNT(*) FROM \`$t\`")"; done
  echo "OBJ|VIEW|$(q "SELECT COUNT(*) FROM information_schema.VIEWS WHERE TABLE_SCHEMA = 'shop'")"
  echo "OBJ|TRIGGER|$(q "SELECT COUNT(*) FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA = 'shop'")"
  echo "OBJ|ROUTINE|$(q "SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = 'shop'")"
  echo "OBJ|EVENT|$(q "SELECT COUNT(*) FROM information_schema.EVENTS WHERE EVENT_SCHEMA = 'shop'")"
} > "$p.manifest"

# 2) DB: 한 시점 그대로(--single-transaction, 서비스 안 멈춤) → 압축 → 암호화. 평문은 디스크에 안 남김
mysqldump -h "$DB_HOST" -uroot --single-transaction --routines --triggers --events --set-gtid-purged=OFF \
  --default-character-set=utf8mb4 --databases shop | gzip -6 | age -r "$BACKUP_AGE_RECIPIENT" > "$p.sql.gz.age"

# 3) 후기 사진 (없으면 빈 묶음)
if [ -d /data/uploads ]; then
  echo "FILES|uploads|$(find /data/uploads -type f | wc -l)" >> "$p.manifest"
  tar -C /data/uploads -czf - . | age -r "$BACKUP_AGE_RECIPIENT" > "$p.uploads.tgz.age"
fi

# 4) 해시 (옮긴 뒤 깨졌는지 확인용) → 다 끝난 뒤에야 이름을 바꿔 '완성본'으로 (중간에 죽으면 .part만 남고 지워짐)
for f in "$p".sql.gz.age "$p".uploads.tgz.age; do
  [ -f "$f" ] && echo "SHA256|${f##*.part-$ts}|$(sha256sum "$f" | cut -d' ' -f1)" >> "$p.manifest"
done
for f in "$p".*; do mv "$f" "$final${f#$p}"; done
trap - EXIT

# 5) 오래된 것 지우기
find "$OUT" -maxdepth 1 -name 'shop-*' -mtime +"$KEEP" -print -delete | sed 's/^/지움 /'
echo "백업 끝: $final.* ($(du -ch "$final".* | tail -1 | cut -f1))"

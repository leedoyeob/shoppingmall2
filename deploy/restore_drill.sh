#!/bin/bash
# 복구 연습 (보안 기준서 10.4): 암호화 백업을 빈 DB(drill-db)에 실제로 되살려 백업 때와 같은지 맞춰 봄. 운영 DB는 건드리지 않음
#   사용: BACKUP_KEY_FILE=<비밀키 파일> bash deploy/restore_drill.sh [new|<시각>]
#         new(기본) = 지금 백업을 하나 새로 떠서 그것으로 / <시각> = 이미 있는 백업 (예: 20261222-033000)
#   권장: 한 달에 한 번 + 백업 방식을 바꿨을 때. 결과는 deploy/backups/drill-<시각>.txt (기록으로 남김)
#   확인하는 것
#     1. 백업 파일이 평문이 아님 (age 머리말, 'CREATE TABLE' 같은 글자 없음)
#     2. 틀린 열쇠로는 안 열림 · 한 바이트라도 바뀐 파일은 거절 (복구 전에 멈춤)
#     3. 되살린 DB: 표마다 줄 수 · 뷰·트리거·프로시저·이벤트 개수 · 후기 사진 수가 백업 때와 같음
#     4. 무결성 점검(tests/mysql/checks.sql 69개) 결과가 운영 DB와 같음
#     5. 걸린 시간(RTO)과 백업이 얼마나 묵었는지(RPO)
set -uo pipefail
cd "$(dirname "$0")"
KEY=${BACKUP_KEY_FILE:?BACKUP_KEY_FILE=<age 비밀키 파일> 을 주세요 (운영자 PC·금고에 있는 것)}
[ -r "$KEY" ] || { echo "비밀키 파일을 못 읽음: $KEY"; exit 2; }
command -v cygpath >/dev/null && KEY=$(cygpath -m "$KEY")   # Windows(Git Bash)에서 docker에 넘길 경로
export MSYS_NO_PATHCONV=1
mkdir -p backups
report=backups/drill-$(date +%Y%m%d-%H%M%S).txt
exec > >(tee "$report") 2>&1
ok=0; ng=0
pass() { ok=$((ok+1)); echo "OK  $1"; }
fail() { ng=$((ng+1)); echo "NG  $1"; }
run() { docker compose --profile ops run --rm -T -v "$KEY:/key/age.txt:ro" -v "$(pwd)/../tests/mysql/checks.sql:/checks.sql:ro" backup "$@"; }

echo "== 복구 연습 $(date '+%F %T') · $(hostname)"
if [ "${1:-new}" = new ]; then
  docker compose --profile ops run --rm -T backup backup | tail -1
  stamp=$(ls backups/shop-*.sql.gz.age | sort | tail -1 | sed 's#.*/shop-##; s#\.sql\.gz\.age##')
else
  stamp=$1
fi
f=backups/shop-$stamp.sql.gz.age
[ -f "$f" ] || { echo "백업 없음: $f"; exit 2; }
made=$(date -d "${stamp:0:8} ${stamp:9:2}:${stamp:11:2}:${stamp:13:2}" +%s)
echo "백업 $stamp ($(du -h "$f" | cut -f1)) · 지금으로부터 $(( ($(date +%s) - made) / 60 ))분 전 것 (RPO: 이 사이 바뀐 것은 잃음)"

echo "── 1. 평문이 아닌지"
head -c 22 "$f" | grep -q '^age-encryption.org/v1' && pass "age 암호문 머리말" || fail "age 머리말 없음"
[ "$(grep -a -c -E 'CREATE TABLE|INSERT INTO|@naver|010-' "$f")" = 0 ] && pass "SQL·연락처 글자가 파일에 안 보임" || fail "평문 글자가 보임"

echo "── 2. 틀린 열쇠·바뀐 파일은 거절"
run sh -c "age-keygen -o /tmp/other.txt 2>/dev/null; age -d -i /tmp/other.txt /backups/shop-$stamp.sql.gz.age > /dev/null 2>&1" && fail "다른 열쇠로 열림" || pass "다른 열쇠로는 안 열림"
run sh -c "cp /backups/shop-$stamp.sql.gz.age /tmp/t.age; sz=\$(stat -c %s /tmp/t.age); printf 'X' | dd of=/tmp/t.age bs=1 seek=\$((sz/2)) conv=notrunc 2>/dev/null; age -d -i /key/age.txt /tmp/t.age 2>/dev/null | gunzip > /dev/null 2>&1" && fail "바뀐 파일이 그냥 풀림" || pass "한 바이트 바뀐 파일은 거절"

echo "── 3. 빈 DB에 되살리기"
docker compose --profile drill up -d --wait drill-db > /dev/null 2>&1 || { fail "drill-db 못 켬"; exit 1; }
t0=$(date +%s)
run sh -c "restore $stamp --host drill-db --password drill-only --uploads /tmp/up --yes && verify $stamp --host drill-db --password drill-only --uploads /tmp/up --strict" | sed 's/^/    /'
[ "${PIPESTATUS[0]}" = 0 ] && pass "되살리기 + 백업 때와 같음 (줄 수·개체·사진)" || fail "되살리기 또는 맞춰 보기 실패 (위 줄)"
rto=$(( $(date +%s) - t0 ))

echo "── 4. 무결성 점검이 운영 DB와 같은지"
# CHK 줄만: 번호|건수 (STAT 줄은 통계 행 수라 빼고, 설명 글은 비교 안 함)
chk() { run sh -c "MYSQL_PWD=$1 mysql -h $2 -uroot -N -B --default-character-set=utf8mb4 shop < /checks.sql 2>/dev/null" | awk -F'|' '$1 == "CHK" { print $2 "|" $4 }'; }
live=$(chk "\$MYSQL_ROOT_PASSWORD" db); back=$(chk drill-only drill-db)
n=$(echo "$back" | grep -c .)
if [ "$n" -gt 0 ] && [ "$live" = "$back" ]; then pass "점검 $n개 결과가 운영과 같음 (0이 아닌 것 $(echo "$back" | awk -F'|' '$2 != 0' | wc -l)개)"; else fail "점검 결과가 다름 (운영 $(echo "$live" | grep -c .)개 / 되살린 것 ${n}개)"; diff <(echo "$live") <(echo "$back") | head -10; fi

docker compose --profile drill rm -sf drill-db > /dev/null 2>&1
echo "── 결과: 통과 $ok · 실패 $ng · 되살리는 데 ${rto}초 (RTO) · 기록 $report"
[ "$ng" = 0 ]

#!/bin/bash
# 되살린 DB가 백업 때와 같은지 (backup 컨테이너 안에서 돎)
#   verify <시각> --host H --password P [--uploads DIR] [--strict]
#   표가 빠졌거나 트리거·프로시저·이벤트·뷰 개수가 다르면 실패. 줄 수 차이는 경고(--strict면 실패: 서비스가 멈춘 연습 때)
set -uo pipefail
stamp=$1; shift; host=db; pw=""; up=""; strict=""
while [ $# -gt 0 ]; do case "$1" in --host) host=$2; shift 2;; --password) pw=$2; shift 2;; --uploads) up=$2; shift 2;; --strict) strict=1; shift;; *) shift;; esac; done
export MYSQL_PWD="$pw"
q() { mysql -h "$host" -uroot -N -B shop -e "$1" 2>/dev/null; }
bad=0; warn=0; n=0
while IFS='|' read -r k a b; do
  case "$k" in
    ROWS)
      n=$((n+1)); got=$(q "SELECT COUNT(*) FROM \`$a\`") || got=""
      if [ -z "$got" ]; then echo "실패 표 없음: $a"; bad=$((bad+1))
      elif [ "$got" != "$b" ]; then echo "차이 $a: 백업 때 $b · 되살린 것 $got"; if [ -n "$strict" ]; then bad=$((bad+1)); else warn=$((warn+1)); fi; fi ;;
    OBJ)
      case "$a" in
        VIEW) got=$(q "SELECT COUNT(*) FROM information_schema.VIEWS WHERE TABLE_SCHEMA = 'shop'");;
        TRIGGER) got=$(q "SELECT COUNT(*) FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA = 'shop'");;
        ROUTINE) got=$(q "SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = 'shop'");;
        EVENT) got=$(q "SELECT COUNT(*) FROM information_schema.EVENTS WHERE EVENT_SCHEMA = 'shop'");;
      esac
      [ "$got" = "$b" ] && echo "같음 $a $b개" || { echo "실패 $a: 백업 때 $b · 되살린 것 $got"; bad=$((bad+1)); } ;;
    FILES)
      if [ -n "$up" ]; then got=$(find "$up" -type f | wc -l); [ "$got" = "$b" ] && echo "같음 사진 $b개" || { echo "실패 사진: $b · $got"; bad=$((bad+1)); }; fi ;;
  esac
done < "/backups/shop-$stamp.manifest"
echo "표 $n개 줄 수 비교 · 실패 $bad · 경고 $warn"
[ "$bad" = 0 ]

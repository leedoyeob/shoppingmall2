#!/bin/bash
# 암호화 백업 한 번 (서버에서, cron). 예: 매일 03:30 (데모 초기화 4시 전)
#   (crontab -l; echo "30 3 * * * /opt/shoppingmall2/deploy/backup.sh >> /opt/shoppingmall2/deploy/backups/backup.log 2>&1") | crontab -
# 다른 곳으로 복사(권장: 서버가 통째로 사라져도 남게): .env에 BACKUP_COPY_CMD
#   예) BACKUP_COPY_CMD="rclone copy /opt/shoppingmall2/deploy/backups r2:shop-backups --include 'shop-*' --include 'oldkey-*'"
#   암호화된 채로 나가므로 저장소(클라우드)에서도 내용을 못 봄
set -e
cd "$(dirname "$0")"
echo "[$(date '+%F %T')] 백업 시작"
docker compose --profile ops run --rm -T backup backup
copy=$(grep -E '^BACKUP_COPY_CMD=' .env 2>/dev/null | cut -d= -f2- | sed 's/^"//; s/"$//')
if [ -n "$copy" ]; then sh -c "$copy" && echo "다른 곳에 복사함"; fi
echo "[$(date '+%F %T')] 백업 끝"

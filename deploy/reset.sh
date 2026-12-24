#!/bin/bash
# 데모 데이터를 처음 상태로 (방문자가 만든 주문·회원·쿠폰·후기 사진을 지움). cron 예: 0 4 * * * /opt/shoppingmall2/deploy/reset.sh >> /var/log/shop-reset.log 2>&1
set -e
cd "$(dirname "$0")"
echo "[$(date '+%F %T')] 초기화 시작"
docker compose stop app
docker compose rm -sf db app
docker volume rm shop_dbdata shop_uploads
docker volume rm -f shop_audit    # 관리자기록도 처음부터라 예전 봉인 지점은 안 맞음
docker compose up -d --wait db
docker compose up -d app
echo "[$(date '+%F %T')] 초기화 끝"

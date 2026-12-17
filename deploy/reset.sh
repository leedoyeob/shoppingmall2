#!/bin/bash
# 데모 데이터를 처음 상태로 (방문자가 만든 주문·회원·쿠폰을 지움). cron 예: 0 4 * * * /opt/shoppingmall2/deploy/reset.sh >> /var/log/shop-reset.log 2>&1
set -e
cd "$(dirname "$0")"
echo "[$(date '+%F %T')] 초기화 시작"
docker compose stop app
docker compose rm -sf db
docker volume rm shop_dbdata
docker compose up -d --wait db
docker compose up -d app
echo "[$(date '+%F %T')] 초기화 끝"

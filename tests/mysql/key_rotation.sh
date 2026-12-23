#!/bin/bash
# 암호화 키 교체 도구 시험 (2026-12-23): 배포 덤프를 쓰고 버리는 DB(shoprot)에 넣고 KeyRotationDbTest
#   멈춰야 하는 4가지(못 푸는 값·앱 켜짐·모르는 암호문 칸·검색값 다름)에서 한 줄도 안 바뀌는지 + 성공 뒤 값·검색값
# 사용법: bash tests/mysql/key_rotation.sh   (mysql84 컨테이너, 1분쯤)
set -euo pipefail
cd "$(dirname "$0")/../.."
C=${MYSQL_C:-mysql84}
my() { docker exec -i "$C" mysql -uroot -proot --default-character-set=utf8mb4 "$@" 2> >(grep -v 'Using a password' >&2); }
trap 'my -e "DROP DATABASE IF EXISTS shoprot"' EXIT
my -e "DROP DATABASE IF EXISTS shoprot; CREATE DATABASE shoprot CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_as_cs"
gunzip -c deploy/initdb/shop.sql.gz | my shoprot
# 샘플에 환불계좌가 없어 잘못된 입력 시험 A19의 준비 문장(취소 → 인증완료 계좌 → 환불계좌)을 빌려 한 줄 넣음
{ echo "SET @load_mode = 0, @delivery_load = 0, @admin_id = 'admin02', @access_ip = '10.0.0.2';"
  sed -n '/^-- 사례 A19 /,/^-- 사례 A20 /p' tests/mysql/negative_cases.sql | grep '^INSERT'; } | my shoprot
export KEYROT_DB_URL="jdbc:mysql://localhost:${MYSQL_PORT:-3307}/shoprot?serverTimezone=Asia/Seoul&characterEncoding=UTF-8&connectionCollation=utf8mb4_0900_as_cs&allowPublicKeyRetrieval=true&useSSL=false" KEYROT_DB_PASSWORD=root
cd backend && sh ./mvnw -B -ntp test -Dtest='KeyRotation*Test'

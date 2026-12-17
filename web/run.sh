#!/bin/bash
# 쇼핑몰 빌드·실행 (PC에 Java·Maven 설치 없이 Docker로)
#   1) Docker 네트워크 shopnet에 mysql84를 연결 (프로그램이 mysql84라는 이름으로 DB에 접속)
#   2) maven 컨테이너로 빌드 → web/target/shop-web.jar
#   3) shopweb 컨테이너로 실행 → http://localhost:8080 (관리자 화면은 React: frontend /admin)
# 사용법: bash web/run.sh   (8080을 다른 프로그램이 쓰면 WEB_PORT=8090 bash web/run.sh)
#                (DB를 처음 상태로: bash web/db/setup.sh 먼저)
set -e
cd "$(dirname "$0")"
docker network inspect shopnet >/dev/null 2>&1 || docker network create shopnet >/dev/null
docker network inspect shopnet --format '{{range .Containers}}{{.Name}} {{end}}' | grep -qw mysql84 || docker network connect shopnet mysql84
docker rm -f shopweb >/dev/null 2>&1 || true   # 켜진 프로그램이 jar 파일을 잡고 있으면 빌드가 실패함
echo "[빌드] maven (처음에는 라이브러리를 받느라 몇 분 걸림)"
MSYS_NO_PATHCONV=1 docker run --rm -v "$(pwd -W 2>/dev/null || pwd)":/app -v shop-m2:/root/.m2 -w /app maven:3.9-eclipse-temurin-21 mvn -q -B package -DskipTests
# 후기 사진 폴더: 관리자 화면(React) 백엔드와 같이 씀 (backend/uploads → 컨테이너 /uploads)
mkdir -p ../backend/uploads
UPLOADS=${UPLOADS:-$(cd ../backend/uploads && (pwd -W 2>/dev/null || pwd))}
MSYS_NO_PATHCONV=1 docker run -d --name shopweb --network shopnet -p ${WEB_PORT:-8080}:8080 -e TZ=Asia/Seoul \
  -v "$(pwd -W 2>/dev/null || pwd)/target":/app -v "$UPLOADS":/uploads eclipse-temurin:21-jre java -jar /app/shop-web.jar >/dev/null
echo "[실행] 켜지는 중… (docker logs -f shopweb)"
for i in $(seq 1 60); do
  if curl -s -o /dev/null http://localhost:${WEB_PORT:-8080}/; then echo "[완료] http://localhost:${WEB_PORT:-8080}  (관리자 화면은 React: http://localhost:5173/admin)"; exit 0; fi
  sleep 2
done
echo "[실패] 켜지지 않음: docker logs shopweb"; exit 1

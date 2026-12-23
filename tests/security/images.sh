#!/bin/bash
# 서버에 올라갈 컨테이너 이미지 4개(app·web·db·backup)를 만들어 취약점 검사 + 부품 목록(SBOM) (2026-12-23)
#   고친 판이 나온 '높음·심각'이 하나라도 있으면 끝 코드 1. 받아들인 것은 .trivyignore.yaml (이유·만료일)
#   코드·의존성 검사(CI security 단계)와 다른 점: 기본 이미지의 운영체제 패키지와 딸려 온 프로그램까지 봄
#   사용법: bash tests/security/images.sh   → out/images/<이름>.txt · <이름>.cdx.json(CycloneDX)
set -uo pipefail
cd "$(dirname "$0")/../.."
O=out/images; mkdir -p $O; R=$(pwd); command -v cygpath > /dev/null && R=$(cygpath -m "$R")
export MSYS_NO_PATHCONV=1
T="docker run --rm -v //var/run/docker.sock:/var/run/docker.sock -v shop-trivy-cache:/root/.cache -v $R:/repo aquasec/trivy:0.77.0"
build() { docker build -q -t "shop-scan-$1" -f "$2" "$3" > "$O/$1.build.txt" 2>&1 || { echo "FAIL $1 빌드"; tail -15 "$O/$1.build.txt"; return 1; }; }
scan() {   # 목록을 한 번 받아 두고 넷이 같이 읽음
  local o="--skip-db-update --skip-java-db-update --cache-backend memory --quiet"
  $T image $o --scanners vuln --severity HIGH,CRITICAL --ignore-unfixed --exit-code 1 --ignorefile /repo/.trivyignore.yaml "shop-scan-$1" > "$O/$1.txt" 2>&1; local rc=$?
  $T image $o --format cyclonedx --output "/repo/$O/$1.cdx.json" "shop-scan-$1" > /dev/null 2>&1 && [ -s "$O/$1.cdx.json" ] || { echo "FAIL $1 부품 목록"; rc=1; }
  [ $rc = 0 ] && echo "OK   $1 (부품 $(grep -c '"bom-ref"' "$O/$1.cdx.json")개)" || { echo "FAIL $1"; cut -c1-200 "$O/$1.txt" | head -60; }
  return $rc
}
all() { local p=() bad=0; for x in "$@"; do $x & p+=($!); done; for x in "${p[@]}"; do wait $x || bad=1; done; return $bad; }
b1() { build app backend/Dockerfile backend; }; b2() { build web frontend/Dockerfile .; }; b3() { build db deploy/db/Dockerfile deploy/db; }; b4() { build backup deploy/backup/Dockerfile deploy/backup; }
d1() { $T image --download-db-only --quiet; }; d2() { $T image --download-java-db-only --quiet; }
rm -f $O/*
all b1 b2 b3 b4 d1 d2 || exit 1
s1() { scan app; }; s2() { scan web; }; s3() { scan db; }; s4() { scan backup; }
all s1 s2 s3 s4 && echo "이미지 4개 모두 통과" || { echo "걸린 이미지가 있음"; exit 1; }

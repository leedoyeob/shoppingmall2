#!/bin/bash
# 코드 정적 분석 SAST (보안 기준서 15, 2026-12-23): Semgrep 공개 규칙으로 백엔드·화면·CI 설정·Dockerfile을 봄. CI 'sast' 단계와 같은 명령
#   bash tests/security/semgrep.sh [폴더(기본: 저장소 전체)]    → 걸리는 것이 하나라도 있으면 끝 코드 1. 2분쯤
#   Docker만 있으면 됨 (서버·DB 필요 없음). 코드는 밖으로 안 나감 (규칙만 내려받음, --metrics=off)
#   받아들일 때: 그 줄에 'nosemgrep: 규칙이름'과 이유를 적음 (파일·규칙을 통째로 빼지 않음)
#   안 보는 것: tests/ 등 Semgrep 기본 제외, erd/ (만들어진 ERD 뷰어 한 파일이 커서 시간 초과)
set -uo pipefail
cd "${1:-$(dirname "$0")/../..}" || exit 2
src=$(pwd); command -v cygpath >/dev/null && src=$(cygpath -m "$src")
MSYS_NO_PATHCONV=1 docker run --rm -v "$src:/src:ro" -w /src \
  -e GIT_CONFIG_COUNT=1 -e GIT_CONFIG_KEY_0=safe.directory -e GIT_CONFIG_VALUE_0=/src \
  semgrep/semgrep:1.189.0 semgrep scan --metrics=off --disable-version-check --error --exclude erd \
  --config p/default --config p/java --config p/typescript --config p/react --config p/owasp-top-ten \
  --config p/dockerfile --config p/github-actions .

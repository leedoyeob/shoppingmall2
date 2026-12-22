# 쇼핑몰 화면 (React). 빌드한 정적 파일을 Caddy가 보여 주고 /api는 백엔드로 넘김 (deploy/Caddyfile)
# 빌드 위치는 저장소 맨 위 (상품 원단 그림 생성기 tools/catalog가 필요함). 보내는 파일은 Dockerfile.dockerignore가 고름
FROM node:22-alpine AS build
WORKDIR /src/frontend
COPY frontend/package.json frontend/package-lock.json ./
RUN npm ci --no-audit --no-fund
COPY tools/catalog /src/tools/catalog
COPY frontend /src/frontend
RUN npm run build

FROM caddy:2-alpine
# root가 아닌 사용자로 (Trivy DS-0002, 2026-12-22). caddy 실행 파일에 80·443을 열 권한(cap_net_bind_service)이 붙어 있어 그대로 됨
#   인증서·설정 저장 폴더(/data·/config)만 이 사용자 것으로
RUN addgroup -S -g 1001 web && adduser -S -D -H -u 1001 -G web web \
 && mkdir -p /data/caddy /config/caddy && chown -R web:web /data /config
COPY --from=build /src/frontend/dist /srv
USER web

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
COPY --from=build /src/frontend/dist /srv

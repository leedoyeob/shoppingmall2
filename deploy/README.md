# 서버에 올리기 (포트폴리오 공개 데모)

리눅스 서버 1대에 Docker로 DB·쇼핑몰·HTTPS를 한 번에 올립니다. 도메인을 사지 않아도 됩니다.

| 파일 | 하는 일 |
|---|---|
| `docker-compose.yml` | MySQL 8.4 + 쇼핑몰(`web/Dockerfile`로 빌드) + Caddy(HTTPS 자동) |
| `initdb/shopweb.sql.gz` | 처음 켤 때 넣는 DB (스키마·트리거 252개·프로시저·이벤트·샘플 데이터·데모 비밀번호) |
| `Caddyfile` | `DOMAIN`으로 들어온 요청을 쇼핑몰로, 인증서는 Let's Encrypt에서 자동 발급·갱신 |
| `reset.sh` | 데모 데이터를 처음 상태로 (cron으로 매일) |
| `make_dump.sh` | (내 PC) DB를 바꿨을 때 `initdb/shopweb.sql.gz` 다시 만들기 |
| `.env.example` | 서버마다 다른 값 (도메인·DB 비밀번호) |

## 1. 서버 준비

메모리 1GB 이상, Ubuntu 22.04/24.04 권장 (CPU는 x86·ARM 둘 다 됨).

- **무료**: Oracle Cloud Always Free (ARM 서버, 카드 등록 필요·과금 없음)
- **유료**: AWS Lightsail · 네이버 클라우드 · Vultr 등 월 5~7달러 (1~2GB)

방화벽(클라우드 보안 그룹)에서 **80, 443 포트**를 열어 주세요. 22(SSH)는 내 IP만 허용 권장.

## 2. Docker 설치 · 소스 받기

```bash
curl -fsSL https://get.docker.com | sudo sh
sudo usermod -aG docker $USER && newgrp docker
sudo git clone https://github.com/leedoyeob/shoppingmall2 /opt/shoppingmall2
sudo chown -R $USER /opt/shoppingmall2
cd /opt/shoppingmall2/deploy
```

메모리 1GB 서버면 스왑을 잡아 두면 빌드가 안전합니다:
`sudo fallocate -l 2G /swapfile && sudo chmod 600 /swapfile && sudo mkswap /swapfile && sudo swapon /swapfile`

## 3. 설정 (.env)

```bash
cp .env.example .env
nano .env
```

- `DOMAIN`
  - 도메인이 없으면: 서버 공인 IP가 `3.35.10.20`이면 `3-35-10-20.sslip.io` (가입 없이 IP로 연결되는 무료 이름, HTTPS 인증서도 받힘)
  - 도메인이 있으면: DNS에 A 레코드(서버 IP)를 만든 뒤 `shop.example.com`
- `MYSQL_ROOT_PASSWORD`, `MYSQL_PASSWORD`: 긴 무작위 문자열 (`openssl rand -base64 24`)

## 4. 켜기

```bash
docker compose up -d --build     # 처음엔 빌드·DB 넣기로 3~5분
docker compose ps                # db healthy, app·caddy Up
docker compose logs -f app       # 'Started ShopApplication' 이 보이면 끝
```

→ `https://<DOMAIN>` (쇼핑몰). 로그인 화면의 데모 계정 버튼으로 바로 들어갈 수 있습니다.

> **2026-12-17: 지금은 쓸 수 없음.** 고객·관리자 모두 React(`frontend/`) + Spring(`backend/`)으로 정하고 web/을 지웠는데, 이 배포 묶음은 아직 `../web`을 빌드함. React 화면 + backend 배포로 바꿔야 함 (할 일).

## 5. 매일 초기화 (권장)

방문자가 주문·가입·쿠폰 발급을 해도 다음 날 처음 상태로 돌아가게:

```bash
chmod +x reset.sh
(crontab -l 2>/dev/null; echo "0 4 * * * /opt/shoppingmall2/deploy/reset.sh >> /opt/shoppingmall2/deploy/reset.log 2>&1") | crontab -
```

`.env`의 `DEMO_RESET`(예: `매일 새벽 4시에`)이 맨 위 안내 띠에 보입니다. 초기화는 30초~1분, 그동안 사이트가 잠깐 멈춥니다.

## 6. 고친 코드 반영

```bash
cd /opt/shoppingmall2 && git pull
cd deploy && docker compose up -d --build app      # 프로그램만
./reset.sh                                         # DB 파일(initdb)이 바뀌었으면 DB도 다시
```

## 데모 모드에서 다른 점 (`SHOP_DEMO=true`)

- 맨 위 파란 안내 띠: 포트폴리오 데모 · 실제 결제·배송 없음 · 초기화 시각 · 소스 링크
- 로그인 화면에 데모 계정 버튼 (회원 user1·2·6)
- 함께 쓰는 샘플 계정(user1~)은 비밀번호 변경·탈퇴를 막음 (직접 가입한 계정은 됨)
- 결제는 데모 결제창 (실제 PG 연동 없음)

## 보안 메모

- DB 포트(3306)는 밖으로 열지 않음. 쇼핑몰도 Caddy를 통해서만 (`expose`만)
- 쇼핑몰은 DB 전용 계정 `shop`(shopweb DB만)으로 접속, root 비밀번호는 `.env`에만
- 프록시 뒤라 `SERVER_FORWARD_HEADERS_STRATEGY=native`: 로그인 잠금이 손님 실제 IP 기준으로 동작, HTTPS면 HSTS
- `.env`는 `.gitignore`에 있음 (저장소에 올리지 않음)

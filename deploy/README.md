# 서버에 올리기 (포트폴리오 공개 데모)

리눅스 서버 1대에 Docker로 DB·백엔드·화면·HTTPS를 한 번에 올립니다. 도메인을 사지 않아도 됩니다.
고객 화면은 `https://<DOMAIN>/`, 관리자 화면은 `https://<DOMAIN>/admin` (둘 다 React, 서버는 Spring 하나).

| 파일 | 하는 일 |
|---|---|
| `docker-compose.yml` | `db` MySQL 8.4 · `app` 백엔드(`backend/Dockerfile`, demo 프로필) · `web` 화면(`frontend/Dockerfile`: React 빌드 + Caddy, HTTPS 자동) |
| `initdb/shop.sql.gz` | 처음 켤 때 넣는 DB (스키마·트리거 260개·프로시저·이벤트·샘플 주문·상품 250개) |
| `initdb/zz_demo_history.sql.gz` | 그다음 넣는 통계용 이력: 넣는 날 기준 **어제까지 90일** 회원 약 1,500명·주문 약 4,300건(취소·입금기한만료·반품·구매확정·후기·장바구니·로그인·비용, 비회원 주문 약 6%, 배송 문제 60여 건) (`tools/demo/history.mjs`가 만듦) |
| `Caddyfile` | 화면 파일은 바로 보여 주고 `/api`는 백엔드로. 인증서는 Let's Encrypt에서 자동 발급·갱신 |
| `reset.sh` | 데모 데이터를 처음 상태로 (cron으로 매일) |
| `make_dump.sh` | (내 PC) DB 설계·샘플을 바꿨을 때 `initdb/shop.sql.gz`·`zz_demo_history.sql.gz` 다시 만들기 (시험용 DB `shop`은 안 건드림) |
| `server_setup.sh` | 새 서버 보안 준비 한 번에 (방화벽·SSH·fail2ban·자동 업데이트·Docker·`.env`·백업 예약), `--check`는 점검만 |
| `migrate.sh` | 데이터를 둔 채 DB 구조만 바꾸기 (`sql/migrations/`) |
| `.env.example` | 서버마다 다른 값 (도메인·DB 비밀번호·암호화 키) |

## 1. 서버 준비

메모리 **2GB 이상** 권장 (MySQL + Java 백엔드 + 처음 빌드). 1GB면 아래 스왑이 꼭 필요합니다. Ubuntu 22.04/24.04 권장 (CPU는 x86·ARM 둘 다 됨).

- **무료**: Oracle Cloud Always Free (ARM 서버, 카드 등록 필요·과금 없음)
- **유료**: AWS Lightsail · 네이버 클라우드 · Vultr 등 월 10달러 안팎 (2GB)

방화벽(클라우드 보안 그룹)에서 **80, 443 포트**를 열어 주세요. 22(SSH)는 내 IP만 허용 권장.

### 한 번에 하기 (2026-12-23)

아래 2·3절과 7절의 예약을 `server_setup.sh`가 대신합니다. 먼저 내 PC에서 SSH 열쇠를 등록하고(`ssh-copy-id`), 백업 열쇠를 만듭니다(`age-keygen -o shop-backup-key.txt`, 비밀키 파일은 금고에).

```bash
sudo git clone https://github.com/leedoyeob/shoppingmall2 /opt/shoppingmall2 && cd /opt/shoppingmall2/deploy
sudo bash server_setup.sh --domain <도메인> --backup-key age1… --demo-reset --up   # --up: 쇼핑몰까지 켬
sudo bash server_setup.sh --check       # 언제든 점검만
```

- 다른 창에서 SSH가 되는지 확인한 뒤 지금 창을 닫으세요. 등록된 열쇠가 없으면 비밀번호 로그인은 끄지 않고 알려 줍니다
- 이미 있는 비밀값은 바꾸지 않습니다. 만든 `.env`는 금고에 복사
- 도커가 여는 80·443은 ufw를 거치지 않습니다. DB·백엔드 포트는 compose에서 아예 열지 않습니다
- 빈 Ubuntu 22.04·24.04 컨테이너에서 처음부터 끝까지 리허설함 (2026-12-23, 결과는 `docs/보안.md` 3절). 실제 클라우드 서버에서는 아직 안 돌려 봄

## 2. Docker 설치 · 소스 받기

```bash
curl -fsSL https://get.docker.com | sudo sh
sudo usermod -aG docker $USER && newgrp docker
sudo git clone https://github.com/leedoyeob/shoppingmall2 /opt/shoppingmall2
sudo chown -R $USER /opt/shoppingmall2
cd /opt/shoppingmall2/deploy
```

스왑 (1~2GB 서버면 잡아 두면 빌드가 안전):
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
- `SHOP_CRYPTO_KEY`: 주문자 연락처 암호화 키 `openssl rand -base64 32` (손으로 고치면 예전 값을 못 읽음. 바꿀 때는 `rotate_key.sh`, 7-1절)
- `SHOP_AUDIT_KEY`: 관리자기록 봉인 키 `openssl rand -base64 32` (바꾸지 않기. 바꾸면 예전 기록이 모두 "바뀜"으로 나옴)
- `PG_WEBHOOK_SECRET`: `openssl rand -hex 24`

## 4. 켜기

```bash
docker compose up -d --build     # 처음엔 빌드·DB 넣기로 5~10분
docker compose ps                # db healthy, app·web Up
docker compose logs -f app       # 'Started BackendApplication' 이 보이면 끝
```

→ `https://<DOMAIN>` 고객 화면, `https://<DOMAIN>/admin` 관리자 화면. 로그인 화면의 데모 계정 버튼으로 바로 들어갈 수 있습니다.

점검 (내 PC에서, 주문 1건이 생김): `bash tests/api/deploy_smoke.sh https://<DOMAIN>` → `통과 18 / 실패 0`

## 5. 매일 초기화 (권장)

방문자가 주문·가입·쿠폰 발급을 해도 다음 날 처음 상태로 돌아가게:

```bash
chmod +x reset.sh
(crontab -l 2>/dev/null; echo "0 4 * * * /opt/shoppingmall2/deploy/reset.sh >> /opt/shoppingmall2/deploy/reset.log 2>&1") | crontab -
```

`.env`의 `DEMO_RESET` 문구가 맨 위 안내 띠에 보입니다. 초기화는 1~2분(이력 90일을 그날 기준으로 다시 넣음), 그동안 사이트가 잠깐 멈춥니다.

## 6. 고친 코드 반영

```bash
cd /opt/shoppingmall2 && git pull
cd deploy && docker compose up -d --build app web   # 프로그램만
./reset.sh                                          # DB 파일(initdb)이 바뀌었으면 DB도 다시
```

데이터를 지우지 않고 DB 구조만 바꿀 때는 `reset.sh` 대신 `migrate.sh` (백업 공개키가 먼저 있어야 함, 7절):

```bash
bash migrate.sh --list     # 할 것 보기
bash migrate.sh            # 백업 → 앱 멈춤 → 잠긴 계정 migrator를 잠깐 풀어 적용 → 다시 잠금 → 앱 켬
```

migrator는 도는 동안만 `SYSTEM_USER`도 받습니다 (root가 만든 트리거·프로시저·EVENT를 바꾸려면 MySQL 8이 요구함, 2026-12-29 `004`에서 발견). 계정을 만들거나 바꾸는 권한은 여전히 없고, 끝나면 거둬 다시 잠급니다.

MySQL은 구조 변경을 되돌릴 수 없어, 중간에 실패하면 거기서 멈춥니다. 새 변경은 `sql/migrations/NNN_이름.sql`로 만들고 원본(`mmd/`·`sql/mysql/`)도 같이 고칩니다.

## 7. 백업·복구 (2026-12-22, 보안 기준서 10.4)

DB(표·트리거·프로시저·이벤트)와 후기 사진을 **age로 암호화**해서 `deploy/backups/`에 남깁니다. 서버에는 공개키만 있어서 서버나 백업 폴더를 통째로 뺏겨도 백업은 못 엽니다.

```bash
# (내 PC, 한 번) 열쇠 만들기: age 설치 후. 비밀키 파일은 금고에, 'Public key: age1…'만 서버 .env의 BACKUP_AGE_RECIPIENT로
age-keygen -o shop-backup-key.txt
# (서버) 매일 03:30 백업 + 14일 보관 (+ BACKUP_COPY_CMD가 있으면 다른 곳에 복사)
chmod +x backup.sh restore_drill.sh
(crontab -l 2>/dev/null; echo "30 3 * * * /opt/shoppingmall2/deploy/backup.sh >> /opt/shoppingmall2/deploy/backups/backup.log 2>&1") | crontab -
```

- 한 번 만들 때 생기는 것: `shop-<시각>.sql.gz.age`(DB) · `.uploads.tgz.age`(사진) · `.manifest`(표마다 줄 수·해시, 개인정보 없음)
- **복구 연습** (매달, 운영 DB는 안 건드림 — 빈 DB에 되살려 맞춰 봄): `BACKUP_KEY_FILE=<비밀키> bash restore_drill.sh` → `backups/drill-<시각>.txt`
- **실제 복구** (DB가 망가졌을 때): `docs/사고_대응.md` 5절 C

```bash
docker compose stop app
docker compose --profile ops run --rm -T -v <비밀키 파일>:/key/age.txt:ro backup restore latest --uploads /data/uploads --yes
docker compose start app
```

## 7-1. 암호화 키 바꾸기 (2026-12-23, 보안 기준서 7.3)

`SHOP_CRYPTO_KEY`가 새었거나 정기적으로 바꿀 때. **2026-12-24 이전 DB를 올릴 때도 한 번 필요** (`migrate.sh` 다음에): 새 앱은 행에 묶인 암호문(`enc:v2:`)만 읽으므로 옛 `enc:v1:`을 바꿔 줌. 7절의 백업 공개키가 먼저 있어야 합니다.

```bash
bash rotate_key.sh          # 못 푸는 값이 있으면 개수를 알려 주고 멈춤
bash rotate_key.sh 8654     # 원래부터 못 푸는 값(데모·이관 자료)이 맞으면 그 수를 적어서
```

- 하는 일: 미리 보기 → 백업 → 옛 키를 `backups/oldkey-<시각>.age`로 잠가 보관(백업 비밀키로 열림) → 앱 멈춤 → 주문자 연락처·계좌번호·관리자 인증 앱 비밀값과 검색값을 새 키로 → `.env` 바꿈 → 앱 켬
- 내 PC 임시 서버에서 앱이 멈춘 시간은 22초 (다시 암호화한 값 3개, 못 푸는 값 8,654개). 실제 값이 많으면 더 걸림
- 한 트랜잭션이라 중간에 실패하면 DB는 그대로이고 옛 키로 앱이 다시 켜짐. 끊겼으면 같은 명령을 한 번 더
- 끝난 뒤: 금고의 `.env` 사본 바꾸기, 백업 한 번 더. 진행 중이던 1원 계좌 인증(10분짜리)은 다시 요청해야 함
- 예전 백업을 되살릴 때는 그때의 옛 키가 있어야 함 → `oldkey-*.age`도 백업과 같이 다른 곳에 복사 (`BACKUP_COPY_CMD`)
- 이 기능보다 먼저 만든 DB는 트리거가 옛것이라 계좌가 있으면 멈춤(바뀌는 것 없음) → `migrate.sh`를 먼저
- 시험: `bash tests/mysql/key_rotation.sh`

## 8. 보안 검사·사고 대응 연습 (내 PC 임시 서버에서)

`.env`의 `DOMAIN=localhost, shop.internal`, `HTTP_PORT=8088`, `HTTPS_PORT=8443`로 켜면 내 PC가 임시 서버가 됩니다 (Caddy가 자체 인증서로 HTTPS).

- ZAP: `bash tests/security/zap.sh` (수동 검사, 몇 분) · `bash tests/security/zap.sh full` (실제 공격 요청까지, 최대 40분). 받아들인 경고와 이유는 `tests/security/zap_rules.tsv`
- 관리자 계정 탈취 연습: `bash tests/security/incident_drill.sh https://localhost:8443`
- 능동 검사·연습은 데이터를 만들고 바꾸므로 운영 서버에서는 돌리지 않습니다

## 데모 모드에서 다른 점 (백엔드 `demo` 프로필, `backend/src/main/resources/application-demo.yml`)

- 맨 위 남색 안내 띠: 포트폴리오 데모 · 실제 결제·배송 없음 · 초기화 시각 · 관리자 화면 링크
- 로그인 화면에 데모 계정 버튼: 고객 `user1` / `user1234`, 관리자 `admin02`(모든 메뉴)·`admin01`(주문·배송·통계) / `admin1234!`
- 휴대폰 인증번호·관리자 2차 인증 번호를 화면에 보여 줌 (문자 업체·인증 앱 없이 해 볼 수 있게)
- 결제는 가짜 PG (실제 결제 없음), 소셜 로그인은 가짜 업체 (`SOCIAL_FAKE=false` + 업체 키를 넣으면 진짜)
- 같이 쓰는 데모 계정은 지킴 (`com.shop.demo`)
  - 막음: 데모 고객의 비밀번호·휴대폰 바꾸기·탈퇴, 데모 관리자 계정 고치기(비밀번호·인증 앱 초기화·상태·권한)·데모 고객 정지 → `403 DEMO_ACCOUNT`
  - 5분마다 되돌림: 비밀번호 찾기로 바뀐 비밀번호, 일부러 틀려서 잠긴 계정
  - 직접 가입한 계정·새로 만든 관리자는 다 됨

## 통계 데모 이력 (`initdb/zz_demo_history.sql.gz`)

관리자 통계 화면이 비어 보이지 않게, 넣는 날 기준 어제까지 90일 동안의 가상 회원·주문을 넣습니다. 매일 초기화하면 날짜가 그날 기준으로 다시 맞춰집니다.

- 앱과 같은 규칙으로 넣음: 금액(브론즈 등급·배송비·반품 배송비 차감), 주문·결제·배송·재고·적립금 이력 글, 결제는 가짜 PG(`테스트PG`) 거래번호, 마지막에 등급 배치·통계 새로 고침
- 빠르게 넣으려고 이관 모드(`docs/데이터_이관_절차.md`)로 한꺼번에 넣고, 행마다 표 전체를 훑는 검사 트리거 5개는 넣는 동안만 빼고 같은 검사를 한 번 돌린 뒤 원래대로(같은 순서) 되돌림
- 다른 점: 이력 주문의 **주문자 연락처·이메일은 서버 암호화 키로 만든 값이 아니라 관리자 화면에 빈칸**(받는 사람 연락처는 보임), 결제수단은 앱이 받는 카드·간편결제·가상계좌만, 반품은 카드·간편결제 주문만, 택배사는 지금 계약 중인 곳만
- 이력 회원은 로그인할 수 없음 (데모 계정은 위 버튼)
- 시험: `bash tests/mysql/demo_history_check.sh` (복사본 DB에 넣어 보고 오류·점검·통계 표 = 원본 뷰를 확인)

## 보안 메모

- 망 나누기: 인터넷 ─ web ─ app ─ db. app과 db가 있는 망은 인터넷으로 나가는 길이 없음. 진짜 문자·결제 업체를 붙일 때는 app에 나가는 길을 따로 열어야 함
- 올린 뒤 내 PC에서 `node tests/security/live_check.mjs https://<DOMAIN>` (밖에서 본 보안). 사기 전 리허설은 `bash tests/security/server_rehearsal.sh`
- DB 포트(3306)·백엔드(8080)는 밖으로 열지 않음. 들어오는 길은 `web`(Caddy) 80·443뿐
- 백엔드는 DB 전용 계정 `shop`(shop DB만)으로 접속, root 비밀번호는 `.env`에만
- 프록시 뒤라 `forward-headers-strategy: native`: 로그인 잠금·작업기록이 손님 실제 IP 기준, 세션 쿠키는 Secure
- 데모 계정 비밀번호는 일부러 공개한 값. 진짜 손님 정보를 받는 운영이라면 demo 프로필을 쓰지 않음
- `.env`는 `.gitignore`에 있음 (저장소에 올리지 않음)
- 비밀값은 앱에 `/run/secrets` 파일로 들어감 (환경 변수 아님). 앱은 일반 사용자·리눅스 특권 없음, DB도 일반 사용자·특권 없음(`db/Dockerfile`), 화면(Caddy)은 80·443 여는 권한만·파일 쓰기 막음
- 이미지는 해시로 고정. Dependabot이 올린 판을 받으면 `docker compose up -d --build`, 운영체제 패치만 새로 받으려면 `docker compose build --no-cache`
- 올린 사진 악성코드 검사(ClamAV): 메모리 4GB 이상이면 `.env`에 `COMPOSE_PROFILES=av`·`SCAN_HOST=clamav`. 켠 뒤 검사기가 멈추면 사진 올리기도 막힘

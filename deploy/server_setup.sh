#!/bin/bash
# 새 서버 보안 준비 (Ubuntu 22.04·24.04, root로, 2026-12-23). 여러 번 돌려도 됨 (이미 된 것은 그대로)
#   bash server_setup.sh --domain <도메인> --backup-key <age1… 공개키> [--demo-reset]
#   bash server_setup.sh --check        바꾸지 않고 지금 상태만 점검 (안 된 것이 있으면 끝 코드 1)
# 하는 일
#   1. 자동 보안 업데이트   2. 방화벽: 22(자주 두드리면 막음)·80·443만   3. SSH: 비밀번호 로그인 끔 (열쇠가 등록돼 있을 때만)
#   4. fail2ban(SSH)        5. Docker + 로그 크기 제한                   6. .env: 비밀값을 무작위로 만들고 600
#   7. 매일 03:30 암호화 백업 예약 (--demo-reset이면 04:00 데모 초기화도)
# 백업 열쇠는 서버가 아니라 내 PC에서: age-keygen -o shop-backup-key.txt → 비밀키 파일은 금고에, 'Public key: age1…'만 여기에
set -euo pipefail
cd "$(dirname "$0")"
HERE=$(pwd)
DOMAIN=""; KEY=""; RESET=""; CHECK=""
while [ $# -gt 0 ]; do
  case "$1" in
    --domain) DOMAIN=${2:?도메인}; shift 2 ;;
    --backup-key) KEY=${2:?age 공개키}; shift 2 ;;
    --demo-reset) RESET=1; shift ;;
    --check) CHECK=1; shift ;;
    *) echo "모르는 옵션 $1"; exit 2 ;;
  esac
done
[ "$(id -u)" = 0 ] || { echo "root로 돌려 주세요 (sudo)"; exit 2; }
svc() { if [ -d /run/systemd/system ]; then systemctl "$@"; else echo "  (systemd 없음: systemctl $* 건너뜀)"; fi; }
env_get() { grep -E "^$1=" .env 2>/dev/null | tail -1 | cut -d= -f2- || true; }

# ── 점검
bad=0
t() { if eval "$2" > /dev/null 2>&1; then echo "OK  $1"; else echo "NG  $1"; bad=$((bad + 1)); fi; }
check() {
  local ssh ufw k
  ssh=$(sshd -T 2>/dev/null || true); ufw=$(ufw status 2>/dev/null || true)
  t "자동 보안 업데이트" "grep -q 'Unattended-Upgrade \"1\"' /etc/apt/apt.conf.d/20auto-upgrades"
  t "방화벽 켜짐" "grep -q 'Status: active' <<< \"\$ufw\""
  t "방화벽: 22·80·443 말고 열린 것 없음" "! grep -E 'ALLOW|LIMIT' <<< \"\$ufw\" | grep -vqE '^(22/tcp|80/tcp|443/tcp|443/udp)( \\(v6\\))? '"
  t "SSH 비밀번호 로그인 꺼짐" "grep -qx 'passwordauthentication no' <<< \"\$ssh\" && grep -qx 'kbdinteractiveauthentication no' <<< \"\$ssh\""
  t "SSH root는 열쇠로만" "grep -qxE 'permitrootlogin (no|without-password|prohibit-password)' <<< \"\$ssh\""
  t "fail2ban 설정" "grep -q 'enabled = true' /etc/fail2ban/jail.d/sshd.local"
  t "Docker 로그 크기 제한" "grep -q max-size /etc/docker/daemon.json"
  t ".env 권한 600" "[ \"\$(stat -c %a .env)\" = 600 ]"
  for k in DOMAIN MYSQL_ROOT_PASSWORD MYSQL_PASSWORD SHOP_CRYPTO_KEY PG_WEBHOOK_SECRET; do
    t ".env $k 채움" "v=\$(env_get $k); [ -n \"\$v\" ] && case \"\$v\" in *여기에*|3-35-10-20*) false ;; esac"
  done
  t ".env 백업 공개키" "env_get BACKUP_AGE_RECIPIENT | grep -qE '^age1[0-9a-z]{58}\$'"
  t "서버에 백업 비밀키가 없음" "! grep -rlsq 'AGE-SECRET-KEY-1' \"\$HERE\" /root --include='*.txt' --include='*.key' --include='.env'"
  t "백업 예약" "grep -q backup.sh /etc/cron.d/shop"
  t "백업을 다른 곳에도 복사 (BACKUP_COPY_CMD)" "[ -n \"\$(env_get BACKUP_COPY_CMD)\" ]"
  echo "안 된 것 $bad개"
}
if [ -n "$CHECK" ]; then check; [ "$bad" = 0 ]; exit; fi

[ -n "$DOMAIN" ] && [ -n "$KEY" ] || { echo "사용: bash server_setup.sh --domain <도메인> --backup-key <age1…>"; exit 2; }
[[ "$DOMAIN" =~ ^[A-Za-z0-9.-]+$ ]] || { echo "도메인 모양이 이상함: $DOMAIN"; exit 2; }
[[ "$KEY" =~ ^age1[0-9a-z]{58}$ ]] || { echo "age 공개키가 아님 (age1로 시작하는 62글자. AGE-SECRET-KEY…는 비밀키라 넣으면 안 됨)"; exit 2; }

echo "── 1. 패키지·자동 보안 업데이트"
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y -qq unattended-upgrades ufw fail2ban openssl ca-certificates curl cron openssh-server > /dev/null
printf 'APT::Periodic::Update-Package-Lists "1";\nAPT::Periodic::Unattended-Upgrade "1";\n' > /etc/apt/apt.conf.d/20auto-upgrades

echo "── 2. 방화벽"
ufw default deny incoming > /dev/null; ufw default allow outgoing > /dev/null
ufw limit 22/tcp > /dev/null       # 30초에 6번 넘게 두드리면 막음
ufw allow 80/tcp > /dev/null; ufw allow 443/tcp > /dev/null; ufw allow 443/udp > /dev/null
ufw --force enable > /dev/null

echo "── 3. SSH"
keys=$(cat /root/.ssh/authorized_keys /home/*/.ssh/authorized_keys 2>/dev/null | grep -cE '^[^#]*(ssh-|ecdsa-|sk-)' || true)
if [ "$keys" -gt 0 ]; then
  mkdir -p /run/sshd
  # 00-: 먼저 읽은 값이 이김 (클라우드 이미지의 50-cloud-init.conf보다 앞)
  printf 'PasswordAuthentication no\nKbdInteractiveAuthentication no\nPermitRootLogin prohibit-password\nMaxAuthTries 3\nX11Forwarding no\n' > /etc/ssh/sshd_config.d/00-shop.conf
  # 24.04는 접속이 올 때 켜지는 방식(ssh.socket)이라 ssh가 꺼져 있을 수 있음 → 켜져 있을 때만 다시 읽음 (reload는 실패해 여기서 멈췄음)
  if sshd -t; then svc try-reload-or-restart ssh; else rm /etc/ssh/sshd_config.d/00-shop.conf; echo "SSH 설정이 틀려 되돌림"; exit 1; fi
else
  echo "  !! 등록된 SSH 열쇠가 없어 비밀번호 로그인을 그대로 둠 (끄면 못 들어옴). ssh-copy-id로 열쇠를 넣고 다시 돌려 주세요"
fi

echo "── 4. fail2ban"
printf '[sshd]\nenabled = true\nmaxretry = 5\nfindtime = 10m\nbantime = 1h\n' > /etc/fail2ban/jail.d/sshd.local
svc enable --now fail2ban; svc restart fail2ban

echo "── 5. Docker"
mkdir -p /etc/docker
if [ ! -f /etc/docker/daemon.json ]; then
  printf '{\n  "log-driver": "json-file",\n  "log-opts": { "max-size": "20m", "max-file": "5" }\n}\n' > /etc/docker/daemon.json
elif ! grep -q max-size /etc/docker/daemon.json; then
  echo "  !! /etc/docker/daemon.json이 이미 있음: log-opts(max-size 20m, max-file 5)를 직접 넣어 주세요"
fi
if ! command -v docker > /dev/null; then
  # 우분투 저장소의 것 (apt가 서명을 확인하고 자동 보안 업데이트도 받음)
  apt-get install -y -qq docker.io docker-compose-v2 docker-buildx > /dev/null
fi
svc enable --now docker

echo "── 6. .env"
umask 077
[ -f .env ] || cp .env.example .env
put() { { grep -vE "^$1=" .env || true; } > .env.tmp; printf '%s=%s\n' "$1" "$2" >> .env.tmp; mv .env.tmp .env; }
fill() { local v; v=$(env_get "$1"); case "$v" in ""|*여기에*) put "$1" "$2"; echo "  $1 새로 만듦" ;; esac; }   # 이미 있는 값은 안 바꿈 (바꾸면 DB·암호문을 못 읽음)
put DOMAIN "$DOMAIN"
put BACKUP_AGE_RECIPIENT "$KEY"
fill MYSQL_ROOT_PASSWORD "$(openssl rand -hex 24)"
fill MYSQL_PASSWORD "$(openssl rand -hex 24)"
fill SHOP_CRYPTO_KEY "$(openssl rand -base64 32)"
fill PG_WEBHOOK_SECRET "$(openssl rand -hex 24)"
chmod 600 .env

echo "── 7. 예약"
mkdir -p backups; chmod 700 backups
{
  echo "# deploy/server_setup.sh가 만듦"
  echo "PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
  echo "30 3 * * * root bash $HERE/backup.sh >> $HERE/backups/backup.log 2>&1"
  if [ -n "$RESET" ]; then echo "0 4 * * * root bash $HERE/reset.sh >> $HERE/backups/reset.log 2>&1"; fi
} > /etc/cron.d/shop
chmod 644 /etc/cron.d/shop
svc enable --now cron; svc enable --now unattended-upgrades

echo; echo "── 점검"; check
cat <<'MSG'
남은 것 (사람이):
  - .env를 비밀번호 관리자·금고에 복사 (서버를 잃으면 이것이 있어야 백업을 되살림)
  - BACKUP_COPY_CMD: 백업을 다른 곳에도
  - docs/사고_대응.md 1절 연락망
  - docker compose up -d --build → bash tests/api/deploy_smoke.sh https://<도메인> → 내 PC에서 복구 연습
MSG

#!/bin/bash
# 암호화 키(SHOP_CRYPTO_KEY) 교체 (서버에서, 2026-12-23, 보안 기준서 7.3 · docs/사고_대응.md 5절 D)
#   bash rotate_key.sh [못 푸는 값 허용 수(기본 0)]
#   순서: 미리 보기 → 암호화 백업 → 옛 키를 백업 공개키로 잠가 보관 → 앱 멈춤 → 전부 새 키로(한 트랜잭션) → .env 바꿈 → 앱 켬
#   실패하면 DB는 그대로이고 옛 키로 앱을 다시 켬. 중간에 끊겼으면 같은 명령을 한 번 더 (어느 키인지 DB를 보고 이어서 함)
#   키 값은 화면·명령줄에 안 나옴. .env에만 있음
set -euo pipefail
export MSYS_NO_PATHCONV=1
cd "$(dirname "$0")"
ALLOW=${1:-0}
case "$ALLOW" in *[!0-9]*) echo "허용 수는 숫자로"; exit 2 ;; esac
umask 077
get() { grep -E "^$1=" .env | tail -1 | cut -d= -f2- || true; }
write_env() {  # write_env KEY VALUE … : 그 줄들을 지우고 다시 적음 (VALUE가 비면 지우기만). 옆에 다 쓴 뒤 한 번에 바꿔치기
  cp .env .env.tmp
  while [ $# -gt 0 ]; do
    { grep -vE "^$1=" .env.tmp || true; } > .env.tmp2
    if [ -n "$2" ]; then printf '%s=%s\n' "$1" "$2" >> .env.tmp2; fi
    mv .env.tmp2 .env.tmp; shift 2
  done
  mv .env.tmp .env
}
tool() { docker compose run --rm -T --no-deps -e SHOP_CRYPTO_KEY -e SHOP_CRYPTO_KEY_NEW app "$@" < /dev/null; }
wait_app() {
  for _ in $(seq 60); do
    docker compose exec -T web wget -qO- http://app:8080/api/health > /dev/null 2>&1 < /dev/null && return 0
    sleep 2
  done
  return 1
}

[ -n "$(tail -c1 .env)" ] && echo >> .env     # 마지막 줄에 줄바꿈이 없으면 새 줄이 붙어 버림
export SHOP_CRYPTO_KEY SHOP_CRYPTO_KEY_NEW
SHOP_CRYPTO_KEY=$(get SHOP_CRYPTO_KEY); SHOP_CRYPTO_KEY_NEW=$(get SHOP_CRYPTO_KEY_NEW)
[ -n "$SHOP_CRYPTO_KEY" ] || { echo ".env에 SHOP_CRYPTO_KEY가 없음"; exit 2; }
[ -n "$(get BACKUP_AGE_RECIPIENT)" ] || { echo ".env에 BACKUP_AGE_RECIPIENT(백업 공개키)가 없음 → README 7절 먼저"; exit 2; }

echo "── 1) 미리 보기 (앱은 켜진 채)"
rc=0; out=$(tool check-key) || rc=$?
echo "$out"
if [ $rc = 4 ]; then
  echo "DB는 이미 새 키로 바뀌어 있음 (지난번에 .env를 바꾸기 전에 끊김) → .env만 마저 바꿈"
else
  [ $rc = 0 ] || { echo "멈춤 (코드 $rc). 바뀐 것 없음"; exit 1; }
  bad=$(printf '%s\n' "$out" | grep '^합계' | cut -d'|' -f4 | tr -d '\r')
  if [ "$bad" -gt "$ALLOW" ]; then
    echo "지금 키로 못 푸는 값이 $bad개. 원래부터 못 푸는 데모·이관 자료가 맞으면: bash rotate_key.sh $bad"; exit 1
  fi

  echo "── 2) 백업"
  bash ./backup.sh < /dev/null

  echo "── 3) 새 키 만들기 · 옛 키 보관"
  if [ -z "$SHOP_CRYPTO_KEY_NEW" ]; then
    SHOP_CRYPTO_KEY_NEW=$(openssl rand -base64 32)
    write_env SHOP_CRYPTO_KEY_NEW "$SHOP_CRYPTO_KEY_NEW"     # DB보다 먼저 적음: 끊겨도 새 키를 잃지 않게
  fi
  old="oldkey-$(date +%Y%m%d-%H%M%S).age"     # 지금까지의 백업을 되살리면 옛 키가 있어야 읽힘. 백업 비밀키로만 열림
  printf '%s\n' "$SHOP_CRYPTO_KEY" | docker compose --profile ops run --rm -T --no-deps --entrypoint sh backup \
    -c "age -r \"\$BACKUP_AGE_RECIPIENT\" > /backups/$old"
  [ -s "backups/$old" ] || { echo "옛 키 보관 실패. 앱·DB는 그대로"; exit 1; }
  echo "옛 키: backups/$old"

  echo "── 4) 앱 멈추고 전부 새 키로"
  t0=$(date +%s)
  trap 'echo "실패 → 옛 키로 앱을 다시 켬. 원인을 고친 뒤 같은 명령을 다시"; docker compose start app' EXIT
  docker compose stop app
  tool rotate-key "$ALLOW"
  trap - EXIT
fi

echo "── 5) .env 바꾸고 앱 켜기"
new=$SHOP_CRYPTO_KEY_NEW
write_env SHOP_CRYPTO_KEY "$new" SHOP_CRYPTO_KEY_NEW ""
unset SHOP_CRYPTO_KEY SHOP_CRYPTO_KEY_NEW    # 셸 값이 .env보다 앞서므로 지움
docker compose up -d --no-deps app
wait_app || { echo "앱이 2분 안에 안 켜짐: docker compose logs app"; exit 1; }
[ -n "${t0:-}" ] && echo "앱이 멈춰 있던 시간: $(( $(date +%s) - t0 ))초"
export SHOP_CRYPTO_KEY; SHOP_CRYPTO_KEY=$(get SHOP_CRYPTO_KEY); export SHOP_CRYPTO_KEY_NEW=
tool check-key | tail -1
echo "끝. 할 일: ① 금고의 .env 사본을 새 것으로 ② 백업을 한 번 더 (bash backup.sh) ③ 진행 중이던 1원 계좌 인증은 다시 요청해야 함"

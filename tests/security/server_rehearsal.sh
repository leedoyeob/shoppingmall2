#!/bin/bash
# 빈 서버 리허설 (2026-12-23): 서버를 사기 전에, 새 Ubuntu에 명령 하나로 올렸을 때 보안까지 그대로 적용되는지
#   systemd가 도는 빈 Ubuntu 컨테이너 = 새로 산 서버. 그 안에서 server_setup.sh --up → 다른 컨테이너(= 바깥 사람)에서 점검
#   ① 설치~공개  ② 밖에서 본 보안(포트 포함)·주문 흐름  ③ SSH 열쇠만·무차별 접속 차단  ④ 백업·복구 연습  ⑤ 재부팅 뒤에도 그대로
# 사용법: bash tests/security/server_rehearsal.sh [24.04|22.04]     (Docker, 여유 메모리 3GB, 10분쯤. 끝나면 지움. KEEP=1이면 남김)
# 진짜와 다른 점: 인증서가 자체 발급(.internal), 커널은 내 PC 것, 클라우드 회사 방화벽은 없음
set -uo pipefail
cd "$(dirname "$0")/../.."
export MSYS_NO_PATHCONV=1
V=${1:-24.04}; N=shop-rehearsal-${V/./}; IMG=$N-img; D=shop.internal
OK=0; NG=0
# r 이름 종료코드. 이름에 $( )가 있으면 $?가 덮이므로 반드시 먼저 rc=$?로 잡아 둘 것 (처음에 이걸로 실패가 OK로 찍혔음)
r() { if [ "$2" = 0 ]; then OK=$((OK+1)); echo "OK  $1"; else NG=$((NG+1)); echo "NG  $1"; fi; }
in_() { docker exec -i "$N" "$@"; }
cleanup() { if [ -z "${KEEP:-}" ]; then docker rm -fv "$N" "$N-out" > /dev/null 2>&1; docker rmi "$IMG" "$IMG-out" > /dev/null 2>&1; docker network rm "$N" > /dev/null 2>&1; fi; true; }
trap cleanup EXIT
cleanup
echo "== 빈 Ubuntu $V"
for b in "$V $IMG" "24.04 $IMG-out"; do     # 바깥 사람은 늘 24.04 (22.04의 node는 너무 옛것)
docker build -q -t "${b#* }" - > /dev/null <<EOD || exit 1
FROM ubuntu:${b% *}
RUN apt-get update -qq && DEBIAN_FRONTEND=noninteractive apt-get install -y -qq systemd systemd-sysv dbus openssh-server openssh-client sshpass iproute2 curl age nodejs > /dev/null
CMD ["/sbin/init"]
EOD
done
docker network create "$N" > /dev/null
docker run -d --name "$N" --network "$N" --network-alias $D --privileged --cgroupns=private --tmpfs /run --tmpfs /tmp:exec -v /var/lib/docker -v /var/lib/containerd "$IMG" > /dev/null
docker run -d --name "$N-out" --network "$N" "$IMG-out" sleep infinity > /dev/null
in_ mkdir -p /opt/shoppingmall2; docker exec "$N-out" mkdir -p /w
git ls-files -co --exclude-standard -z | tar --null -T - -cf - 2>/dev/null | in_ tar -xf - -C /opt/shoppingmall2 --no-same-owner
tar -cf - tests/security/live_check.mjs tests/api/deploy_smoke.sh | docker exec -i "$N-out" tar -xf - -C /w
out() { docker exec -i "$N-out" "$@"; }
sleep 3
in_ sh -c "echo root:Test-pass-1 | chpasswd; mkdir -p /root/.ssh"
out sh -c "mkdir -p /root/.ssh; ssh-keygen -q -t ed25519 -N '' -f /root/.ssh/id_ed25519; cat /root/.ssh/id_ed25519.pub" | in_ sh -c 'cat > /root/.ssh/authorized_keys'
KEY=$(out sh -c 'age-keygen -o /root/backup-key.txt 2>/dev/null; age-keygen -y /root/backup-key.txt')     # 백업 비밀키는 '내 PC'(바깥)에만

echo "== ① 명령 하나로 설치~공개"; T=$(date +%s)
in_ bash /opt/shoppingmall2/deploy/server_setup.sh --domain $D --backup-key "$KEY" --up > "out/rehearsal-$V-setup.log" 2>&1; rc=$?; r "server_setup.sh --up ($(( $(date +%s) - T ))초)" $rc
[ $rc = 0 ] || { tail -25 "out/rehearsal-$V-setup.log"; echo "── 여기서 멈춤: 설치가 안 돼 나머지는 뜻이 없음"; exit 1; }
grep -E '^NG|!!' "out/rehearsal-$V-setup.log"
inside() {    # 서버 안 점검. 쇼핑몰이 켜져 있어야만 나오는 줄까지 있는지 봄 (꺼져 있으면 그 점검을 건너뛰므로)
  local o; o=$(in_ bash /opt/shoppingmall2/deploy/server_setup.sh --check)
  echo "$o" | grep '^NG' | grep -v BACKUP_COPY_CMD
  [ "$(echo "$o" | grep '^NG' | grep -vc BACKUP_COPY_CMD)" = 0 ] && echo "$o" | grep -q '^OK  웹에서 DB로 바로 못 감'; local rc=$?; r "서버 안 점검$1: $(echo "$o" | grep -c '^OK')개 통과, 남은 것은 백업 복사 위치뿐" $rc
}
inside ""

outside() {   # 바깥에서: 보안 점검 + 주문 흐름
  in_ sh -c 'docker compose -f /opt/shoppingmall2/deploy/docker-compose.yml exec -T web cat /data/caddy/pki/authorities/local/root.crt' | out sh -c 'cat > /w/ca.crt; mkdir -p /w/h; echo insecure > /w/h/.curlrc'
  out sh -c "CURL_HOME=/w/h bash /w/tests/api/deploy_smoke.sh https://$D" > "out/rehearsal-$V-smoke$1.log" 2>&1; rc=$?; r "주문·결제·관리자 흐름$1: $(tail -1 "out/rehearsal-$V-smoke$1.log")" $rc
  out sh -c "NODE_EXTRA_CA_CERTS=/w/ca.crt node /w/tests/security/live_check.mjs https://$D --min-cert-days 0 --md /w/report.md" > "out/rehearsal-$V-live$1.log" 2>&1; rc=$?; r "밖에서 본 보안$1: $(tail -1 "out/rehearsal-$V-live$1.log")" $rc
  grep '^NG' "out/rehearsal-$V-live$1.log" "out/rehearsal-$V-smoke$1.log"
}
echo "== ② 밖에서"; outside ""
echo "== ④ 백업·복구 연습"
in_ bash /opt/shoppingmall2/deploy/backup.sh > "out/rehearsal-$V-backup.log" 2>&1; r "암호화 백업" $?
out cat /root/backup-key.txt | in_ sh -c 'umask 077; cat > /tmp/k'      # 연습 동안만
in_ sh -c 'cd /opt/shoppingmall2/deploy && BACKUP_KEY_FILE=/tmp/k bash restore_drill.sh; rc=$?; rm -f /tmp/k; exit $rc' > "out/rehearsal-$V-drill.log" 2>&1; rc=$?; r "복구 연습: $(grep '결과' "out/rehearsal-$V-drill.log" | tail -1 | cut -c1-90)" $rc
echo "== ⑤ 재부팅"
docker restart "$N" > /dev/null
for i in $(seq 60); do out curl -sk -m 3 https://$D/api/health | grep -q ok && break; sleep 3; done
sleep 60     # 로그인 요청 제한이 풀리게
outside " (재부팅 뒤)"
inside " (재부팅 뒤)"
echo "== ③ SSH (마지막: 바깥 컨테이너가 차단됨)"
SO="-o StrictHostKeyChecking=no -o LogLevel=ERROR -o ConnectTimeout=5"
[ "$(out ssh $SO -o BatchMode=yes root@$D echo in 2>/dev/null)" = in ]; r "열쇠로 들어감" $?
! out sshpass -p Test-pass-1 ssh $SO -o PubkeyAuthentication=no root@$D true 2> /dev/null; r "맞는 비밀번호로도 못 들어감" $?
sleep 32     # 방화벽 횟수 제한(30초에 6번)이 먼저 막지 않게 간격을 둠 → fail2ban만 따로 봄
for i in 1 2 3 4 5 6; do out ssh $SO -o BatchMode=yes "hacker$i@$D" true > /dev/null 2>&1; sleep 7; done
in_ fail2ban-client status sshd | grep -q 'Currently banned:.*[1-9]'; r "무차별 접속 IP를 fail2ban이 막음" $?
sleep 32
! out ssh $SO -o BatchMode=yes root@$D true 2> /dev/null; r "막힌 IP는 맞는 열쇠로도 안 됨" $?
echo "── Ubuntu $V 리허설: 통과 $OK · 실패 $NG"
[ $NG = 0 ]

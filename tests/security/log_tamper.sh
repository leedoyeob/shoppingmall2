#!/bin/bash
# 관리자기록 조작 시험 (2026-12-24): DB 관리자(root)가 되어 규칙(트리거)을 끄고 기록을 직접 고치고 지워 봄 → 봉인 확인이 전부 찾아내는지
#   끝나면 기록·봉인·트리거를 처음 그대로 되돌림. 우리 개발 DB(mysql84)와 local 프로필 서버만 상대로 함
# 사용법: bash tests/security/log_tamper.sh [주소]     DB 이름이 다르면 SQL_DB=…
B=${1:-http://localhost:8081}
cd "$(dirname "$0")/../.."
. tests/api/sql_helper.sh
OK=0; NG=0
want() { if [[ "$3" == *"$2"* ]]; then OK=$((OK+1)); echo "OK  $1 ($2)"; else NG=$((NG+1)); echo "NG  $1: 기대 [$2] 실제 [${3:0:300}]"; fi; }
audit() { curl -s -X POST -b "$J" -c "$J" -H "X-XSRF-TOKEN: $(awk '$6 == "XSRF-TOKEN" { print $7 }' "$J")" "$B/api/dev/jobs/audit"; }
kinds() { grep -o '"kind":"[^"]*"' <<< "$1" | cut -d'"' -f4 | sort | uniq -c | awk '{ printf "%s×%s ", $2, $1 }'; }
rules_off() { SQL "DROP TRIGGER IF EXISTS TRG_AL_GUARD_U; DROP TRIGGER IF EXISTS TRG_AL_GUARD_D; DROP TRIGGER IF EXISTS TRG_ALS_GUARD_U; DROP TRIGGER IF EXISTS TRG_ALS_GUARD_D"; }
rules_on() {
  { echo "SET SESSION sql_mode = CONCAT(@@SESSION.sql_mode, ',PIPES_AS_CONCAT');"; echo "DELIMITER //"
    for t in TRG_AL_GUARD_U TRG_AL_GUARD_D; do sed -n "/^DROP TRIGGER IF EXISTS $t\/\//,/^END\/\//p" sql/mysql/03_auto.sql; done
    for t in TRG_ALS_GUARD_U TRG_ALS_GUARD_D; do sed -n "/^DROP TRIGGER IF EXISTS $t\/\//,/^END\/\//p" sql/mysql/03c_rules.sql; done
  } | docker exec -i ${MYSQL_C:-mysql84} mysql -uroot -proot --default-character-set=utf8mb4 --init-command="SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs" ${SQL_DB:-shop} 2>&1 | grep -v "Using a password"
}
restore() {   # 떠 둔 원본으로 되돌림
  SQL "SET FOREIGN_KEY_CHECKS = 0; REPLACE INTO ADMIN_LOG SELECT * FROM ZZ_TAMPER_LOG; REPLACE INTO ADMIN_LOG_SEAL SELECT * FROM ZZ_TAMPER_SEAL"
}
finish() { restore; rules_on; SQL "DROP TABLE IF EXISTS ZZ_TAMPER_LOG, ZZ_TAMPER_SEAL"; }

J=$(mktemp); curl -s -c "$J" "$B/api/auth/csrf" > /dev/null
R=$(audit)
want "손대기 전: 처음 그대로" '"ok":true' "$R"
[[ "$R" == *'"ok":true'* ]] || { echo "시작부터 어긋나 있어 멈춤"; exit 1; }
want "평소 규칙: 수정은 트리거가 막음" "-20201" "$(SQL "UPDATE ADMIN_LOG SET ACCESS_IP = '1.2.3.4' LIMIT 1")"
LAST=$(SQL "SELECT MAX(SEAL_NO) FROM ADMIN_LOG_SEAL"); MID=$((LAST / 2))
SQL "DROP TABLE IF EXISTS ZZ_TAMPER_LOG, ZZ_TAMPER_SEAL; CREATE TABLE ZZ_TAMPER_SEAL AS SELECT * FROM ADMIN_LOG_SEAL WHERE SEAL_NO IN ($MID, $LAST); CREATE TABLE ZZ_TAMPER_LOG AS SELECT * FROM ADMIN_LOG WHERE ADMIN_LOG_ID IN (SELECT ADMIN_LOG_ID FROM ZZ_TAMPER_SEAL)"
trap finish EXIT
rules_off
LM=$(SQL "SELECT ADMIN_LOG_ID FROM ZZ_TAMPER_SEAL WHERE SEAL_NO = $MID"); LL=$(SQL "SELECT ADMIN_LOG_ID FROM ZZ_TAMPER_SEAL WHERE SEAL_NO = $LAST")

SQL "UPDATE ADMIN_LOG SET ACCESS_IP = '1.2.3.4' WHERE ADMIN_LOG_ID = $LM"
want "① 접속 IP만 바꿈" "기록바뀜×1" "$(kinds "$(audit)")"; restore
SQL "SET FOREIGN_KEY_CHECKS = 0; DELETE FROM ADMIN_LOG WHERE ADMIN_LOG_ID = $LM"
# 봉인만 남은 기록은 되돌리기 전까지 '지워짐'
want "② 기록만 지움" "기록지워짐×1" "$(kinds "$(audit)")"; restore
SQL "DELETE FROM ADMIN_LOG_SEAL WHERE SEAL_NO = $MID; DELETE FROM ADMIN_LOG WHERE ADMIN_LOG_ID = $LM"
want "③ 중간 기록과 봉인을 같이 지움" "봉인지워짐×1" "$(kinds "$(audit)")"; restore
SQL "UPDATE ADMIN_LOG SET ACCESS_IP = '1.2.3.4' WHERE ADMIN_LOG_ID = $LM; UPDATE ADMIN_LOG_SEAL SET SEAL = SHA2(CONCAT(SEAL_NO, PREV_SEAL, '1.2.3.4'), 256) WHERE SEAL_NO = $MID"
want "④ 고치고 봉인도 만들어 끼움 (키를 모름)" "기록바뀜×1" "$(kinds "$(audit)")"; restore
SQL "DELETE FROM ADMIN_LOG_SEAL WHERE SEAL_NO = $LAST; DELETE FROM ADMIN_LOG WHERE ADMIN_LOG_ID = $LL"
want "⑤ 맨 끝을 봉인까지 지움 (DB 밖 지점과 비교)" "끝잘림×1" "$(kinds "$(audit)")"
want "   잘린 뒤에는 새로 잇지 않음 (흔적을 덮지 않게)" "$((LAST - 1))" "$(SQL "SELECT MAX(SEAL_NO) FROM ADMIN_LOG_SEAL")"
trap - EXIT; finish
want "되돌리면 다시 처음 그대로" '"ok":true' "$(audit)"
want "트리거도 되돌림: 수정 막힘" "-20201" "$(SQL "UPDATE ADMIN_LOG SET ACCESS_IP = '1.2.3.4' LIMIT 1")"
want "트리거도 되돌림: 봉인 삭제 막힘" "-20202" "$(SQL "DELETE FROM ADMIN_LOG_SEAL LIMIT 1")"
echo "기록 조작 시험: 통과 $OK, 실패 $NG"
[ $NG = 0 ]

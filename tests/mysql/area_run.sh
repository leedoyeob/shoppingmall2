#!/bin/bash
# 영역별 시험 (영역마다 따로 DB shop_<영역>): 그 영역 표(mmd) + 다른 영역 최소 표 + 규칙 + 샘플 → 잘못된 입력 시험 → 점검 → (link) 결제 사고 시나리오
#   영역 파일은 tests/mysql/area/<영역>/
#     01b_stubs      다른 영역 최소 표          02_constraints  이 영역 제약 (메인 sql/mysql/02_constraints.sql에서 고른 것)
#     03_auto·03b_manual  이 영역 규칙 (트리거·프로시저)   04_views  이 영역 뷰 (통계는 메인 sql/mysql/04_stats_*)
#     00_*  데이터 앞에 넣는 도우미     data_*  샘플 데이터     neg_*  잘못된 입력 시험 (시험마다 되돌림)     checks  점검     scen  시나리오
#   메인 규칙을 바꾸면 영역 파일 03_auto·03b_manual·02_constraints에도 같은 것이 있는지 볼 것 (영역 시험은 그 영역 규칙만 따로 시험)
# 사용법: bash tests/mysql/area_run.sh admin|delivery|stats|link|pay
cd "$(dirname "$0")/../.."
A=$1; C=${C:-mysql84}; DB=shop_$A; D=tests/mysql/area/$A; O=out/area/$A; mkdir -p $O
case $A in
  admin)    MMD="mmd/관리통계.mmd";              DATA="data_admin_sample";                                      CASES="neg_negative" ;;
  delivery) MMD="mmd/관리통계.mmd mmd/배송.mmd"; DATA="data_delivery_codes data_admin_sample data_delivery_sample"; CASES="neg_negative neg_probe" ;;
  stats)    MMD="mmd/관리통계.mmd mmd/배송.mmd"; DATA="data_delivery_codes data_stats_sample";                    CASES="" ;;
  link)     MMD="mmd/주문.mmd mmd/결제.mmd";     DATA="data_link_sample";                                        CASES="neg_link_neg1 neg_link_neg2 neg_link_neg3" ;;
  pay)      # 옛 결제 시험 (원래 결제 단독 스키마용) → 지금 스키마·규칙에 옛 샘플을 맞춰 넣음. 세션 시계를 옛 샘플 시각으로 고정
            MMD="mmd/주문.mmd mmd/결제.mmd";     DATA="data_pay_sample"; CASES="neg_payment_negative @data_probe_setup neg_probe_bank_cancel neg_probe_integrity2"
            CLOCK='2026-11-27 12:00:00'; KNOWN="A3 X22" ;;   # A3·X22: 화면에서 막기로 한 항목이라 실패로 안 셈
  *) echo "영역: admin | delivery | stats | link | pay"; exit 1 ;;
esac
my() { docker exec -i $C mysql -uroot -proot --default-character-set=utf8mb4 --init-command="SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs${CLOCK:+; SET TIMESTAMP = UNIX_TIMESTAMP('$CLOCK')}" --force -N $DB 2>&1 | grep -v "Using a password"; }
data() { my < $D/$1.sql > $O/$1.log; printf "[데이터] %-22s 오류 %s\n" "${1#data_}" "$(grep -c '^ERROR' $O/$1.log)"; grep '^ERROR' $O/$1.log | head -4 | cut -c1-220 | sed 's/^/       /'; }
# 1) 스키마: 표(mmd) → 다른 영역 최소 표 → 공통(시퀀스) → 제약 → 규칙 → 뷰
perl tools/mmd2mysql.pl $MMD > $O/01_tables.sql 2>/dev/null
docker exec $C mysql -uroot -proot -e "DROP DATABASE IF EXISTS $DB; CREATE DATABASE $DB;" 2>/dev/null
: > $O/build.log
for f in $O/01_tables.sql $D/01b_stubs.sql sql/mysql/00_base.sql $D/02_constraints.sql sql/mysql/03_triggers.sql $D/03_auto.sql $D/03b_manual.sql $D/04_views.sql; do
  [ -f $f ] && my < $f | sed "s|^|$(basename $f): |" >> $O/build.log; done
[ $A = stats ] && for f in sql/mysql/04_stats_base.sql sql/mysql/04_stats_auto.sql sql/mysql/04_stats_manual.sql; do my < $f | sed "s|^|$(basename $f): |" >> $O/build.log; done
printf "[스키마] 오류 %s줄 (%s)\n" "$(grep -c ERROR $O/build.log)" "$O/build.log"; grep ERROR $O/build.log | head -8 | cut -c1-220
# 2) 데이터 (00_* 도우미 먼저)
for f in $D/00_*.sql; do [ -f $f ] && my < $f >> $O/build.log; done
for b in $DATA; do data $b; done
[ $A = stats ] && { echo "CALL PR_REFRESH_STATS('시험');" | my > $O/refresh.log; printf "[통계] 새로 고침 오류 %s\n" "$(grep -c ERROR $O/refresh.log)"; }
# 3) 잘못된 입력·실데이터 시험 (@data_* = 이 차례에 데이터를 더 넣음)
for c in $CASES; do
  if [ "${c:0:1}" = @ ]; then data ${c:1}; continue; fi
  my < $D/$c.sql > $O/res_$c.log; n=${c#neg_}.sql
  printf "[시험] %-13s %s개, 다름 %s, 건너뜀 %s\n" $n "$(grep -c '^RES' $O/res_$c.log)" "$(grep -c '|N$' $O/res_$c.log)" "$(grep -c '|-$' $O/res_$c.log)"
  for k in $KNOWN; do grep -q "^RES|$k|.*|N$" $O/res_$c.log && echo "       (알려진 차이 $k: 화면에서 막기로 한 항목이라 실패로 안 셈)"; done
  grep '|N$' $O/res_$c.log | cut -c1-230 | sed 's/^/       /'; grep '^ERROR' $O/res_$c.log | head -3 | cut -c1-200; done
# 4) 점검 쿼리
if [ -f $D/checks.sql ]; then my < $D/checks.sql > $O/checks.log
  printf "[점검] 결과 줄 %s, 오류 %s\n" "$(grep -cE '^[A-Z]+[0-9]*\|' $O/checks.log)" "$(grep -c '^ERROR' $O/checks.log)"; grep '^ERROR' $O/checks.log | head -5 | cut -c1-200; fi
# 5) 결제 사고 시나리오 (차례로, 앞 단계 결과가 남음) — 위 시험들은 매번 되돌려서 샘플 그대로
if [ -f $D/scen.sql ]; then my < $D/scen.sql > $O/scen.log
  IFS='|' read _ tot ok bad <<< "$(grep '^SCEN_SUM' $O/scen.log)"
  printf "[시나리오] payment_scenarios.sql 단계 %s, 예상대로 %s, 다름 %s, 오류 %s\n" "$tot" "$ok" "$bad" "$(grep -c '^ERROR' $O/scen.log)"
  grep '^SCEN|.*|N$' $O/scen.log | cut -c1-230 | sed 's/^/       /'; grep '^ERROR' $O/scen.log | head -3 | cut -c1-200; fi

#!/bin/bash
# 영역별 시험 전부를 MySQL에서 (2026-12-03): 관리자 · 배송 · 통계 · 주문결제 연결 · 옛 결제 시험
#   각 영역은 따로 DB(shop_<영역>)를 새로 만듦. 결과 요약만 보여 주고 자세한 것은 out/area/<영역>/
# 사용법: bash tests/mysql/area_all.sh   (영역 파일: tests/mysql/area/<영역>/)
cd "$(dirname "$0")/../.."
for a in admin delivery stats link pay; do echo "===== $a"; bash tests/mysql/area_run.sh $a 2>&1 | grep -E '^\[(데이터|시험|점검|시나리오|통계)\]|^ +RES|^ +\(알려진|^ +SCEN'
  [ $a = stats ] && echo "[점검] 기대값 맞음 $(grep '^CHK' out/area/stats/checks.log | grep -c '|Y$') / $(grep -c '^CHK' out/area/stats/checks.log)"; done

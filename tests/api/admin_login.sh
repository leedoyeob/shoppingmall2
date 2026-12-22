# 관리자 로그인 (2026-12-17 2차 인증): 비밀번호 → 인증번호. 시험 스크립트가 source 해서 씀 (call 함수가 있어야 함)
# local 프로필은 응답에 지금 인증번호(devCode)를 같이 줌 (shop.admin.otp.expose-code). 처음 로그인이면 인증 앱 등록 단계도 같은 방법
# 2026-12-22: 위험 작업(@StepUp: 환불·적립금·권한·계정·정지)은 6자리를 한 번 더 → 로그인 끝나면 바로 다시 인증까지 해 둠 (10분).
#   다시 인증 없는 세션이 필요하면 NO_STEPUP=1 alogin ...
# 사용법: alogin 쿠키파일 '{"adminId":"admin01","password":"admin1234!"}'  → 마지막 응답(본문+상태)을 출력
alogin() {
  local out code
  out=$(call "$1" POST /api/admin/auth/login "$2")
  code=$(echo "$out" | sed '$d' | grep -o '"devCode":"[0-9]*"' | cut -d'"' -f4)
  [ -z "$code" ] && { echo "$out"; return; }
  out=$(call "$1" POST /api/admin/auth/otp "{\"code\":\"$code\"}")
  echo "$out" | grep -q '"step":"DONE"' && [ -z "$NO_STEPUP" ] && stepup "$1" > /dev/null
  echo "$out"
}
# 위험 작업 전 다시 인증 (로그인한 쿠키파일) → 마지막 응답 출력
stepup() {
  local code
  code=$(call "$1" GET /api/admin/auth/step-up | sed '$d' | grep -o '"devCode":"[0-9]*"' | cut -d'"' -f4)
  call "$1" POST /api/admin/auth/step-up "{\"code\":\"$code\"}"
}

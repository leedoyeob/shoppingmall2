# 관리자 로그인 (2026-12-17 2차 인증): 비밀번호 → 인증번호. 시험 스크립트가 source 해서 씀 (call 함수가 있어야 함)
# local 프로필은 응답에 지금 인증번호(devCode)를 같이 줌 (shop.admin.otp.expose-code). 처음 로그인이면 인증 앱 등록 단계도 같은 방법
# 사용법: alogin 쿠키파일 '{"adminId":"admin01","password":"admin1234!"}'  → 마지막 응답(본문+상태)을 출력
alogin() {
  local out code
  out=$(call "$1" POST /api/admin/auth/login "$2")
  code=$(echo "$out" | sed '$d' | grep -o '"devCode":"[0-9]*"' | cut -d'"' -f4)
  [ -z "$code" ] && { echo "$out"; return; }
  call "$1" POST /api/admin/auth/otp "{\"code\":\"$code\"}"
}

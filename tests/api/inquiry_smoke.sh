#!/bin/bash
# 1:1 문의·상품 Q&A API 시험 (2026-12-09). 백엔드가 local 프로필로 떠 있어야 함 (샘플 관리자 비밀번호 admin1234!)
# 사용법: bash tests/api/inquiry_smoke.sh [주소]
# 회원 둘(A·B), A의 주문 1건(결제 안 함). 관리자 권한(샘플): admin01 주문 조회 / admin02 전부 처리 / admin03 주문 조회
B=${1:-http://localhost:8081}
. "$(dirname "$0")/admin_login.sh"
OK=0; NG=0
SQL() { docker exec ${MYSQL_C:-mysql84} mysql -uroot -proot --default-character-set=utf8mb4 -N shop -e "$1" 2>&1 | grep -v "Using a password"; }
xsrf() { awk '$6 == "XSRF-TOKEN" { print $7 }' "$1" | tail -1; }
call() {  # call 쿠키파일 방법 경로 [본문]
  local j=$1 m=$2 p=$3 d=$4
  if [ -n "$d" ]; then printf '%s' "$d" > "$j.body"
    curl -s -b "$j" -c "$j" -X "$m" -H "Content-Type: application/json; charset=UTF-8" -H "X-XSRF-TOKEN: $(xsrf "$j")" --data-binary "@$j.body" -w '\n%{http_code}' "$B$p"
  else curl -s -b "$j" -c "$j" -X "$m" -H "X-XSRF-TOKEN: $(xsrf "$j")" -w '\n%{http_code}' "$B$p"; fi
}
check() {
  local name=$1 want=$2 grepfor=$3 out=$4
  local code=$(echo "$out" | tail -1) body=$(echo "$out" | sed '$d')
  if [ "$code" = "$want" ] && echo "$body" | grep -q -- "$grepfor"; then OK=$((OK+1)); echo "OK  $name"
  else NG=$((NG+1)); echo "NG  $name  (상태 $code, 기대 $want/$grepfor) ${body:0:400}"; fi
}
nocheck() {  # nocheck 이름 없어야할글 출력 (200이고 글이 없어야 통과)
  local code=$(echo "$3" | tail -1) body=$(echo "$3" | sed '$d')
  if [ "$code" = "200" ] && ! echo "$body" | grep -q -- "$2"; then OK=$((OK+1)); echo "OK  $1"
  else NG=$((NG+1)); echo "NG  $1  (상태 $code, 있으면 안 됨: $2) ${body:0:300}"; fi
}
same() { if [ "$2" = "$3" ]; then OK=$((OK+1)); echo "OK  $1 ($3)"; else NG=$((NG+1)); echo "NG  $1: 기대 [$2] 실제 [$3]"; fi; }
val() { echo "$1" | sed '$d' | grep -o "\"$2\":[^,}]*" | head -1 | cut -d: -f2- | tr -d '"'; }

member() {  # member 쿠키파일 아이디접두 → 가입·로그인
  local j=$1 id="$2$(date +%H%M%S)$RANDOM" phone="010-$(printf %04d $((RANDOM % 10000)))-$(printf %04d $((RANDOM % 10000)))" code terms
  id=${id:0:20}
  call "$j" GET /api/auth/csrf > /dev/null
  code=$(call "$j" POST /api/auth/phone/send '{"phone":"'$phone'"}' | grep -o '"devCode":"[0-9]*"' | grep -o '[0-9]\{6\}')
  call "$j" POST /api/auth/phone/verify '{"phone":"'$phone'","code":"'$code'"}' > /dev/null
  terms=$(curl -s "$B/api/terms/signup" | grep -o '"termsId":[0-9]*' | cut -d: -f2 | paste -sd, -)
  call "$j" POST /api/members '{"loginId":"'$id'","password":"abcd1234","memberName":"문의시험","memberPhone":"'$phone'","agreedTermsIds":['$terms']}' > /dev/null
  call "$j" POST /api/auth/login '{"loginId":"'$id'","password":"abcd1234"}' > /dev/null
  echo "$id"
}
A=$(mktemp); Bm=$(mktemp); N=$(mktemp); J1=$(mktemp); J2=$(mktemp); J3=$(mktemp)
IDA=$(member "$A" qa); IDB=$(member "$Bm" qb)
call "$N" GET /api/auth/csrf > /dev/null
for i in 1 2 3; do eval j=\$J$i; call "$j" GET /api/auth/csrf > /dev/null; alogin "$j" '{"adminId":"admin0'$i'","password":"admin1234!"}' > /dev/null; done

# A의 주문 (결제 안 함)
ITEMS='"items":[{"productId":101,"optionSeq":1,"quantity":1}],"usePoint":0'
S=$(call "$A" POST /api/orders/sheet "{$ITEMS}")
T=$(echo "$S" | sed '$d' | grep -o '"notice":{"termsId":[0-9]*' | grep -o '[0-9]*$')
F=$(echo "$S" | sed '$d' | grep -o '"pricing":{[^}]*' | grep -o '"finalAmount":[0-9]*' | cut -d: -f2)
NO=$(val "$(call "$A" POST /api/orders "{$ITEMS,\"receiver\":{\"name\":\"문의시험\",\"phone\":\"010-7777-9999\",\"zipcode\":\"06236\",\"roadAddress\":\"서울 강남구 테헤란로 1\"},\"agreed\":true,\"termsId\":$T,\"requestKey\":\"qa-$IDA\",\"expectedFinalAmount\":$F}")" orderNo)

# ── 쓰기: 로그인·값 확인
check "로그인 안 하면 못 씀" 401 LOGIN_REQUIRED "$(call "$N" POST /api/inquiries '{"consultType":"상품문의","productId":101,"content":"사이즈가 어떻게 나오나요?"}')"
check "모르는 종류" 400 '문의 종류는' "$(call "$A" POST /api/inquiries '{"consultType":"기타","content":"아무 문의나 해 봅니다."}')"
check "10자 미만" 400 '10자 이상' "$(call "$A" POST /api/inquiries '{"consultType":"상품문의","productId":101,"content":"짧아요"}')"
check "상품문의인데 상품 없음" 400 '어떤 상품' "$(call "$A" POST /api/inquiries '{"consultType":"상품문의","content":"이 상품 재입고 되나요?"}')"
check "취소교환반품인데 주문 없음" 400 '주문을 골라' "$(call "$A" POST /api/inquiries '{"consultType":"취소교환반품","content":"교환하고 싶은데 어떻게 하나요?"}')"
check "남의 주문" 404 '주문을 찾을 수 없' "$(call "$Bm" POST /api/inquiries '{"consultType":"주문","orderNo":"'$NO'","content":"이 주문 언제 오나요? 궁금합니다."}')"
check "없는 상품" 404 '상품을 찾을 수 없' "$(call "$A" POST /api/inquiries '{"consultType":"상품문의","productId":999999,"content":"이 상품 재입고 되나요?"}')"
check "주문에 없는 상품" 400 '그 주문에 담긴 상품이 아닙니다' "$(call "$A" POST /api/inquiries '{"consultType":"배송","orderNo":"'$NO'","productId":105,"content":"이 상품은 언제 보내 주시나요?"}')"
LONG=$(printf '가%.0s' $(seq 1 2001))
check "2000자 넘음" 400 '2,000자까지' "$(call "$A" POST /api/inquiries '{"consultType":"배송","content":"'$LONG'"}')"

# ── 쓰기
R=$(call "$A" POST /api/inquiries '{"consultType":"상품문의","productId":101,"secret":false,"content":"평소 95 입는데 M 사이즈 맞을까요?"}')
check "상품 Q&A 공개글" 201 '"consultStatus":"대기"' "$R"; Q1=$(val "$R" consultId)
R=$(call "$A" POST /api/inquiries '{"consultType":"상품문의","productId":101,"secret":true,"content":"비밀글: 제 키 180에 몸무게 75인데 L 맞나요?"}')
check "상품 Q&A 비밀글" 201 '"secretYn":"Y"' "$R"; Q2=$(val "$R" consultId)
R=$(call "$A" POST /api/inquiries '{"consultType":"주문","orderNo":"'$NO'","productId":101,"secret":false,"content":"주문했는데 받는 곳을 바꾸고 싶어요."}')
check "주문 문의 (상품문의가 아니면 늘 비밀글)" 201 '"secretYn":"Y"' "$R"; Q3=$(val "$R" consultId)
check "주문 문의: 주문번호·들어온곳" 201 "\"orderNo\":\"$NO\"" "$R"
same "DB: 들어온곳 게시판·작성자" "게시판|$IDA" "$(SQL "SELECT CONCAT(CONSULT_CHANNEL, '|', CREATED_BY) FROM CONSULTATION WHERE CONSULT_ID = $Q3")"
check "내 문의 목록 3건" 200 "\"consultId\":$Q3" "$(call "$A" GET /api/mypage/inquiries)"
same "내 문의 목록 수" 3 "$(call "$A" GET /api/mypage/inquiries | sed '$d' | grep -o '"consultId"' | wc -l | tr -d ' ')"
check "남의 목록엔 없음" 200 '^\[\]$' "$(call "$Bm" GET /api/mypage/inquiries)"

# ── 상품 Q&A 목록 (공개)
R=$(call "$N" GET /api/products/101/qna)
check "Q&A: 로그인 없이 공개글 보임" 200 'M 사이즈 맞을까요' "$R"
nocheck "Q&A: 비밀글 내용 안 보임" '180에 몸무게' "$R"
nocheck "Q&A: 주문 문의는 안 나옴" '받는 곳을 바꾸고' "$R"
check "Q&A: 작성자 가림" 200 "\"writer\":\"${IDA:0:2}\*\*\*\"" "$R"
check "Q&A: 본인은 비밀글 보임" 200 '180에 몸무게' "$(call "$A" GET /api/products/101/qna)"
check "Q&A: 본인 표시" 200 "\"consultId\":$Q2,\"writer\":\"[^\"]*\",\"consultStatus\":\"대기\",\"secretYn\":\"Y\",\"mine\":true" "$(call "$A" GET /api/products/101/qna)"
nocheck "Q&A: 다른 회원은 비밀글 못 봄" '180에 몸무게' "$(call "$Bm" GET /api/products/101/qna)"
nocheck "Q&A: 관리자 세션도 상품 화면에선 비밀글 가림" '180에 몸무게' "$(call "$J2" GET /api/products/101/qna)"

# ── 고치기·지우기 (대기만)
check "고치기 (공개 → 비밀)" 200 '"secretYn":"Y"' "$(call "$A" PUT /api/inquiries/$Q1 '{"secret":true,"content":"평소 95 입는데 M 사이즈 맞을까요? (어깨 넓음)"}')"
check "고치기 다시 공개" 200 '"secretYn":"N"' "$(call "$A" PUT /api/inquiries/$Q1 '{"secret":false,"content":"평소 95 입는데 M 사이즈 맞을까요? (어깨 넓음)"}')"
check "남의 문의 고치기" 404 '문의를 찾을 수 없' "$(call "$Bm" PUT /api/inquiries/$Q1 '{"content":"남의 글을 고쳐 봅니다 ㅎㅎ"}')"
check "남의 문의 지우기" 404 '문의를 찾을 수 없' "$(call "$Bm" DELETE /api/inquiries/$Q1)"

# ── 관리자: 권한별 목록
check "로그인 안 한 관리자 API" 401 LOGIN_REQUIRED "$(call "$N" GET /api/admin/inquiries)"
R=$(call "$J1" GET /api/admin/inquiries)
check "admin01(주문 조회): 주문 종류만" 200 '"types":\["주문","배송","취소교환반품"\]' "$R"
nocheck "admin01: 상품문의 안 보임" "\"consultId\":$Q1," "$R"
check "admin01: 주문 문의는 보임" 200 "\"consultId\":$Q3," "$R"
check "admin01: 담당하기 못 함 (조회만)" 403 '조회만 가능' "$(call "$J1" POST /api/admin/inquiries/$Q3/take)"
check "admin01: 상품문의는 없는 것처럼" 404 '문의를 찾을 수 없' "$(call "$J1" POST /api/admin/inquiries/$Q1/take)"
R=$(call "$J2" GET "/api/admin/inquiries?status=%EB%8C%80%EA%B8%B0")
check "admin02: 상품문의 포함 (대기)" 200 "\"consultId\":$Q1," "$R"
check "admin02: 대기 수" 200 '"counts":{"waiting":[1-9]' "$R"
check "admin02: 아이디로 찾기" 200 "\"consultId\":$Q2," "$(call "$J2" GET "/api/admin/inquiries?q=$IDA")"
check "admin02: 관리자는 비밀글도 내용 보임" 200 '180에 몸무게' "$(call "$J2" GET "/api/admin/inquiries?q=$IDA")"

# ── 담당하기 → 고객은 못 고침 → 답변
check "담당하기 → 진행중" 200 '"consultStatus":"진행중","consultChannel":"게시판"' "$(call "$J2" POST /api/admin/inquiries/$Q3/take)"
check "두 번 담당 못 함" 409 INQUIRY_TAKEN "$(call "$J2" POST /api/admin/inquiries/$Q3/take)"
check "진행중이면 고객이 못 고침" 409 INQUIRY_ANSWERED "$(call "$A" PUT /api/inquiries/$Q3 '{"content":"받는 곳 바꿔 주세요 급해요!!"}')"
check "진행중이면 고객이 못 지움" 409 INQUIRY_ANSWERED "$(call "$A" DELETE /api/inquiries/$Q3)"
check "빈 답변" 400 '답변을 써 주세요' "$(call "$J2" PUT /api/admin/inquiries/$Q3/answer '{"answer":" "}')"
R=$(call "$J2" PUT /api/admin/inquiries/$Q3/answer '{"answer":"결제 전이라 주문을 취소하고 다시 주문해 주세요."}')
check "답변 → 완료" 200 '"consultStatus":"완료"' "$R"
check "답변 관리자 이름" 200 '"adminId":"admin02"' "$R"
E1=$(SQL "SELECT ENDED_AT FROM CONSULTATION WHERE CONSULT_ID = $Q3")
sleep 1
check "답변 고치기" 200 '다시 주문해 주세요. 감사합니다' "$(call "$J2" PUT /api/admin/inquiries/$Q3/answer '{"answer":"결제 전이라 주문을 취소하고 다시 주문해 주세요. 감사합니다."}')"
same "고쳐도 완료일시 그대로" "$E1" "$(SQL "SELECT ENDED_AT FROM CONSULTATION WHERE CONSULT_ID = $Q3")"
check "고객: 내 목록에 답변" 200 '다시 주문해 주세요. 감사합니다' "$(call "$A" GET /api/mypage/inquiries)"
check "대기에서 바로 답변 (상품 Q&A)" 200 '"consultStatus":"완료"' "$(call "$J2" PUT /api/admin/inquiries/$Q1/answer '{"answer":"M 사이즈 추천드려요. 어깨가 넓으시면 L도 괜찮습니다."}')"
check "Q&A 공개 답변 보임" 200 'M 사이즈 추천드려요' "$(call "$N" GET /api/products/101/qna)"
check "답변 뒤 고객 고치기 막음" 409 INQUIRY_ANSWERED "$(call "$A" PUT /api/inquiries/$Q1 '{"content":"평소 95 입는데 L도 괜찮나요?"}')"
check "완료 필터" 200 "\"consultId\":$Q1," "$(call "$J2" GET "/api/admin/inquiries?status=%EC%99%84%EB%A3%8C&type=%EC%83%81%ED%92%88%EB%AC%B8%EC%9D%98")"

R=$(call "$J2" GET "/api/admin/inquiries?status=%EB%8B%B5%EB%B3%80%EC%A0%84&q=$IDA")
check "답변전 필터: 대기 남음" 200 "\"consultId\":$Q2," "$R"
nocheck "답변전 필터: 완료 빠짐" "\"consultId\":$Q3," "$R"

# ── 지우기 (대기)
check "대기 문의 지우기" 204 '' "$(call "$A" DELETE /api/inquiries/$Q2)"
same "지운 문의 행 없음" 0 "$(SQL "SELECT COUNT(*) FROM CONSULTATION WHERE CONSULT_ID = $Q2")"
check "지운 문의 다시 지우기" 404 '문의를 찾을 수 없' "$(call "$A" DELETE /api/inquiries/$Q2)"

# ── 관리자기록
same "담당하기 기록" 1 "$(SQL "SELECT COUNT(*) FROM ADMIN_LOG WHERE ADMIN_ID = 'admin02' AND LOG_TYPE = '수정' AND MENU = '주문' AND TARGET_TYPE = '문의' AND TARGET_KEY = '$Q3:진행중'")"
same "답변·답변수정 기록" 2 "$(SQL "SELECT COUNT(*) FROM ADMIN_LOG WHERE ADMIN_ID = 'admin02' AND MENU = '주문' AND TARGET_TYPE = '문의' AND TARGET_KEY IN ('$Q3:답변', '$Q3:답변수정')")"
same "상품 Q&A 답변 기록은 메뉴 상품" 1 "$(SQL "SELECT COUNT(*) FROM ADMIN_LOG WHERE ADMIN_ID = 'admin02' AND MENU = '상품' AND TARGET_KEY = '$Q1:답변'")"

echo "통과 $OK / 실패 $NG"
for f in $A $Bm $N $J1 $J2 $J3; do rm -f "$f" "$f.body"; done
[ $NG -eq 0 ]

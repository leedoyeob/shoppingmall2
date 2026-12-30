#!/bin/bash
# 가상계좌·무통장입금 · PG 웹훅 · 환불 계좌 1원 인증 · 계좌 환불 API 시험 (2026-12-16). 백엔드가 local 프로필로 떠 있어야 함
# 사용법: bash tests/api/deposit_smoke.sh [주소]   (기본 http://localhost:8081)
# 결제가 되면 샘플 재고가 1개씩 줄었다가 취소로 돌아옴. 웹훅 서명 비밀값 = application.yml shop.pg.webhook-secret 기본값
B=${1:-http://localhost:8081}
. "$(dirname "$0")/admin_login.sh"
SECRET=${PG_WEBHOOK_SECRET:-local-dev-webhook-secret}
A=$(mktemp); J2=$(mktemp); J3=$(mktemp); OK=0; NG=0
. "$(dirname "$0")/sql_helper.sh"   # SQL "…" (출력 잃어버림 다시 조회)

xsrf() { awk '$6 == "XSRF-TOKEN" { print $7 }' "$1" | tail -1; }
call() {  # call 쿠키파일 방법 경로 [본문]
  local j=$1 m=$2 p=$3 d=$4
  if [ -n "$d" ]; then printf '%s' "$d" > "$j.body"
    curl -s -b "$j" -c "$j" -X "$m" -H "Content-Type: application/json; charset=UTF-8" -H "X-XSRF-TOKEN: $(xsrf "$j")" --data-binary "@$j.body" -w '\n%{http_code}' "$B$p"
  else curl -s -b "$j" -c "$j" -X "$m" -H "X-XSRF-TOKEN: $(xsrf "$j")" -w '\n%{http_code}' "$B$p"; fi
}
hook() {  # hook 본문 서명 → PG 웹훅 (로그인·CSRF 없음)
  printf '%s' "$1" > "$A.hook"
  curl -s -X POST -H "Content-Type: application/json" -H "X-PG-Signature: $2" --data-binary "@$A.hook" -w '\n%{http_code}' "$B/api/pg/webhook"
}
sign() { printf '%s' "$1" | openssl dgst -sha256 -hmac "$SECRET" | awk '{print $NF}'; }
check() {
  local name=$1 want=$2 grepfor=$3 out=$4
  local code=$(echo "$out" | tail -1) body=$(echo "$out" | sed '$d')
  if [ "$code" = "$want" ] && echo "$body" | grep -q -- "$grepfor"; then OK=$((OK+1)); echo "OK  $name"
  else NG=$((NG+1)); echo "NG  $name  (상태 $code, 기대 $want/$grepfor) ${body:0:400}"; fi
}
same() {  # same 이름 기대값 실제값
  if [ "$2" = "$3" ]; then OK=$((OK+1)); echo "OK  $1 ($3)"; else NG=$((NG+1)); echo "NG  $1: 기대 [$2] 실제 [$3]"; fi
}
val() { echo "$1" | sed '$d' | grep -o "\"$2\":[^,}]*" | head -1 | cut -d: -f2- | tr -d '"'; }
ADDR='"receiver":{"name":"입금시험","phone":"010-7777-8888","zipcode":"06236","roadAddress":"서울 강남구 테헤란로 1"}'
order() {  # order 요청키 본문(items 등) → 주문번호 (결제 전)
  local s t f
  s=$(call "$A" POST /api/orders/sheet "{$2}")
  t=$(echo "$s" | sed '$d' | grep -o '"notice":{"termsId":[0-9]*' | grep -o '[0-9]*$')
  f=$(echo "$s" | sed '$d' | grep -o '"pricing":{[^}]*' | grep -o '"finalAmount":[0-9]*' | cut -d: -f2)
  val "$(call "$A" POST /api/orders "{$2,$ADDR,\"usePoint\":0,\"agreed\":true,\"termsId\":$t,\"requestKey\":\"dp-$ID-$1\",\"expectedFinalAmount\":$f}")" orderNo
}
stock() { SQL "SELECT STOCK_QTY FROM PRODUCT_OPTION WHERE PRODUCT_ID = $1 AND OPTION_SEQ = 1"; }
st() { SQL "SELECT CONCAT(O.ORDER_STATUS, '/', P.PAY_STATUS) FROM ORDERS O JOIN PAYMENT P ON P.ORDER_NO = O.ORDER_NO WHERE O.ORDER_NO = '$1'"; }
lastcancel() { SQL "SELECT CONCAT(C.CANCEL_METHOD, '/', C.CANCEL_STATUS) FROM PAYMENT_CANCEL C JOIN PAYMENT_DETAIL D ON D.PAYMENT_DETAIL_ID = C.PAYMENT_DETAIL_ID JOIN PAYMENT P ON P.PAYMENT_ID = D.PAYMENT_ID WHERE P.ORDER_NO = '$1' ORDER BY C.PAYMENT_CANCEL_ID DESC LIMIT 1"; }
devcode() { echo "$1" | grep -o '"devCode":"[0-9]*"' | grep -o '[0-9]\{4\}'; }

# 회원 (주문자 이름 = 입금시험 → 환불 계좌 예금주도 입금시험이어야 함)
call "$A" GET /api/auth/csrf > /dev/null
ID="d$(date +%H%M%S)$RANDOM"; ID=${ID:0:20}; PHONE="010-$(printf %04d $((RANDOM % 10000)))-$(printf %04d $((RANDOM % 10000)))"
CODE=$(call "$A" POST /api/auth/phone/send '{"phone":"'$PHONE'"}' | grep -o '"devCode":"[0-9]*"' | grep -o '[0-9]\{6\}')
call "$A" POST /api/auth/phone/verify '{"phone":"'$PHONE'","code":"'$CODE'"}' > /dev/null
TERMS=$(curl -s "$B/api/terms/signup" | grep -o '"termsId":[0-9]*' | cut -d: -f2 | paste -sd, -)
call "$A" POST /api/members '{"loginId":"'$ID'","password":"shop-test-77","memberName":"입금시험","memberPhone":"'$PHONE'","memberEmail":"'$ID'@example.com","agreedTermsIds":['$TERMS']}' > /dev/null
check "로그인" 200 gradeName "$(call "$A" POST /api/auth/login '{"loginId":"'$ID'","password":"shop-test-77"}')"
check "은행 목록·무통장 계좌" 200 '"shopAccount":{"bankAccountId"' "$(call "$A" GET /api/orders/banks)"

echo "── 가상계좌"
S101=$(stock 101)
NO=$(order va '"items":[{"productId":101,"optionSeq":1,"quantity":1}]')
check "은행 안 고르면 막음" 400 '은행' "$(call "$A" POST /api/orders/$NO/pay/deposit '{"method":"가상계좌","depositorName":"입금시험","idempotencyKey":"'$ID'-v0"}')"
check "입금자 이름 없으면 막음" 400 '입금자' "$(call "$A" POST /api/orders/$NO/pay/deposit '{"method":"가상계좌","bankCode":"004","idempotencyKey":"'$ID'-v0"}')"
V=$(call "$A" POST /api/orders/$NO/pay/deposit '{"method":"가상계좌","bankCode":"004","depositorName":"입금시험","receiptType":"소득공제","receiptNo":"010-1234-5678","idempotencyKey":"'$ID'-v1"}')
check "가상계좌 발급" 200 '"bankName":"국민은행","accountNo":"79' "$V"
VACC=$(val "$V" accountNo)
check "같은 요청 다시 → 같은 계좌" 200 "\"accountNo\":\"$VACC\"" "$(call "$A" POST /api/orders/$NO/pay/deposit '{"method":"가상계좌","bankCode":"004","depositorName":"입금시험","idempotencyKey":"'$ID'-v1"}')"
check "입금 대기 중 새 계좌 막음" 409 PAY_WAITING "$(call "$A" POST /api/orders/$NO/pay/deposit '{"method":"무통장입금","depositorName":"입금시험","idempotencyKey":"'$ID'-v2"}')"
check "입금 대기 중 카드 결제 막음" 409 PAY_WAITING "$(call "$A" POST /api/orders/$NO/pay '{"cardCompanyCode":"C01","installmentMonths":0,"idempotencyKey":"'$ID'-v3","simulateDecline":false}')"
check "주문 상세에 입금할 곳" 200 "\"deposit\":{\"payMethod\":\"가상계좌\",\"bankName\":\"국민은행\",\"accountNo\":\"$VACC\"" "$(call "$A" GET /api/orders/$NO)"
same "현금영수증 정보" "현금영수증소득공제/01012345678" "$(SQL "SELECT CONCAT(RECEIPT_TYPE, '/', RECEIPT_ID_NO) FROM PAYMENT WHERE ORDER_NO = '$NO'")"
same "입금 전: 주문접수·미결제, 재고 그대로" "주문접수/미결제 $S101" "$(st $NO) $(stock 101)"

TID=$(SQL "SELECT D.PG_TID FROM PAYMENT_DETAIL D JOIN PAYMENT P ON P.PAYMENT_ID = D.PAYMENT_ID WHERE P.ORDER_NO = '$NO' AND D.APPROVAL_STATUS = '승인대기'")
AMT=$(SQL "SELECT FINAL_AMOUNT FROM ORDERS WHERE ORDER_NO = '$NO'")
BAD='{"eventId":"EVT-'$ID'-bad","type":"VBANK_DEPOSIT","pgTid":"'$TID'","amount":'$AMT'}'
check "웹훅 서명 틀림 → 401" 401 BAD_SIGNATURE "$(hook "$BAD" deadbeef)"
same "서명 틀린 알림은 '무시'로 남고 결제 그대로" "무시/N 주문접수/미결제" "$(SQL "SELECT CONCAT(PROCESS_STATUS, '/', SIGNATURE_VALID_YN) FROM PG_WEBHOOK_EVENT WHERE EVENT_ID = 'EVT-$ID-bad'") $(st $NO)"
LOW='{"eventId":"EVT-'$ID'-low","type":"VBANK_DEPOSIT","pgTid":"'$TID'","amount":1000}'
check "덜 입금 → 실패로 남김 (200)" 200 '"result":"FAILED"' "$(hook "$LOW" "$(sign "$LOW")")"
same "덜 입금: 결제 그대로" "주문접수/미결제" "$(st $NO)"
check "가짜 PG 입금 → 결제완료" 200 '"result":"PROCESSED"' "$(call "$A" POST /api/orders/$NO/pay/fake-deposit)"
same "입금 뒤: 상품준비중·결제완료, 재고 -1" "상품준비중/결제완료 $((S101 - 1))" "$(st $NO) $(stock 101)"
same "결제상세: 승인·실제입금액" "승인/$AMT" "$(SQL "SELECT CONCAT(D.APPROVAL_STATUS, '/', D.DEPOSITED_AMOUNT) FROM PAYMENT_DETAIL D WHERE D.PG_TID = '$TID'")"
GOOD=$(SQL "SELECT PAYLOAD FROM PG_WEBHOOK_EVENT W JOIN PAYMENT_DETAIL D ON D.PAYMENT_DETAIL_ID = W.PAYMENT_DETAIL_ID WHERE D.PG_TID = '$TID' AND W.PROCESS_STATUS = '처리완료'")
check "같은 알림 다시 → 한 번만" 200 '"result":"DUPLICATE"' "$(hook "$GOOD" "$(sign "$GOOD")")"

echo "── 가상계좌 환불 (1원 인증)"
check "발송 전 전체 취소 → 환불 계좌 안내" 200 '환불받을 계좌\|돌려받을 계좌' "$(call "$A" POST /api/orders/$NO/cancel-request '{"lines":[{"orderCode":1,"qty":1}]}')"
same "결제취소: PG취소 '요청'으로 기다림" "PG취소/요청" "$(lastcancel $NO)"
check "주문 상세: 환불 계좌 필요" 200 '"needAccount":true' "$(call "$A" GET /api/orders/$NO)"
check "없는 계좌(0000) → 실패" 409 ACCOUNT_NOT_FOUND "$(call "$A" POST /api/orders/$NO/refund-account '{"bankCode":"020","accountNo":"1002-333-440000","holderName":"입금시험"}')"
same "실패 기록 남음" "실패" "$(SQL "SELECT VERIFY_STATUS FROM ACCOUNT_VERIFICATION WHERE ORDER_NO = '$NO' ORDER BY ACCOUNT_VERIFY_ID DESC LIMIT 1")"
check "계좌번호 형식" 400 '숫자 10~16' "$(call "$A" POST /api/orders/$NO/refund-account '{"bankCode":"020","accountNo":"12-34","holderName":"입금시험"}')"
R=$(call "$A" POST /api/orders/$NO/refund-account '{"bankCode":"020","accountNo":"1002-333-449999","holderName":"입금시험"}')
check "남의 계좌(9999)도 1원은 보냄" 200 '"maskedAccountNo":"\*\{9\}9999"' "$R"
check "코드 맞아도 예금주 다르면 막음" 409 '김타인' "$(call "$A" POST /api/orders/$NO/refund-account/verify '{"code":"'$(devcode "$R")'"}')"
same "예금주 불일치로 인증완료 기록" "인증완료/불일치" "$(SQL "SELECT CONCAT(VERIFY_STATUS, '/', HOLDER_MATCH_RESULT) FROM ACCOUNT_VERIFICATION WHERE ORDER_NO = '$NO' ORDER BY ACCOUNT_VERIFY_ID DESC LIMIT 1")"
R=$(call "$A" POST /api/orders/$NO/refund-account '{"bankCode":"020","accountNo":"1002-333-441234","holderName":"입금시험"}')
check "본인 계좌 1원 보내기" 200 '"bankName":"우리은행"' "$R"
check "주문 상세: 확인 중인 계좌" 200 '"verifying":{"bankName":"우리은행"' "$(call "$A" GET /api/orders/$NO)"
check "코드 틀림 (1/5)" 409 '(1/5)' "$(call "$A" POST /api/orders/$NO/refund-account/verify '{"code":"xxxx"}')"
check "코드 맞음 → 가상계좌 환불 완료" 200 '"refunded":true' "$(call "$A" POST /api/orders/$NO/refund-account/verify '{"code":"'$(devcode "$R")'"}')"
same "결제취소 완료·결제취소 상태·재고 원래대로" "PG취소/완료 주문취소/결제취소 $S101" "$(lastcancel $NO) $(st $NO) $(stock 101)"
same "환불계좌 1행 (본인확인완료)" "본인/본인확인완료/입금시험" "$(SQL "SELECT CONCAT(R.RECIPIENT_TYPE, '/', R.CONFIRM_STATUS, '/', R.HOLDER_NAME) FROM REFUND_ACCOUNT R JOIN PAYMENT_CANCEL C ON C.PAYMENT_CANCEL_ID = R.PAYMENT_CANCEL_ID JOIN PAYMENT_DETAIL D ON D.PAYMENT_DETAIL_ID = C.PAYMENT_DETAIL_ID WHERE D.PG_TID = '$TID'")"
same "계좌번호는 암호문으로" "enc:v2:" "$(SQL "SELECT LEFT(ACCOUNT_NO_ENC, 7) FROM ACCOUNT_VERIFICATION WHERE ORDER_NO = '$NO' ORDER BY ACCOUNT_VERIFY_ID DESC LIMIT 1")"
same "인증 이력: 요청·송금완료·코드입력(실패)·인증성공" "요청,송금완료,코드입력,인증성공" "$(SQL "SELECT GROUP_CONCAT(H.EVENT_TYPE ORDER BY H.ACCOUNT_VERIFY_HISTORY_ID) FROM ACCOUNT_VERIFY_HISTORY H WHERE H.ACCOUNT_VERIFY_ID = (SELECT MAX(ACCOUNT_VERIFY_ID) FROM ACCOUNT_VERIFICATION WHERE ORDER_NO = '$NO')")"
check "끝난 뒤 다시 등록 → 할 일 없음" 409 REFUND_NONE "$(call "$A" POST /api/orders/$NO/refund-account '{"bankCode":"020","accountNo":"1002-333-441234","holderName":"입금시험"}')"

echo "── 무통장입금"
call "$J2" GET /api/auth/csrf > /dev/null; call "$J3" GET /api/auth/csrf > /dev/null
alogin "$J2" '{"adminId":"admin02","password":"admin1234!"}' > /dev/null
alogin "$J3" '{"adminId":"admin03","password":"admin1234!"}' > /dev/null
S103=$(stock 103)
NB=$(order bank '"items":[{"productId":103,"optionSeq":1,"quantity":1}]')
check "무통장 계좌 안내" 200 '"payMethod":"무통장입금","bankName":"신한은행","accountNo":"110123456789"' "$(call "$A" POST /api/orders/$NB/pay/deposit '{"method":"무통장입금","depositorName":"입금시험","idempotencyKey":"'$ID'-b1"}')"
check "결제수단 바꾸기" 204 '' "$(call "$A" POST /api/orders/$NB/pay/change-method)"
check "바꾼 뒤 다시 바꾸기 → 대기 없음" 409 PAY_NOT_WAITING "$(call "$A" POST /api/orders/$NB/pay/change-method)"
check "다시 무통장" 200 '"payMethod":"무통장입금"' "$(call "$A" POST /api/orders/$NB/pay/deposit '{"method":"무통장입금","depositorName":"입금시험","idempotencyKey":"'$ID'-b2"}')"
check "입금 확인: 권한 없는 관리자(admin03)" 403 '' "$(call "$J3" POST /api/admin/payments/deposits/$NB/confirm '{"amount":1,"depositorName":"입금시험"}')"
check "관리자 입금 대기 목록" 200 "\"orderNo\":\"$NB\"" "$(call "$J2" GET /api/admin/payments/deposits)"
BAMT=$(SQL "SELECT FINAL_AMOUNT FROM ORDERS WHERE ORDER_NO = '$NB'")
check "덜 들어온 입금 → 막음" 409 DEPOSIT_SHORT "$(call "$J2" POST /api/admin/payments/deposits/$NB/confirm '{"amount":1000,"depositorName":"입금시험"}')"
check "입금 확인" 204 '' "$(call "$J2" POST /api/admin/payments/deposits/$NB/confirm '{"amount":'$BAMT',"depositorName":"입금시험"}')"
same "입금 확인 뒤: 상품준비중·결제완료, 재고 -1" "상품준비중/결제완료 $((S103 - 1))" "$(st $NB) $(stock 103)"
same "은행입금 1행 매칭완료·확인 관리자" "매칭완료/admin02" "$(SQL "SELECT CONCAT(B.MATCH_STATUS, '/', D.DEPOSIT_CONFIRMED_BY) FROM BANK_DEPOSIT B JOIN PAYMENT_DETAIL D ON D.PAYMENT_DETAIL_ID = B.PAYMENT_DETAIL_ID JOIN PAYMENT P ON P.PAYMENT_ID = D.PAYMENT_ID WHERE P.ORDER_NO = '$NB'")"
check "확인한 주문은 목록에서 빠짐" 200 '' "$(call "$J2" GET /api/admin/payments/deposits)"
same "목록에 없음" "0" "$(call "$J2" GET /api/admin/payments/deposits | grep -c "\"orderNo\":\"$NB\"")"

echo "── 결제 금액보다 많이 입금"
OV=$(order ov '"items":[{"productId":105,"optionSeq":1,"quantity":1}]')
call "$A" POST /api/orders/$OV/pay/deposit '{"method":"가상계좌","bankCode":"004","depositorName":"입금시험","idempotencyKey":"'$ID'-ov1"}' > /dev/null
OTID=$(SQL "SELECT D.PG_TID FROM PAYMENT_DETAIL D JOIN PAYMENT P ON P.PAYMENT_ID = D.PAYMENT_ID WHERE P.ORDER_NO = '$OV' AND D.APPROVAL_STATUS = '승인대기'")
OAMT=$(SQL "SELECT FINAL_AMOUNT FROM ORDERS WHERE ORDER_NO = '$OV'")
OVER='{"eventId":"EVT-'$ID'-over","type":"VBANK_DEPOSIT","pgTid":"'$OTID'","amount":'$((OAMT + 1000))'}'
check "더 입금 → 결제완료하지 않음" 200 '"result":"FAILED"' "$(hook "$OVER" "$(sign "$OVER")")"
same "  주문·결제 그대로" "주문접수/미결제" "$(st $OV)"
hook "$OVER" "$(sign "$OVER")" > /dev/null
same "  문의 자동 접수 (같은 알림이 또 와도 1건)" "1/주문/대기/1" "$(SQL "SELECT CONCAT_WS('/', COUNT(*), MAX(CONSULT_TYPE), MAX(CONSULT_STATUS), SUM(INQUIRY_CONTENT LIKE '%차액 1,000원%')) FROM CONSULTATION WHERE ORDER_NO = '$OV'")"
check "  관리자 문의 목록에 보임" 200 '자동 접수' "$(call "$J2" GET "/api/admin/inquiries?q=$OV")"
check "  고객 화면: 확인 중" 200 '"overpaid":true' "$(call "$A" GET /api/orders/$OV)"
check "  결제수단을 바꿔 또 내지 못함" 409 DEPOSIT_OVER "$(call "$A" POST /api/orders/$OV/pay/change-method)"
check "  주문 취소도 확인 뒤에" 409 DEPOSIT_OVER "$(call "$A" POST /api/orders/$OV/cancel)"

echo "── 무통장 환불 (계좌로 송금)"
check "발송 전 취소" 200 '돌려받을 계좌' "$(call "$A" POST /api/orders/$NB/cancel-request '{"lines":[{"orderCode":1,"qty":1}]}')"
same "결제취소: 계좌환불 '요청'" "계좌환불/요청" "$(lastcancel $NB)"
CID=$(SQL "SELECT C.PAYMENT_CANCEL_ID FROM PAYMENT_CANCEL C JOIN PAYMENT_DETAIL D ON D.PAYMENT_DETAIL_ID = C.PAYMENT_DETAIL_ID JOIN PAYMENT P ON P.PAYMENT_ID = D.PAYMENT_ID WHERE P.ORDER_NO = '$NB' ORDER BY C.PAYMENT_CANCEL_ID DESC LIMIT 1")
check "계좌 받기 전 송금 완료 → 막음" 409 TRANSFER_NO_ACCOUNT "$(call "$J2" POST /api/admin/payments/refund-transfers/$CID/done '{"transferNo":"TR-'$ID'"}')"
R=$(call "$A" POST /api/orders/$NB/refund-account '{"bankCode":"004","accountNo":"123456789012","holderName":"입금시험"}')
check "무통장: 코드 맞음 → 계좌 확인 (송금은 관리자)" 200 '"refunded":false' "$(call "$A" POST /api/orders/$NB/refund-account/verify '{"code":"'$(devcode "$R")'"}')"
same "아직 요청 (송금 전)" "계좌환불/요청" "$(lastcancel $NB)"
check "관리자 계좌 환불 목록: 전체 계좌번호" 200 '"accountReady":true,"bankName":"국민은행","accountNo":"123456789012"' "$(call "$J2" GET /api/admin/payments/refund-transfers)"
check "목록: 고객이 만든 환불 · 내가 만든 것 아님" 200 '"madeBy":"고객 신청","madeByMe":false' "$(call "$J2" GET /api/admin/payments/refund-transfers)"
# DB를 고칠 수 있는 공격자가 다른 환불의 계좌 암호문을 이 환불에 복사 (키 교체용 문으로 트리거도 피함, 2026-12-24 암호문을 행에 묶음)
ENC0=$(SQL "SELECT ACCOUNT_NO_ENC FROM REFUND_ACCOUNT WHERE PAYMENT_CANCEL_ID = $CID")
ENC1=$(SQL "SELECT ACCOUNT_NO_ENC FROM REFUND_ACCOUNT WHERE PAYMENT_CANCEL_ID <> $CID AND ACCOUNT_NO_ENC LIKE 'enc:v2:%' ORDER BY REFUND_ACCOUNT_ID DESC LIMIT 1")
SQL "SET @key_rotation = 1; UPDATE REFUND_ACCOUNT SET ACCOUNT_NO_ENC = '$ENC1' WHERE PAYMENT_CANCEL_ID = $CID"
same "바꿔치기는 됐음 (시험 전제)" "$ENC1" "$(SQL "SELECT ACCOUNT_NO_ENC FROM REFUND_ACCOUNT WHERE PAYMENT_CANCEL_ID = $CID")"
check "계좌 바꿔치기: 목록에 남의 계좌가 안 보이고 경고" 200 '"accountNo":"(확인 불가 · 보내지 마세요)"' "$(call "$J2" GET /api/admin/payments/refund-transfers)"
check "계좌 바꿔치기: 송금 완료 → 막음" 409 TRANSFER_ACCOUNT_BROKEN "$(call "$J2" POST /api/admin/payments/refund-transfers/$CID/done '{"transferNo":"TR-'$ID'-swap"}')"
SQL "SET @key_rotation = 1; UPDATE REFUND_ACCOUNT SET ACCOUNT_NO_ENC = '$ENC0' WHERE PAYMENT_CANCEL_ID = $CID"
# 요청·승인 분리 (12-21): 관리자가 만든 환불이라고 치고(반품 완료 때처럼 만든 사람 = admin02) 같은 관리자가 송금 완료 → DB가 막음
MADE=$(SQL "SELECT CREATED_BY FROM PAYMENT_CANCEL WHERE PAYMENT_CANCEL_ID = $CID")
same "만든 사람을 바꿔 규칙을 피할 수 없음 (-20035)" "1" "$(SQL "UPDATE PAYMENT_CANCEL SET CREATED_BY = 'admin01' WHERE PAYMENT_CANCEL_ID = $CID" | grep -c -- '-20035')"
#   시험 준비만 이관 모드(@load_mode)로 바꿈 (이관 때만 쓰는 길, 앱은 쓰지 않음)
SQL "SET @load_mode = 1; UPDATE PAYMENT_CANCEL SET CREATED_BY = 'admin02' WHERE PAYMENT_CANCEL_ID = $CID" > /dev/null
check "목록: 내가 만든 환불로 보임" 200 '"madeBy":"admin02","madeByMe":true' "$(call "$J2" GET /api/admin/payments/refund-transfers)"
check "만든 관리자가 직접 송금 완료 → 막음 (요청·승인 분리)" 409 '"code":"-20611".*다른 관리자가 승인' "$(call "$J2" POST /api/admin/payments/refund-transfers/$CID/done '{"transferNo":"TR-'$ID'-self"}')"
same "막힌 뒤 그대로 요청" "계좌환불/요청" "$(lastcancel $NB)"
SQL "SET @load_mode = 1; UPDATE PAYMENT_CANCEL SET CREATED_BY = '$MADE' WHERE PAYMENT_CANCEL_ID = $CID" > /dev/null
check "송금번호 넣고 완료" 204 '' "$(call "$J2" POST /api/admin/payments/refund-transfers/$CID/done '{"transferNo":"TR-'$ID'"}')"
same "결제취소 완료·송금번호·승인 관리자" "완료/TR-$ID/admin02 주문취소/결제취소 $S103" "$(SQL "SELECT CONCAT(CANCEL_STATUS, '/', REFUND_TRANSFER_NO, '/', REFUND_APPROVED_BY) FROM PAYMENT_CANCEL WHERE PAYMENT_CANCEL_ID = $CID") $(st $NB) $(stock 103)"
check "두 번 완료 → 막음" 409 TRANSFER_STATE "$(call "$J2" POST /api/admin/payments/refund-transfers/$CID/done '{"transferNo":"TR-'$ID'-2"}')"

echo "── 결제 전 취소·웹훅 목록"
NC=$(order vc '"items":[{"productId":101,"optionSeq":1,"quantity":1}]')
call "$A" POST /api/orders/$NC/pay/deposit '{"method":"가상계좌","bankCode":"088","depositorName":"입금시험","idempotencyKey":"'$ID'-c1"}' > /dev/null
check "입금 대기 중 결제 전 취소" 204 '' "$(call "$A" POST /api/orders/$NC/cancel)"
same "입금 대기도 접힘" "실패/사용자취소" "$(SQL "SELECT CONCAT(D.APPROVAL_STATUS, '/', D.FAIL_TYPE) FROM PAYMENT_DETAIL D JOIN PAYMENT P ON P.PAYMENT_ID = D.PAYMENT_ID WHERE P.ORDER_NO = '$NC'")"
check "취소된 주문엔 가짜 입금 못 함" 409 PAY_NOT_WAITING "$(call "$A" POST /api/orders/$NC/pay/fake-deposit)"
check "관리자 웹훅 목록 (실패)" 200 "EVT-$ID-low" "$(call "$J2" GET '/api/admin/payments/webhooks?status=%EC%8B%A4%ED%8C%A8')"
WID=$(SQL "SELECT WEBHOOK_EVENT_ID FROM PG_WEBHOOK_EVENT WHERE EVENT_ID = 'EVT-$ID-low'")
same "덜 입금 알림은 실패로 남음" "실패" "$(SQL "SELECT PROCESS_STATUS FROM PG_WEBHOOK_EVENT WHERE WEBHOOK_EVENT_ID = $WID")"
check "관리자 다시 처리 → 이미 입금 확인" 200 'DUPLICATE' "$(call "$J2" POST /api/admin/payments/webhooks/$WID/retry)"
same "다시 처리한 알림은 처리완료" "처리완료" "$(SQL "SELECT PROCESS_STATUS FROM PG_WEBHOOK_EVENT WHERE WEBHOOK_EVENT_ID = $WID")"

echo
echo "결과: 통과 $OK, 실패 $NG"
rm -f "$A" "$A".* "$J2" "$J2".* "$J3" "$J3".*
[ "$NG" = 0 ]

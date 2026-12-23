#!/bin/bash
# 후기 API 흐름 시험 (2026-12-08). 백엔드가 local 프로필로 떠 있어야 함 (샘플 관리자 비밀번호 admin1234!)
# 사용법: bash tests/api/review_smoke.sh [주소]
# 주문 A(101 ×1 + 105 ×1) 받고 구매확정, 주문 B(105) 결제만 → 쓸 수 있는 줄 → 값 확인 → 사진 올리기(종류·크기) → 쓰기 → 두 번 못 씀
# → 남의 후기·남의 사진 막음 → 상품 상세 목록·요약·정렬·사진만 → 관리자 숨김(목록에서 빠짐, 고쳐도 숨김 그대로)·답변·보임 → 사진 빼면 파일 지움 → 지우기
B=${1:-http://localhost:8081}
. "$(dirname "$0")/admin_login.sh"
A=$(mktemp); OK=0; NG=0
. "$(dirname "$0")/sql_helper.sh"   # SQL "…" (출력 잃어버림 다시 조회)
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
same() {  # same 이름 기대값 실제값
  if [ "$2" = "$3" ]; then OK=$((OK+1)); echo "OK  $1 ($3)"; else NG=$((NG+1)); echo "NG  $1: 기대 [$2] 실제 [$3]"; fi
}
val() { echo "$1" | sed '$d' | grep -o "\"$2\":[^,}]*" | head -1 | cut -d: -f2- | tr -d '"'; }
ADDR='"receiver":{"name":"후기시험","phone":"010-7777-8888","zipcode":"06236","roadAddress":"서울 강남구 테헤란로 1"}'
order() {  # order 요청키 본문(items 등) → 주문번호 (결제 전)
  local s t f
  s=$(call "$A" POST /api/orders/sheet "{$2}")
  t=$(echo "$s" | sed '$d' | grep -o '"notice":{"termsId":[0-9]*' | grep -o '[0-9]*$')
  f=$(echo "$s" | sed '$d' | grep -o '"pricing":{[^}]*' | grep -o '"finalAmount":[0-9]*' | cut -d: -f2)
  val "$(call "$A" POST /api/orders "{$2,$ADDR,\"agreed\":true,\"termsId\":$t,\"requestKey\":\"rv-$ID-$1\",\"expectedFinalAmount\":$f}")" orderNo
}
pay() { call "$A" POST /api/orders/$1/pay '{"cardCompanyCode":"C03","installmentMonths":0,"idempotencyKey":"cf-'$ID'-'$1'","simulateDecline":false}' > /dev/null; }
signup() {  # signup 쿠키파일 아이디 → 가입·로그인
  local j=$1 id=$2 phone code terms
  phone="010-$(printf %04d $((RANDOM % 10000)))-$(printf %04d $((RANDOM % 10000)))"
  call "$j" GET /api/auth/csrf > /dev/null
  code=$(call "$j" POST /api/auth/phone/send '{"phone":"'$phone'"}' | grep -o '"devCode":"[0-9]*"' | grep -o '[0-9]\{6\}')
  call "$j" POST /api/auth/phone/verify '{"phone":"'$phone'","code":"'$code'"}' > /dev/null
  terms=$(curl -s "$B/api/terms/signup" | grep -o '"termsId":[0-9]*' | cut -d: -f2 | paste -sd, -)
  call "$j" POST /api/members '{"loginId":"'$id'","password":"shop-test-77","memberName":"후기시험","memberPhone":"'$phone'","agreedTermsIds":['$terms']}' > /dev/null
  call "$j" POST /api/auth/login '{"loginId":"'$id'","password":"shop-test-77"}' > /dev/null
}
TN() { echo "$1$(date +%H%M%S)$(printf %05d $RANDOM)"; }
deliver() {  # deliver 주문번호 줄들(JSON) → 한 상자로 보내고 받음
  local b
  b=$(val "$(call "$J2" POST /api/admin/orders/$1/boxes "{\"lines\":$2}")" dispatchId)
  call "$J2" PUT /api/admin/boxes/$b/tracking '{"carrierCode":"04","trackingNo":"'$(TN 8)'"}' > /dev/null
  call "$J2" POST /api/admin/boxes/$b/ship > /dev/null
  call "$J2" POST /api/admin/boxes/$b/deliver > /dev/null
  echo "$b"
}
MID() { SQL "SELECT MEMBER_ID FROM MEMBER WHERE LOGIN_ID = '$1'"; }
BAL() { SQL "SELECT IFNULL(SUM(POINT_AMOUNT), 0) FROM POINT_HISTORY WHERE MEMBER_ID = $1 AND POINT_TYPE <> '적립예정'"; }

ID="c$(date +%H%M%S)$RANDOM"; ID=${ID:0:20}
signup "$A" "$ID"; M=$(MID "$ID")
J2=$(mktemp); call "$J2" GET /api/auth/csrf > /dev/null
alogin "$J2" '{"adminId":"admin02","password":"admin1234!"}' > /dev/null

upload() {  # upload 쿠키파일 파일 → 응답(본문+상태)
  curl -s -b "$1" -c "$1" -X POST -H "X-XSRF-TOKEN: $(xsrf "$1")" -F "file=@$2" -w '\n%{http_code}' "$B/api/reviews/photos"
}
url() { echo "$1" | sed '$d' | grep -o '"url":"[^"]*"' | cut -d'"' -f4; }
D=$(mktemp -d)
echo 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAAAXNSR0IArs4c6QAAAARnQU1BAACxjwv8YQUAAAAJcEhZcwAADsMAAA7DAcdvqGQAAAANSURBVBhXY/jPwPAfAAUAAf+mXJtdAAAAAElFTkSuQmCC' | base64 -d > "$D/a.png"   # 올바른 1×1 PNG (서버가 덩어리 길이까지 확인)
cp "$D/a.png" "$D/b.png"; cp "$D/a.png" "$D/c.png"
echo '/9j/4AAQSkZJRgABAQEAYABgAAD/2wBDAAgGBgcGBQgHBwcJCQgKDBQNDAsLDBkSEw8UHRofHh0aHBwgJC4nICIsIxwcKDcpLDAxNDQ0Hyc5PTgyPC4zNDL/2wBDAQkJCQwLDBgNDRgyIRwhMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjL/wAARCAACAAIDASIAAhEBAxEB/8QAHwAAAQUBAQEBAQEAAAAAAAAAAAECAwQFBgcICQoL/8QAtRAAAgEDAwIEAwUFBAQAAAF9AQIDAAQRBRIhMUEGE1FhByJxFDKBkaEII0KxwRVS0fAkM2JyggkKFhcYGRolJicoKSo0NTY3ODk6Q0RFRkdISUpTVFVWV1hZWmNkZWZnaGlqc3R1dnd4eXqDhIWGh4iJipKTlJWWl5iZmqKjpKWmp6ipqrKztLW2t7i5usLDxMXGx8jJytLT1NXW19jZ2uHi4+Tl5ufo6erx8vP09fb3+Pn6/8QAHwEAAwEBAQEBAQEBAQAAAAAAAAECAwQFBgcICQoL/8QAtREAAgECBAQDBAcFBAQAAQJ3AAECAxEEBSExBhJBUQdhcRMiMoEIFEKRobHBCSMzUvAVYnLRChYkNOEl8RcYGRomJygpKjU2Nzg5OkNERUZHSElKU1RVVldYWVpjZGVmZ2hpanN0dXZ3eHl6goOEhYaHiImKkpOUlZaXmJmaoqOkpaanqKmqsrO0tba3uLm6wsPExcbHyMnK0tPU1dbX2Nna4uPk5ebn6Onq8vP09fb3+Pn6/9oADAMBAAIRAxEAPwDwBmZ2LMxZmOSSckmiiilHZGlX+JL1P//Z' | base64 -d > "$D/d.jpg"   # 진짜 2×2 JPEG (머리만 있는 가짜는 이제 '깨진 사진'으로 막힘)
# 위치정보(EXIF APP1)를 넣은 JPEG: 올리면 빠져야 함 · 머리만 9000×9000인 PNG: 해상도 제한
node -e 'const fs=require("fs");const j=fs.readFileSync(process.argv[1]);const pay=Buffer.from("Exif\0\0GPS-SECRET-37.5665,126.9780");const seg=Buffer.concat([Buffer.from([0xff,0xe1,0,pay.length+2]),pay]);fs.writeFileSync(process.argv[2],Buffer.concat([j.subarray(0,2),seg,j.subarray(2)]))' "$D/d.jpg" "$D/gps.jpg"
printf '\x89PNG\r\n\x1a\n\x00\x00\x00\x0dIHDR\x00\x00\x23\x28\x00\x00\x23\x28\x08\x06\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00IEND\xaeB`\x82' > "$D/huge.png"
echo "not an image" > "$D/x.png"
head -c 6000000 /dev/zero > "$D/big.jpg"

# ── 주문
NA=$(order 1 '"items":[{"productId":101,"optionSeq":1,"quantity":1},{"productId":105,"optionSeq":2,"quantity":1}],"usePoint":0')
pay "$NA"; deliver "$NA" '[{"orderCode":1,"qty":1},{"orderCode":2,"qty":1}]' > /dev/null
NB=$(order 2 '"items":[{"productId":101,"optionSeq":1,"quantity":1}],"usePoint":0'); pay "$NB"
check "구매확정 전: 쓸 줄 없음"     200 '"writable":\[\],"written":\[\]' "$(call "$A" GET /api/mypage/reviews)"
check "구매확정 전 쓰기 막음"       409 REVIEW_NOT_CONFIRMED "$(call "$A" POST /api/reviews '{"orderNo":"'$NA'","orderCode":1,"rating":5,"content":"아주 마음에 드는 티셔츠입니다."}')"
call "$A" POST /api/orders/$NA/confirm > /dev/null
P1=$(SQL "SELECT PRODUCT_ID FROM ORDER_DETAIL WHERE ORDER_NO = '$NA' AND ORDER_CODE = 1")
W=$(call "$A" GET /api/mypage/reviews)
check "구매확정 뒤: 쓸 줄 2"        200 "\"writable\":\[{\"orderNo\":\"$NA\",\"orderCode\":1,.*{\"orderNo\":\"$NA\",\"orderCode\":2," "$W"
same  "  결제만 한 주문은 없음"     0 "$(echo "$W" | sed '$d' | grep -o "$NB" | wc -l | tr -d ' ')"
check "주문 상세: 줄 확정·후기 없음" 200 '"confirmed":true,"reviewId":null' "$(call "$A" GET /api/orders/$NA)"

# ── 값 확인
GOOD='"orderNo":"'$NA'","orderCode":1,"rating":5,"content":"아주 마음에 드는 티셔츠입니다.","sizeFeedback":"정사이즈","height":175,"weight":68'
check "별점 0"                     400 '별점' "$(call "$A" POST /api/reviews "{${GOOD/\"rating\":5/\"rating\":0}}")"
check "글 10자 미만"               400 '10자 이상' "$(call "$A" POST /api/reviews "{${GOOD/아주 마음에 드는 티셔츠입니다./좋아요}}")"
check "사이즈 느낌 틀림"           400 '사이즈' "$(call "$A" POST /api/reviews "{${GOOD/정사이즈/딱맞아요}}")"
check "키 범위"                    400 '키는' "$(call "$A" POST /api/reviews "{${GOOD/175/30}}")"
check "남의 주문 줄"               404 '' "$(call "$A" POST /api/reviews '{"orderNo":"20261127-000001","orderCode":1,"rating":5,"content":"남의 주문에 후기를 씁니다."}')"

# ── 사진
check "사진 아닌 파일"             400 REVIEW_PHOTO "$(upload "$A" "$D/x.png")"
check "5MB 넘는 파일"              400 '5MB까지' "$(upload "$A" "$D/big.jpg")"
U1=$(url "$(upload "$A" "$D/a.png")"); U2=$(url "$(upload "$A" "$D/d.jpg")")
check "PNG 올림"                   200 '^/api/files/reviews/[0-9a-f-]*\.png$' "$(echo "$U1"; echo 200)"
check "JPG 올림"                   200 '\.jpg$' "$(echo "$U2"; echo 200)"
check "머리만 있는 깨진 JPG"         400 '깨졌습니다' "$(printf '\xff\xd8\xff\xe0\x00\x10JFIF\x00\x01\x01\x00\x00\x01\x00\x01\x00\x00' > "$D/bad.jpg"; upload "$A" "$D/bad.jpg")"
check "9000×9000 (파일은 작아도)"   400 '너무 큽니다' "$(upload "$A" "$D/huge.png")"
UG=$(url "$(upload "$A" "$D/gps.jpg")")
check "위치정보 넣은 JPG 올림"      200 '\.jpg$' "$(echo "$UG"; echo 200)"
same "  저장된 파일에 위치정보 없음" 0 "$(curl -s -b "$A" $B$UG | grep -c 'GPS-SECRET')"
same "  그림은 그대로 (위치정보 덩어리만 빠짐)" "$(wc -c < "$D/d.jpg" | tr -d ' ')" "$(curl -s -b "$A" $B$UG | wc -c | tr -d ' ')"
same "  종류 image/png"            "image/png" "$(curl -s -o /dev/null -w '%{content_type}' $B$U1)"
check "  없는 파일"                404 '' "$(curl -s -w '\n%{http_code}' $B/api/files/reviews/00000000-0000-0000-0000-000000000000.png)"
check "  이상한 이름"              400 '' "$(curl -s -w '\n%{http_code}' "$B/api/files/reviews/..%2F..%2Fapplication.yml")"
check "사진 4장"                   400 '3장까지' "$(call "$A" POST /api/reviews "{$GOOD,\"photos\":[\"$U1\",\"$U2\",\"/x\",\"/y\"]}")"
check "같은 사진 두 번"            400 '두 번' "$(call "$A" POST /api/reviews "{$GOOD,\"photos\":[\"$U1\",\"$U1\"]}")"
N=$(mktemp); call "$N" GET /api/auth/csrf > /dev/null
check "로그인 없이 올리기"         401 '' "$(upload "$N" "$D/a.png")"

# ── 쓰기
R=$(call "$A" POST /api/reviews "{$GOOD,\"photos\":[\"$U1\",\"$U2\"]}")
check "후기 쓰기 (사진 2장)"       201 "\"rating\":5,.*\"photo1\":\"$U1\",\"photo2\":\"$U2\",\"photo3\":null,\"displayStatus\":\"노출\",\"adminReply\":null" "$R"
RID=$(val "$R" reviewId)
same "  DB: 회원·상품·만든사람"   "$M|$P1|member:$M" "$(SQL "SELECT CONCAT_WS('|', MEMBER_ID, PRODUCT_ID, CREATED_BY) FROM REVIEW WHERE REVIEW_ID = $RID")"
check "같은 줄 다시 쓰기"          409 REVIEW_EXISTS "$(call "$A" POST /api/reviews "{$GOOD}")"
check "쓸 줄 1개 남음"             200 "\"writable\":\[{\"orderNo\":\"$NA\",\"orderCode\":2,[^]]*\],\"written\":\[{\"reviewId\":$RID" "$(call "$A" GET /api/mypage/reviews)"
check "주문 상세: 후기 번호"       200 "\"orderCode\":1,[^}]*\"confirmed\":true,\"reviewId\":$RID" "$(call "$A" GET /api/orders/$NA)"

# ── 남
O=$(mktemp); signup "$O" "o${ID:1}"
check "남의 후기 고치기"           404 '' "$(call "$O" PUT /api/reviews/$RID "{$GOOD}")"
check "남의 후기 지우기"           404 '' "$(call "$O" DELETE /api/reviews/$RID)"
UO=$(url "$(upload "$O" "$D/b.png")")
check "남이 올린 사진 붙이기"      400 REVIEW_PHOTO "$(call "$A" PUT /api/reviews/$RID "{$GOOD,\"photos\":[\"$U1\",\"$UO\"]}")"
A2=$(mktemp); call "$A2" GET /api/auth/csrf > /dev/null; call "$A2" POST /api/auth/login '{"loginId":"'$ID'","password":"shop-test-77"}' > /dev/null
check "다른 기기: 이미 붙은 사진은 그대로 둘 수 있음" 200 "\"photo1\":\"$U1\"" "$(call "$A2" PUT /api/reviews/$RID "{$GOOD,\"photos\":[\"$U1\",\"$U2\"]}")"

# ── 상품 상세
PR=$(curl -s -w '\n%{http_code}' "$B/api/products/$P1/reviews")
check "상품 후기 목록에 보임"      200 "\"reviewId\":$RID,\"rating\":5,.*\"writer\":\"${ID:0:2}\*\*\*\"" "$PR"
check "  옵션 이름"               200 "\"reviewId\":$RID,[^}]*\"optionName\":\"[^\"]" "$PR"
CNT=$(SQL "SELECT COUNT(*) FROM REVIEW WHERE PRODUCT_ID = $P1 AND DISPLAY_STATUS = '노출'")
check "  요약 건수"               200 "\"summary\":{\"count\":$CNT," "$PR"
check "  아이디·회원번호 안 보냄"  200 '^[^@]*$' "$(echo "$PR" | grep -v "\"loginId\"\|\"memberId\"" || echo '@')"
check "사진 후기만"               200 "\"reviewId\":$RID" "$(curl -s -w '\n%{http_code}' "$B/api/products/$P1/reviews?photo=true")"
check "별점 낮은 순"              200 '"items":\[' "$(curl -s -w '\n%{http_code}' "$B/api/products/$P1/reviews?sort=low")"

# ── 관리자
check "관리자 목록 (상품 이름)"    200 "\"reviewId\":$RID" "$(call "$J2" GET "/api/admin/reviews?q=$NA")"
check "숨김"                       204 '' "$(call "$J2" POST /api/admin/reviews/$RID/status '{"status":"숨김"}')"
check "  상품 목록에서 빠짐"       200 '^[^#]*$' "$(curl -s -w '\n%{http_code}' "$B/api/products/$P1/reviews" | sed "s/\"reviewId\":$RID,/#/")"
check "  내 후기에는 숨김으로"     200 "\"reviewId\":$RID,[^}]*\"displayStatus\":\"숨김\"" "$(call "$A" GET /api/mypage/reviews)"
check "  고쳐도 숨김 그대로"       200 '"displayStatus":"숨김"' "$(call "$A" PUT /api/reviews/$RID "{${GOOD/\"rating\":5/\"rating\":4},\"photos\":[\"$U1\",\"$U2\"]}")"
check "답변"                       204 '' "$(call "$J2" PUT /api/admin/reviews/$RID/reply '{"reply":"소중한 후기 감사합니다."}')"
same "  답변관리자"               "admin02|소중한 후기 감사합니다." "$(SQL "SELECT CONCAT(REPLY_ADMIN_ID, '|', ADMIN_REPLY) FROM REVIEW WHERE REVIEW_ID = $RID")"
check "보임"                       204 '' "$(call "$J2" POST /api/admin/reviews/$RID/status '{"status":"노출"}')"
check "  상품 목록에 답변과 함께"  200 "\"reviewId\":$RID,\"rating\":4,[^}]*\"adminReply\":\"소중한 후기 감사합니다.\"" "$(curl -s -w '\n%{http_code}' "$B/api/products/$P1/reviews")"
check "답변 없는 후기만 (빠짐)"    200 '"total":0' "$(call "$J2" GET "/api/admin/reviews?q=$NA&reply=none")"
check "답변 지우기"                204 '' "$(call "$J2" PUT /api/admin/reviews/$RID/reply '{"reply":""}')"
same "  답변·답변관리자 비움"     "NULL" "$(SQL "SELECT IFNULL(CONCAT(ADMIN_REPLY, REPLY_ADMIN_ID), 'NULL') FROM REVIEW WHERE REVIEW_ID = $RID")"
check "잘못된 상태"                400 '' "$(call "$J2" POST /api/admin/reviews/$RID/status '{"status":"삭제"}')"
same "관리자기록 (숨김·답변·보임·답변삭제)" 4 "$(SQL "SELECT COUNT(*) FROM ADMIN_LOG WHERE ADMIN_ID = 'admin02' AND TARGET_TYPE = '후기' AND TARGET_KEY LIKE '$RID:%' AND LOG_TYPE = '수정'")"
check "고객은 관리자 주소 못 씀"   401 '' "$(call "$A" GET /api/admin/reviews)"

# ── 사진 빼기 → 파일 지움, 후기 지우기
check "사진 한 장 빼기"           200 "\"photo1\":\"$U1\",\"photo2\":null" "$(call "$A" PUT /api/reviews/$RID "{$GOOD,\"photos\":[\"$U1\"]}")"
same "  뺀 사진 파일 지움"        404 "$(curl -s -o /dev/null -w '%{http_code}' $B$U2)"
check "후기 지우기"                204 '' "$(call "$A" DELETE /api/reviews/$RID)"
same "  남은 사진 파일 지움"      404 "$(curl -s -o /dev/null -w '%{http_code}' $B$U1)"
check "  다시 쓸 수 있음"         200 "\"writable\":\[{\"orderNo\":\"$NA\",\"orderCode\":1," "$(call "$A" GET /api/mypage/reviews)"

echo "== 통과 $OK / 실패 $NG"
rm -rf "$D"; rm -f "$A" "$A.body" "$J2" "$J2.body" "$O" "$O.body" "$A2" "$A2.body"
[ "$NG" = 0 ]

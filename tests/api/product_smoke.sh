#!/bin/bash
# 관리자 상품·재고 API 흐름 시험 (2026-12-08). 백엔드가 local 프로필로 떠 있어야 함 (인증번호를 응답으로 받음)
# 사용법: bash tests/api/product_smoke.sh [주소]
# 상품: 권한 · 목록·카테고리 · 등록 값 확인(코드·옵션·가격·대분류) · 판매중지로 등록 → 대표 사진 없이 판매중 막음 → 사진(종류 확인·대표 교체·판매중 대표 삭제 막음·옵션에 없는 색) → 판매중 → 고객 화면 · 가격 바꾸면 이유·이력 · 옵션 추가·숨김 이력
# 재고: 입고(예정 → 도착·불량 → 판매 재고 + 비판매 격리 → 다시 못 함 → 남은 줄 취소 → 입고완료) · 재고 현황·이력 · 비판매 정상전환·폐기·보관중파손 격리 · 실사(같음 → 조정불필요, 차이 → 이유 → 조정, 끝내기)
B=${1:-http://localhost:8081}
. "$(dirname "$0")/admin_login.sh"
OK=0; NG=0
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
upload() {  # upload 쿠키파일 상품ID 파일 종류 [색상] (한글 값은 UTF-8 파일로 보냄: Windows curl은 인자의 한글을 CP949로 바꿈)
  printf '%s' "$4" > "$TMP/type.txt"; printf '%s' "$5" > "$TMP/color.txt"
  curl -s -b "$1" -c "$1" -X POST -H "X-XSRF-TOKEN: $(xsrf "$1")" -F "file=@$3" -F "type=<$TMP/type.txt;type=text/plain;charset=UTF-8" \
    -F "color=<$TMP/color.txt;type=text/plain;charset=UTF-8" -w '\n%{http_code}' "$B/api/admin/products/$2/images"
}
TMP=$(mktemp -d); command -v cygpath > /dev/null && TMP=$(cygpath -m "$TMP")   # curl -F "x=<파일"은 경로를 바꿔 주지 않음
node -e '
const zlib=require("zlib"),fs=require("fs");const w=8,h=8;const raw=Buffer.alloc((w*3+1)*h);for(let y=0;y<h;y++)for(let x=0;x<w;x++){const i=y*(w*3+1)+1+x*3;raw[i]=x*30;raw[i+1]=y*30;raw[i+2]=128}
const crc=(b)=>{let c,t=[];for(let n=0;n<256;n++){c=n;for(let k=0;k<8;k++)c=c&1?0xedb88320^(c>>>1):c>>>1;t[n]=c>>>0}c=0xffffffff;for(const x of b)c=t[(c^x)&255]^(c>>>8);return (c^0xffffffff)>>>0}
const ch=(t,d)=>{const l=Buffer.alloc(4);l.writeUInt32BE(d.length);const td=Buffer.concat([Buffer.from(t),d]);const c=Buffer.alloc(4);c.writeUInt32BE(crc(td));return Buffer.concat([l,td,c])}
const ih=Buffer.alloc(13);ih.writeUInt32BE(w,0);ih.writeUInt32BE(h,4);ih[8]=8;ih[9]=2;
fs.writeFileSync(process.argv[1],Buffer.concat([Buffer.from([0x89,0x50,0x4e,0x47,0x0d,0x0a,0x1a,0x0a]),ch("IHDR",ih),ch("IDAT",zlib.deflateSync(raw)),ch("IEND",Buffer.alloc(0))]))' "$TMP/a.png"
cp "$TMP/a.png" "$TMP/b.png"; printf 'not an image' > "$TMP/fake.png"

J1=$(mktemp); J2=$(mktemp); J3=$(mktemp)
for j in $J1 $J2 $J3; do call "$j" GET /api/auth/csrf > /dev/null; done
alogin "$J1" '{"adminId":"admin01","password":"admin1234!"}' > /dev/null
alogin "$J2" '{"adminId":"admin02","password":"admin1234!"}' > /dev/null
alogin "$J3" '{"adminId":"admin03","password":"admin1234!"}' > /dev/null
LOG0=$(SQL "SELECT COUNT(*) FROM ADMIN_LOG WHERE ADMIN_ID = 'admin02' AND MENU = '상품'")

# ── 상품 ──
check "상품 권한 없는 관리자"            403 '' "$(call "$J1" GET /api/admin/products)"
check "목록"                              200 '"productCode":"TS001"' "$(call "$J2" GET '/api/admin/products?q=TS001')"
check "카테고리 (소분류만)"               200 '"categoryName":"티셔츠","parentName":"상의"' "$(call "$J2" GET /api/admin/categories)"
S=$(date +%H%M%S); CODE="TT${S}"
INFO='"categoryId":11,"saleType":"판매","productName":"시험 반팔","summary":"가벼운 반팔","gender":"공용","seasonCode":"26SS","productDesc":"시험 상품입니다.","originalPrice":30000,"salePrice":25000,"freeShipping":false,"material":"면 100%","madeIn":"대한민국","manufacturer":"시험공장","madeYm":"2026-11","careInstruction":"찬물 손세탁","qualityGuarantee":"소비자분쟁해결기준","asPhone":"1588-0000"'
OPTS='"options":[{"optionCode":"'$CODE'-BK-M","colorName":"블랙","sizeName":"M","addPrice":0,"purchaseCost":9000,"safetyStock":3},{"optionCode":"'$CODE'-BK-L","colorName":"블랙","sizeName":"L","addPrice":1000,"purchaseCost":9000,"safetyStock":3}]'
check "등록: 옵션 없음"                   400 OPTION_REQUIRED "$(call "$J2" POST /api/admin/products '{"productCode":"'$CODE'",'"$INFO"',"options":[]}')"
check "등록: 판매가 > 정가"               400 '"code":"PRICE"' "$(call "$J2" POST /api/admin/products '{"productCode":"'$CODE'",'"${INFO/\"salePrice\":25000/\"salePrice\":35000}"','"$OPTS"'}')"
check "등록: 코드 모양"                   400 '상품코드는' "$(call "$J2" POST /api/admin/products '{"productCode":"tt1",'"$INFO"','"$OPTS"'}')"
check "등록: 있는 코드"                   409 PRODUCT_CODE_TAKEN "$(call "$J2" POST /api/admin/products '{"productCode":"TS001",'"$INFO"','"$OPTS"'}')"
check "등록: 같은 색상·사이즈 두 번"      400 OPTION_DUPLICATE "$(call "$J2" POST /api/admin/products '{"productCode":"'$CODE'",'"$INFO"',"options":[{"optionCode":"'$CODE'-A","colorName":"블랙","sizeName":"M","addPrice":0,"purchaseCost":1,"safetyStock":0},{"optionCode":"'$CODE'-B","colorName":"블랙","sizeName":"M","addPrice":0,"purchaseCost":1,"safetyStock":0}]}')"
check "등록: 대분류에 넣음 (DB -20401)"   409 '소분류' "$(call "$J2" POST /api/admin/products '{"productCode":"'$CODE'",'"${INFO/\"categoryId\":11/\"categoryId\":1}"','"$OPTS"'}')"
check "등록: 조회만 하는 관리자"          403 '' "$(call "$J3" POST /api/admin/products '{"productCode":"'$CODE'",'"$INFO"','"$OPTS"'}')"
R=$(call "$J2" POST /api/admin/products '{"productCode":"'$CODE'",'"$INFO"','"$OPTS"'}')
check "등록"                              201 '"productId":' "$R"; P=$(val "$R" productId)
same "판매중지·재고 0으로 시작"           "판매중지:0:2" "$(SQL "SELECT CONCAT(P.PRODUCT_STATUS, ':', SUM(O.STOCK_QTY), ':', COUNT(*)) FROM PRODUCT P JOIN PRODUCT_OPTION O ON O.PRODUCT_ID = P.PRODUCT_ID WHERE P.PRODUCT_ID = $P GROUP BY P.PRODUCT_STATUS")"
same "이력: 가격·판매상태 (관리자)"       "가격:30000/25000:admin02|판매상태:-/판매중지:admin02" "$(SQL "SELECT CONCAT(HISTORY_TYPE, ':', IFNULL(CONCAT(ORIGINAL_PRICE, '/', SALE_PRICE), CONCAT(IFNULL(BEFORE_STATUS, '-'), '/', AFTER_STATUS)), ':', ADMIN_ID) FROM PRODUCT_HISTORY WHERE PRODUCT_ID = $P ORDER BY PRODUCT_HISTORY_ID" | paste -sd'|' -)"
check "대표 사진 없이 판매중 (DB -20420)" 409 '대표 이미지' "$(call "$J2" POST /api/admin/products/$P/status '{"status":"판매중"}')"
check "사진: 가짜 파일"                   400 PRODUCT_PHOTO "$(upload "$J2" $P "$TMP/fake.png" 대표)"
check "사진: 종류 틀림"                   400 '사진 종류' "$(upload "$J2" $P "$TMP/a.png" 메인)"
check "사진: 대표 올림"                   201 '' "$(upload "$J2" $P "$TMP/a.png" 대표)"
U1=$(SQL "SELECT IMAGE_URL FROM PRODUCT_IMAGE WHERE PRODUCT_ID = $P AND IMAGE_TYPE = '대표'")
check "사진 파일 보임"                    200 '' "$(curl -s -o /dev/null -w 'x\n%{http_code}' "$B$U1")"
check "판매중으로"                        204 '' "$(call "$J2" POST /api/admin/products/$P/status '{"status":"판매중","reason":"사진 준비 끝"}')"
check "고객 상품 화면 (재고 없어 품절)"   200 "\"productName\":\"시험 반팔\"" "$(curl -s -w '\n%{http_code}' "$B/api/products/$P")"
check "판매중 대표 지우기 (DB -20421)"    409 '대표 이미지' "$(call "$J2" DELETE /api/admin/products/$P/images/1)"
check "대표 다시 올리면 파일만 바뀜"      201 '' "$(upload "$J2" $P "$TMP/b.png" 대표)"
same "대표는 하나, 주소 바뀜"             "1:1" "$(SQL "SELECT CONCAT(COUNT(*), ':', MAX(IMAGE_URL) <> '$U1') FROM PRODUCT_IMAGE WHERE PRODUCT_ID = $P AND IMAGE_TYPE = '대표'")"
check "옛 대표 파일 지움"                 404 '' "$(curl -s -o /dev/null -w 'x\n%{http_code}' "$B$U1")"
check "컬러 사진: 옵션에 없는 색 (DB -20423)" 409 '옵션에 없음' "$(upload "$J2" $P "$TMP/a.png" 컬러 화이트)"
check "컬러 사진: 블랙"                   201 '' "$(upload "$J2" $P "$TMP/a.png" 컬러 블랙)"
check "컬러 사진 숨기기 (대표 말고는 숨김 가능)"      204 '' "$(call "$J2" PUT /api/admin/products/$P/images/2 '{"colorName":"블랙","altText":"블랙 앞면","sortOrder":2,"display":false}')"
check "대표 숨기기 막음"                  400 '숨길 수 없' "$(call "$J2" PUT /api/admin/products/$P/images/1 '{"sortOrder":1,"display":false}')"
check "판매상태 값 확인"                  400 '판매중·품절·판매중지' "$(call "$J2" POST /api/admin/products/$P/status '{"status":"숨김"}')"
check "가격 바꿈: 이유 없음"              400 PRICE_REASON "$(call "$J2" PUT /api/admin/products/$P '{'"${INFO/\"salePrice\":25000/\"salePrice\":22000}"'}')"
check "가격 바꿈"                         204 '' "$(call "$J2" PUT /api/admin/products/$P '{'"${INFO/\"salePrice\":25000/\"salePrice\":22000}"',"priceReason":"시즌 할인"}')"
check "이름만 바꾸면 가격 이력 없음"      204 '' "$(call "$J2" PUT /api/admin/products/$P '{'"${INFO/\"salePrice\":25000/\"salePrice\":22000}"'}')"
same "가격 이력 2건 (이유)"               "상품 등록|시즌 할인" "$(SQL "SELECT REASON FROM PRODUCT_HISTORY WHERE PRODUCT_ID = $P AND HISTORY_TYPE = '가격' ORDER BY PRODUCT_HISTORY_ID" | paste -sd'|' -)"
check "옵션 추가: 있는 색상·사이즈"       409 OPTION_DUPLICATE "$(call "$J2" POST /api/admin/products/$P/options '{"optionCode":"'$CODE'-X","colorName":"블랙","sizeName":"M","addPrice":0,"purchaseCost":9000,"safetyStock":3}')"
check "옵션 추가"                         201 '' "$(call "$J2" POST /api/admin/products/$P/options '{"optionCode":"'$CODE'-WH-M","colorName":"화이트","sizeName":"M","addPrice":0,"purchaseCost":9000,"safetyStock":3}')"
check "옵션 숨김"                         204 '' "$(call "$J2" PUT /api/admin/products/$P/options/3 '{"optionStatus":"숨김","sortOrder":3,"addPrice":0,"purchaseCost":9000,"safetyStock":3,"reason":"생산 안 함"}')"
same "옵션 판매상태 이력"                 "3:판매중>숨김:생산 안 함" "$(SQL "SELECT CONCAT(OPTION_SEQ, ':', BEFORE_STATUS, '>', AFTER_STATUS, ':', REASON) FROM PRODUCT_HISTORY WHERE PRODUCT_ID = $P AND HISTORY_TYPE = '판매상태' AND OPTION_SEQ IS NOT NULL")"
D=$(call "$J2" GET /api/admin/products/$P)
check "상세: 옵션·사진·이력"              200 '"optionCode":"'$CODE'-BK-M".*"imageType":"대표".*"historyType":"가격"' "$D"
check "재고를 직접 고치는 길 없음 (DB -20407)" 0 '' "$(SQL "UPDATE PRODUCT_OPTION SET STOCK_QTY = 5 WHERE PRODUCT_ID = $P AND OPTION_SEQ = 1" | grep -q 20407 && printf 'x\n0' || printf 'x\n1')"

# ── 입고 ──
check "입고: 줄 없음"                     400 '하나 이상' "$(call "$J2" POST /api/admin/receipts '{"supplierName":"시험공급","lines":[]}')"
check "입고: 수량 0"                      400 '1개 이상' "$(call "$J2" POST /api/admin/receipts '{"supplierName":"시험공급","lines":[{"productId":'$P',"optionSeq":1,"expectedQty":0}]}')"
check "입고: 없는 옵션"                   404 '' "$(call "$J2" POST /api/admin/receipts '{"supplierName":"시험공급","lines":[{"productId":'$P',"optionSeq":9,"expectedQty":1}]}')"
R=$(call "$J2" POST /api/admin/receipts '{"supplierName":"시험공급","expectedAt":"2026-12-10T10:00:00","memo":"첫 입고","lines":[{"productId":'$P',"optionSeq":1,"expectedQty":10},{"productId":'$P',"optionSeq":2,"expectedQty":5}]}')
check "입고 예정 등록"                    201 '"receiptId":' "$R"; RID=$(val "$R" receiptId)
check "입고번호 R-날짜-일련"              200 "\"receiptNo\":\"R-$(date +%Y%m%d)-[0-9]\{3\}\",.*\"receiptStatus\":\"입고예정\"" "$(call "$J2" GET /api/admin/receipts/$RID)"
check "상세에 입고 예정 수"               200 '"optionSeq":1,[^}]*"incomingQty":10' "$(call "$J2" GET /api/admin/products/$P)"
check "도착: 불량 내용 없음"              400 DEFECT_REASON "$(call "$J2" POST /api/admin/receipts/$RID/lines/1/arrive '{"arrivedQty":10,"defectiveQty":2}')"
check "도착: 불량 > 도착"                 400 '도착 수량까지' "$(call "$J2" POST /api/admin/receipts/$RID/lines/1/arrive '{"arrivedQty":3,"defectiveQty":4,"defectReason":"x"}')"
check "도착: 10개 중 불량 2"              204 '' "$(call "$J2" POST /api/admin/receipts/$RID/lines/1/arrive '{"arrivedQty":10,"defectiveQty":2,"memo":"상자 하나 젖음","defectReason":"얼룩"}')"
same "판매 재고 +8 (DB가 맞춤)"           8 "$(SQL "SELECT STOCK_QTY FROM PRODUCT_OPTION WHERE PRODUCT_ID = $P AND OPTION_SEQ = 1")"
same "불량 2는 비판매 (입고불량)"          "입고불량:2:얼룩" "$(SQL "SELECT CONCAT(SOURCE_TYPE, ':', REMAIN_QTY, ':', REASON) FROM NONSALE_STOCK WHERE PRODUCT_ID = $P")"
same "입고 상태 부분입고"                  부분입고 "$(SQL "SELECT RECEIPT_STATUS FROM STOCK_RECEIPT WHERE RECEIPT_ID = $RID")"
check "같은 줄 다시 도착"                 409 RECEIPT_LINE_DONE "$(call "$J2" POST /api/admin/receipts/$RID/lines/1/arrive '{"arrivedQty":10}')"
check "들어온 줄 있으면 전체 취소 못 함"  409 RECEIPT_HAS_ARRIVED "$(call "$J2" POST /api/admin/receipts/$RID/cancel)"
check "남은 줄 취소"                      204 '' "$(call "$J2" POST /api/admin/receipts/$RID/lines/2/cancel)"
same "줄이 다 끝나 입고완료"              "입고완료:1" "$(SQL "SELECT CONCAT(RECEIPT_STATUS, ':', COMPLETED_AT IS NOT NULL) FROM STOCK_RECEIPT WHERE RECEIPT_ID = $RID")"
check "끝난 입고는 못 고침"               409 RECEIPT_CLOSED "$(call "$J2" POST /api/admin/receipts/$RID/lines '{"productId":'$P',"optionSeq":2,"expectedQty":1}')"
R=$(call "$J2" POST /api/admin/receipts '{"supplierName":"시험공급","lines":[{"productId":'$P',"optionSeq":2,"expectedQty":4}]}'); RID2=$(val "$R" receiptId)
check "도착 수량 0 (전부 안 옴)"          204 '' "$(call "$J2" POST /api/admin/receipts/$RID2/lines/1/arrive '{"arrivedQty":4,"defectiveQty":0}')"
check "입고 목록"                         200 "\"receiptId\":$RID2,.*\"receiptStatus\":\"입고완료\"" "$(call "$J2" GET /api/admin/receipts)"
R=$(call "$J2" POST /api/admin/receipts '{"supplierName":"취소공급","lines":[{"productId":'$P',"optionSeq":1,"expectedQty":3}]}'); RID3=$(val "$R" receiptId)
check "들어오기 전 입고 취소"             204 '' "$(call "$J2" POST /api/admin/receipts/$RID3/cancel)"
same "취소 상태"                          "취소:취소" "$(SQL "SELECT CONCAT(R.RECEIPT_STATUS, ':', L.LINE_STATUS) FROM STOCK_RECEIPT R JOIN STOCK_RECEIPT_LINE L ON L.RECEIPT_ID = R.RECEIPT_ID WHERE R.RECEIPT_ID = $RID3")"

# ── 재고 현황·이력 ──
check "재고 현황"                         200 "\"optionCode\":\"$CODE-BK-M\",[^}]*\"stockQty\":8,\"safetyStock\":3,\"nonsaleQty\":2" "$(call "$J2" GET "/api/admin/stock?q=$CODE")"
check "재고 이력: 입고 +8 (입고번호)"     200 '"changeType":"입고","changeQty":8,"stockAfter":8,.*"receiptNo":"R-' "$(call "$J2" GET /api/admin/stock/$P/1)"

# ── 비판매재고 ──
NS=$(SQL "SELECT NONSALE_STOCK_ID FROM NONSALE_STOCK WHERE PRODUCT_ID = $P")
check "비판매 목록 (출처 입고번호)"       200 "\"nonsaleStockId\":$NS,.*\"sourceType\":\"입고불량\",\"sourceRef\":\"R-" "$(call "$J2" GET "/api/admin/nonsale?q=$CODE")"
check "처리: 남은 것보다 많이"            409 NONSALE_SHORT "$(call "$J2" POST /api/admin/nonsale/$NS/resolve '{"type":"정상전환","qty":3,"reason":"x"}')"
check "처리: 이유 없음"                   400 REASON "$(call "$J2" POST /api/admin/nonsale/$NS/resolve '{"type":"정상전환","qty":1}')"
check "정상전환 1"                        204 '' "$(call "$J2" POST /api/admin/nonsale/$NS/resolve '{"type":"정상전환","qty":1,"reason":"얼룩 지워짐"}')"
check "폐기 1"                            204 '' "$(call "$J2" POST /api/admin/nonsale/$NS/resolve '{"type":"폐기","qty":1,"reason":"얼룩 안 지워짐"}')"
same "판매 재고 9, 비판매 0"              "9:0" "$(SQL "SELECT CONCAT(O.STOCK_QTY, ':', N.REMAIN_QTY) FROM PRODUCT_OPTION O JOIN NONSALE_STOCK N ON N.PRODUCT_ID = O.PRODUCT_ID AND N.OPTION_SEQ = O.OPTION_SEQ WHERE N.NONSALE_STOCK_ID = $NS")"
check "비판매 이력"                       200 '"changeType":"격리","changeQty":2,"remainAfter":2.*"changeType":"정상전환","changeQty":-1,"remainAfter":1.*"changeType":"폐기","changeQty":-1,"remainAfter":0' "$(call "$J2" GET /api/admin/nonsale/$NS/history)"
check "보관 중 파손: 재고보다 많이"       409 STOCK_SHORT "$(call "$J2" POST /api/admin/nonsale '{"productId":'$P',"optionSeq":1,"qty":10,"reason":"x"}')"
check "보관 중 파손 격리 2"               201 '' "$(call "$J2" POST /api/admin/nonsale '{"productId":'$P',"optionSeq":1,"qty":2,"reason":"선반에서 떨어져 찢어짐"}')"
same "재고 7, 비판매재고(보관중파손) 2"    "7:보관중파손:2" "$(SQL "SELECT CONCAT(O.STOCK_QTY, ':', N.SOURCE_TYPE, ':', N.REMAIN_QTY) FROM PRODUCT_OPTION O JOIN NONSALE_STOCK N ON N.PRODUCT_ID = O.PRODUCT_ID AND N.OPTION_SEQ = O.OPTION_SEQ WHERE O.PRODUCT_ID = $P AND N.SOURCE_TYPE = '보관중파손'")"

# ── 실사 ──
R=$(call "$J2" POST /api/admin/stocktakes '{"memo":"시험 실사"}'); SID=$(val "$R" stocktakeId)
check "실사 시작"                         201 '"stocktakeId":' "$R"
check "실사 번호 S-날짜-일련"             200 "\"stocktakeNo\":\"S-$(date +%Y%m%d)-[0-9]\{3\}\",.*\"stocktakeStatus\":\"진행중\"" "$(call "$J2" GET /api/admin/stocktakes/$SID)"
check "센 수량 = 재고 → 조정불필요"       201 '' "$(call "$J2" POST /api/admin/stocktakes/$SID/lines '{"productId":'$P',"optionSeq":1,"countedQty":7}')"
check "같은 옵션 두 번"                   409 STOCKTAKE_LINE_EXISTS "$(call "$J2" POST /api/admin/stocktakes/$SID/lines '{"productId":'$P',"optionSeq":1,"countedQty":6}')"
check "센 수량 ≠ 재고 → 센완료"           201 '' "$(call "$J2" POST /api/admin/stocktakes/$SID/lines '{"productId":'$P',"optionSeq":2,"countedQty":3}')"
check "실사 줄: 그때 재고·차이"           200 '"optionSeq":1,.*"bookQty":7,"unshippedQty":0,"countedQty":7,"diff":0,"lineStatus":"조정불필요".*"optionSeq":2,.*"bookQty":4,"unshippedQty":0,"countedQty":3,"diff":-1,"lineStatus":"센완료"' "$(call "$J2" GET /api/admin/stocktakes/$SID)"
check "처리 안 한 줄 있으면 못 끝냄"      409 STOCKTAKE_OPEN_LINES "$(call "$J2" POST /api/admin/stocktakes/$SID/complete)"
check "조정: 이유 없음"                   400 REASON "$(call "$J2" POST /api/admin/stocktakes/$SID/lines/2/adjust '{}')"
check "조정 −1"                           204 '' "$(call "$J2" POST /api/admin/stocktakes/$SID/lines/2/adjust '{"reason":"분실"}')"
same "재고 3, 이력 수동조정 (실사 연결)"  "3:수동조정:-1:분실:1" "$(SQL "SELECT CONCAT(O.STOCK_QTY, ':', H.CHANGE_TYPE, ':', H.CHANGE_QTY, ':', H.REASON, ':', H.STOCKTAKE_ID = $SID) FROM PRODUCT_OPTION O JOIN PRODUCT_HISTORY H ON H.PRODUCT_ID = O.PRODUCT_ID AND H.OPTION_SEQ = O.OPTION_SEQ AND H.CHANGE_TYPE = '수동조정' WHERE O.PRODUCT_ID = $P AND O.OPTION_SEQ = 2")"
check "안전재고 이하만 (재고 3 ≤ 안전 3, 숨김 옵션은 뺌)"                   200 "\"optionCode\":\"$CODE-BK-L\"" "$(call "$J2" GET "/api/admin/stock?q=$CODE&low=true")"
check "조정한 줄 다시"                    409 STOCKTAKE_LINE_DONE "$(call "$J2" POST /api/admin/stocktakes/$SID/lines/2/adjust '{"reason":"x"}')"
check "반영한 줄 있으면 실사 취소 못 함"  409 STOCKTAKE_ADJUSTED "$(call "$J2" POST /api/admin/stocktakes/$SID/cancel)"
check "끝내기"                            204 '' "$(call "$J2" POST /api/admin/stocktakes/$SID/complete)"
check "끝난 실사에 더 못 셈"              409 STOCKTAKE_CLOSED "$(call "$J2" POST /api/admin/stocktakes/$SID/lines '{"productId":'$P',"optionSeq":3,"countedQty":0}')"
# 결제됐지만 안 나간 수: 샘플 상품의 안 나간 주문 수가 실사 줄에 들어감
R=$(call "$J2" POST /api/admin/stocktakes '{}'); SID2=$(val "$R" stocktakeId)
UN=$(SQL "SELECT IFNULL(SUM(GREATEST(X.QUANTITY - X.CANCELED_QTY - IFNULL((SELECT SUM(I.QUANTITY) FROM DISPATCH_ITEM I JOIN DISPATCH D ON D.DISPATCH_ID = I.DISPATCH_ID WHERE I.ORDER_NO = X.ORDER_NO AND I.ORDER_CODE = X.ORDER_CODE AND D.SHIPMENT_TYPE = '출고' AND D.SHIPPED_AT IS NOT NULL AND D.SHIPMENT_STATUS <> '배송취소'), 0), 0)), 0) FROM ORDER_DETAIL X JOIN ORDERS O ON O.ORDER_NO = X.ORDER_NO WHERE X.PRODUCT_ID = 101 AND X.OPTION_SEQ = 1 AND O.ORDER_STATUS IN ('상품준비중', '배송중')")
BK=$(SQL "SELECT STOCK_QTY FROM PRODUCT_OPTION WHERE PRODUCT_ID = 101 AND OPTION_SEQ = 1")
call "$J2" POST /api/admin/stocktakes/$SID2/lines '{"productId":101,"optionSeq":1,"countedQty":'$((BK + UN))'}' > /dev/null
same "그때 안 나간 수 포함 → 조정불필요"  "$BK:$UN:조정불필요" "$(SQL "SELECT CONCAT(BOOK_QTY, ':', UNSHIPPED_QTY, ':', LINE_STATUS) FROM STOCKTAKE_LINE WHERE STOCKTAKE_ID = $SID2")"
check "실사 취소 (반영 없음)"             204 '' "$(call "$J2" POST /api/admin/stocktakes/$SID2/cancel)"
check "실사 목록"                         200 "\"stocktakeId\":$SID2,.*\"stocktakeStatus\":\"취소\".*\"stocktakeId\":$SID,.*\"stocktakeStatus\":\"완료\",\"adminId\":\"admin02\",\"memo\":\"시험 실사\",\"lineCount\":2,\"diffCount\":1,\"openCount\":0" "$(call "$J2" GET /api/admin/stocktakes)"
check "재고 이력 전체 (최근부터)"         200 '"changeType":"비판매격리","changeQty":-2.*"changeType":"비판매정상전환","changeQty":1.*"changeType":"입고","changeQty":8' "$(call "$J2" GET /api/admin/stock/$P/1)"
LOG1=$(SQL "SELECT COUNT(*) FROM ADMIN_LOG WHERE ADMIN_ID = 'admin02' AND MENU = '상품'")
same "관리자기록이 남음 (25건 넘게)"      1 "$([ $((LOG1 - LOG0)) -gt 25 ] && echo 1 || echo $((LOG1 - LOG0)))"

# 목록에서 판매중지 접어 두기 (2026-12-30): 안 붙이면 전부, 붙이면 판매중지만 빠짐
same "상품 목록 전부"                     "$(SQL "SELECT COUNT(*) FROM PRODUCT")" "$(val "$(call "$J2" GET /api/admin/products)" total)"
same "판매중지 빼고 보기"                 "$(SQL "SELECT COUNT(*) FROM PRODUCT WHERE PRODUCT_STATUS <> '판매중지'")" "$(val "$(call "$J2" GET "/api/admin/products?hideOff=true")" total)"

# 정리: 시험 상품을 고객 화면에 남기지 않음 (판매중지, 기록·재고 이력은 남김)
check "시험 상품 판매중지 (정리)"         204 '' "$(call "$J2" POST /api/admin/products/$P/status '{"status":"판매중지","reason":"시험 끝 정리"}')"
same "고객 목록에서 빠짐"                 0 "$(curl -s "$B/api/products?q=%EC%8B%9C%ED%97%98%20%EB%B0%98%ED%8C%94&size=100" | grep -c "\"productId\":$P,")"

rm -rf "$TMP"
echo "----- 통과 $OK / 실패 $NG"
[ "$NG" = 0 ]

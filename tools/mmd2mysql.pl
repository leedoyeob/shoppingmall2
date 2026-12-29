use utf8; use strict; binmode STDOUT, ':utf8'; binmode STDERR, ':utf8';
# mmd → MySQL 8.4 CREATE TABLE
#   칸·타입·NOT NULL·기본값·PK·COMMENT(한글 이름 · 왜 있는지)만. FK·UNIQUE·CHECK·트리거는 sql/mysql/ 규칙 파일
#   NOT NULL = PK 이거나 설명 맨 앞 [필수]. 설명의 (기본값 X) → DEFAULT. 시스템 칸: 만든·고친 일시는 CURRENT_TIMESTAMP
#   문자 비교는 utf8mb4_0900_as_cs (대소문자·악센트를 구분해야 'a'와 'A'를 다른 값으로 보는 UNIQUE가 됨)
# 사용법: perl tools/mmd2mysql.pl mmd/관리통계.mmd mmd/회원.mmd ... > sql/mysql/01_tables.sql
my %en = (
  '관리자'=>'ADMIN','관리자메뉴권한'=>'ADMIN_MENU','관리자기록'=>'ADMIN_LOG','기록봉인'=>'ADMIN_LOG_SEAL','관리자패스키'=>'ADMIN_PASSKEY',
  '비회원'=>'GUEST','비회원휴대전화인증이력'=>'GUEST_PHONE_AUTH','쿠폰이력'=>'COUPON_HISTORY',
  '계좌인증요청'=>'ACCOUNT_VERIFICATION','계좌인증이력'=>'ACCOUNT_VERIFY_HISTORY','회원인증계좌'=>'MEMBER_BANK_ACCOUNT','환불계좌'=>'REFUND_ACCOUNT','약관'=>'TERMS','약관동의이력'=>'TERMS_AGREEMENT','본인인증이력'=>'AUTH_HISTORY',
  '배송주소록'=>'ADDRESS_BOOK','회원등급'=>'MEMBER_GRADE','회원'=>'MEMBER','소셜계정'=>'SOCIAL_ACCOUNT','로그인이력'=>'LOGIN_HISTORY',
  '회원이력'=>'MEMBER_HISTORY','쿠폰'=>'COUPON','회원보유쿠폰'=>'MEMBER_COUPON','적립금내역'=>'POINT_HISTORY',
  '적립금사용상세'=>'POINT_USE_DETAIL','상담'=>'CONSULTATION',
  '카테고리'=>'CATEGORY','상품'=>'PRODUCT','상품옵션'=>'PRODUCT_OPTION','상품이미지'=>'PRODUCT_IMAGE','사이즈실측'=>'SIZE_SPEC',
  '프로모션'=>'PROMOTION','상품후기'=>'REVIEW','상품이력'=>'PRODUCT_HISTORY','관심상품'=>'INTEREST','연관상품'=>'RELATED_PRODUCT',
  '입고'=>'STOCK_RECEIPT','입고상세'=>'STOCK_RECEIPT_LINE','재고실사'=>'STOCKTAKE','재고실사상세'=>'STOCKTAKE_LINE','비판매재고'=>'NONSALE_STOCK','비판매재고이력'=>'NONSALE_STOCK_HISTORY',
  '주문'=>'ORDERS','주문상세'=>'ORDER_DETAIL','주문이력'=>'ORDER_HISTORY','취소교환반품'=>'CLAIM','반품검수'=>'CLAIM_INSPECTION','반품상품등급'=>'RETURN_GRADE',
  '장바구니'=>'CART','장바구니담기이력'=>'CART_ADD_HISTORY',
  '금융기관'=>'FINANCIAL_INSTITUTION','결제'=>'PAYMENT','결제상세'=>'PAYMENT_DETAIL','결제취소'=>'PAYMENT_CANCEL',
  '무통장계좌'=>'BANK_ACCOUNT','은행입금내역'=>'BANK_DEPOSIT','PG대조'=>'PG_RECONCILIATION','PG웹훅'=>'PG_WEBHOOK_EVENT',
  '배송정책'=>'SHIPPING_POLICY','택배사'=>'CARRIER','택배계약'=>'CARRIER_CONTRACT','배송'=>'SHIPMENT','배송추가금'=>'SHIPPING_SURCHARGE','발송'=>'DISPATCH',
  '발송상품'=>'DISPATCH_ITEM','배송문제유형'=>'DELIVERY_PROBLEM_TYPE','배송문제처리단계'=>'DELIVERY_PROBLEM_STEP',
  '배송문제'=>'DELIVERY_PROBLEM','배송이력'=>'SHIPMENT_HISTORY','기타비용'=>'OTHER_COST','기타비용이력'=>'OTHER_COST_HISTORY','통계갱신이력'=>'STATS_REFRESH_LOG',
  '알림템플릿'=>'NOTIFICATION_TEMPLATE','알림발송'=>'NOTIFICATION');
# 통계·화면 뷰는 테이블이 아님 (sql/mysql 통계 파일이 만듦)
my %view = map { $_ => 1 } qw(일별매출 결제수단별매출 일별상품판매 상품판매 일별재고 일별장바구니담기 일별회원활동 일별배송 일별배송문제 오늘현황
  주문조회 시간대별결제 장바구니상품 미해결배송문제 반품교환진행 일별비용 일별이익 시간대별구매 일별회원구매 일별비회원주문 월별회원분석 회원구매 장바구니전환 장바구니전환율 통계갱신현황 계좌인증관리 운영이상현황);
sub mytype { my $t = shift;   # mmd 타입 = MySQL 타입 그대로 (쓸 수 있는 것만 받음)
  return $t if $t =~ /^(?:VARCHAR\(\d+\)|CHAR\(\d+\)|INT|BIGINT|DECIMAL\(\d+,\d+\)|DATETIME|MEDIUMTEXT)$/;
  die "모르는 타입 $t (VARCHAR(n)·CHAR(n)·INT·BIGINT·DECIMAL(p,s)·DATETIME·MEDIUMTEXT)" }
sub q_ { my $s = shift; $s =~ s/\\/\\\\/g; $s =~ s/'/''/g; $s }
my (%cols, @seen, %tkn, $warn);
for my $f (@ARGV) {
  open my $h, '<:encoding(UTF-8)', $f or die "$f: $!"; my $t;
  while (<$h>) { s/\r//;
    if (/^    (\S+) \{\s*$/) { $t = $1; if ($view{$t}) { $t = undef; next } die "영문 이름 없음: $t" unless $en{$t}; push @seen, $t; next }
    if (/^    \}/) { $t = undef; next } next unless $t; next if /^\s*(%%.*)?$/;
    if (/^\s{8}(\S+)\s+(\S+)\s+((?:PK|FK|UK)(?:,\s*(?:PK|FK|UK))*)?\s*"([A-Z_0-9]+)(?: · (.*))?"\s*$/) {
      push @{$cols{$t}}, { type => $1, kn => $2, keys => $3 // '', en => $4, desc => $5 // '' };
    } else { print STDERR "PARSE|$t|$_"; $warn++ } } }
print "-- 자동 생성: perl tools/mmd2mysql.pl (mmd가 원본, 이 파일은 고치지 않음)\n";
print "SET NAMES utf8mb4;\nSET FOREIGN_KEY_CHECKS = 0;\n\n";
my $n = 0;
for my $tn (@seen) {
  my (@lines, @pk);
  # 새 번호 (2026-12-03 구현 시작, 전환계획 "SEQUENCE → AUTO_INCREMENT"): PK가 칸 하나이고 FK가 아닌 BIGINT면 AUTO_INCREMENT
  #   (FK인 PK는 부모 번호를 그대로 씀). 이관·시험처럼 번호를 직접 넣어도 됨. 기존 DB는 FK 때문에 ALTER가 안 돼 다시 만들어야 함
  my $npk = grep { $_->{keys} =~ /PK/ } @{$cols{$tn}};
  for my $c (@{$cols{$tn}}) {
    my $nn = ($c->{keys} =~ /PK/ || $c->{desc} =~ /^\[필수\]/) ? ' NOT NULL' : '';
    my $type = mytype($c->{type});
    my $def = '';
    #   DB 트리거가 NEXTVAL('SEQ_…')로 번호를 주는 표는 빼서 번호 출처를 하나로 (sql/mysql/00_base.sql SEQUENCES)
    my %by_seq = map { $_ => 1 } qw(ADMIN_LOG_ID COUPON_HISTORY_ID MEMBER_HISTORY_ID ORDER_HISTORY_ID COST_ID COST_HISTORY_ID
                                     SHIPMENT_HISTORY_ID SHIPPING_SURCHARGE_ID REFRESH_LOG_ID SEAL_NO);
    $nn .= ' AUTO_INCREMENT' if $npk == 1 && $c->{keys} =~ /PK/ && $c->{keys} !~ /FK/ && $type eq 'BIGINT' && !$by_seq{$c->{en}};
    if ($c->{en} =~ /^(CREATED|UPDATED)_BY$/) { $def = " DEFAULT 'SYSTEM'" }
    elsif ($c->{en} eq 'CREATED_AT') { $def = ' DEFAULT CURRENT_TIMESTAMP' }
    elsif ($c->{en} eq 'UPDATED_AT') { $def = ' DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP' }
    elsif ($c->{desc} =~ /\(기본값 ([^)\s]+)\)/) { my $v = $1; $v =~ s/^'(.*)'$/$1/;
      # "오늘+N일" = 오늘 날짜 + N일 (계산식 기본값)
      $def = $v =~ /^오늘\+(\d+)일$/ ? " DEFAULT (CURDATE() + INTERVAL $1 DAY)" : $v =~ /^-?\d+$/ ? " DEFAULT $v" : " DEFAULT '" . q_($v) . "'" }
    (my $why = $c->{desc}) =~ s/^\[필수\]\s*//; $why =~ s/\. .*$//s;
    my $cm = substr("$c->{kn} · $why", 0, 500);
    push @pk, $c->{en} if $c->{keys} =~ /PK/;
    push @lines, sprintf("    %-30s %-14s%s%s COMMENT '%s'", $c->{en}, $type, $nn, $def, q_($cm)); $n++;
  }
  push @lines, "    PRIMARY KEY (" . join(', ', @pk) . ")";
  printf "CREATE TABLE %s (\n%s\n) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_as_cs COMMENT='%s';\n\n", $en{$tn}, join(",\n", @lines), q_($tn);
}
print "SET FOREIGN_KEY_CHECKS = 1;\n";
print STDERR "SUMMARY|tables=" . scalar(@seen) . "|columns=$n|warnings=" . ($warn // 0) . "\n";

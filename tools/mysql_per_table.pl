use utf8; use strict; binmode STDOUT, ':utf8'; binmode STDERR, ':utf8';
# 설계 결과를 테이블당 SQL 파일 하나로 (2026-12-02): 지금 MySQL shop 스키마에서 뽑음
#   sql/mysql/tables/<영역>/<표>.sql = 머리말(표 설명·관계) + CREATE TABLE(칸·PK·UNIQUE·CHECK·FK·인덱스·칸 설명) + 그 표의 트리거
#   sql/mysql/tables/00_공통.sql = 시퀀스 표·공통 함수·프로시저·통계 뷰·EVENT (여러 표가 함께 쓰는 것)
#   sql/mysql/tables/install.sh = 순서대로 전부 실행 (FK는 FOREIGN_KEY_CHECKS=0으로 표 순서와 상관없이 만듦)
# 사용법: perl tools/mysql_per_table.pl   (컨테이너 mysql84, DB shop이 빌드돼 있어야 함)
my ($C, $DB) = ($ENV{C} // 'mysql84', $ENV{DB} // 'shop');
# MySQL 일괄 출력: 행은 줄바꿈, 칸은 탭. 값 안의 줄바꿈·탭·역슬래시는 \n \t \ 로 나오므로 한 번에 되돌림
sub unesc { my $x = shift; $x =~ s/\\(.)/$1 eq 'n' ? "\n" : $1 eq 't' ? "\t" : $1 eq '0' ? "\0" : $1/ge; $x }
sub dbq { my $sql = shift; open my $p, '-|', 'docker', 'exec', $C, 'mysql', '-uroot', '-proot', '--default-character-set=utf8mb4', '-N', '-B', $DB, '-e', $sql or die;
  binmode $p, ':utf8'; my @r = map { chomp; [map { unesc($_) } split /\t/, $_, -1] } <$p>; close $p; @r }
# 영역: mmd 파일 → 표 한글 이름
my %area; for my $f (glob 'mmd/*.mmd') { (my $a = $f) =~ s/.*\/(.*)\.mmd$/$1/; utf8::decode($a);
  open my $h, '<:encoding(UTF-8)', $f; while (<$h>) { $area{$1} = $a if /^    (\S+) \{/ } }
my @tables = dbq("SELECT TABLE_NAME, TABLE_COMMENT FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_TYPE = 'BASE TABLE'
               AND TABLE_NAME NOT LIKE 'MV\\_%' AND TABLE_NAME NOT IN ('SEQUENCES', 'NEG_CASE', 'BULK_ERR') ORDER BY TABLE_NAME");
# 관계: FK (자식 표.칸 → 부모 표.칸)
my (%out, %in);
for my $r (dbq("SELECT k.TABLE_NAME, k.CONSTRAINT_NAME, GROUP_CONCAT(k.COLUMN_NAME ORDER BY k.ORDINAL_POSITION), k.REFERENCED_TABLE_NAME, GROUP_CONCAT(k.REFERENCED_COLUMN_NAME ORDER BY k.ORDINAL_POSITION)
              FROM information_schema.KEY_COLUMN_USAGE k WHERE k.TABLE_SCHEMA = DATABASE() AND k.REFERENCED_TABLE_NAME IS NOT NULL GROUP BY k.TABLE_NAME, k.CONSTRAINT_NAME, k.REFERENCED_TABLE_NAME")) {
  my ($t, $c, $cols, $rt, $rcols) = @$r; push @{$out{$t}}, [$c, $cols, $rt, $rcols]; push @{$in{$rt}}, [$c, $t, $cols, $rcols] }
my %kn = map { $_->[0] => $_->[1] } @tables;
# 칸 설명 중 PK 칸의 "왜" = 표 한 줄 설명
my %why; for my $r (dbq("SELECT c.TABLE_NAME, c.COLUMN_COMMENT FROM information_schema.COLUMNS c WHERE c.TABLE_SCHEMA = DATABASE() AND c.COLUMN_KEY = 'PRI' AND c.ORDINAL_POSITION = 1")) {
  (my $w = $r->[1]) =~ s/^[^·]*·\s*//; $why{$r->[0]} = $w }
system('rm', '-rf', 'sql/mysql/tables'); mkdir 'sql/mysql/tables';
my @order;
for my $t (@tables) { my ($en, $kname) = @$t; my $ar = $area{$kname} // '기타';
  mkdir "sql/mysql/tables/$ar";
  my ($ct) = dbq("SHOW CREATE TABLE `$en`"); my $ddl = $ct->[1]; $ddl =~ s/\\n/\n/g; $ddl =~ s/ AUTO_INCREMENT=\d+//;
  my @trg = dbq("SELECT TRIGGER_NAME, ACTION_TIMING, EVENT_MANIPULATION, ACTION_STATEMENT FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA = DATABASE() AND EVENT_OBJECT_TABLE = '$en' ORDER BY EVENT_MANIPULATION, ACTION_TIMING, ACTION_ORDER");
  my $s = "-- ============================================================================\n-- $kname ($en) · $ar 영역\n";
  $s .= "--   $why{$en}\n" if $why{$en};
  $s .= "-- 가리키는 표 (FK):\n" . join('', map { "--   $_->[1] → $kn{$_->[2]}($_->[2]).$_->[3]   [$_->[0]]\n" } @{$out{$en} // []}) if $out{$en};
  $s .= "-- 이 표를 가리키는 표:\n" . join('', map { "--   $kn{$_->[1]}($_->[1]).$_->[2] → $_->[3]   [$_->[0]]\n" } sort { $a->[1] cmp $b->[1] } @{$in{$en} // []}) if $in{$en};
  $s .= "-- 칸 설명은 각 칸 COMMENT (이름 · 왜 있는지), 규칙은 CHECK·UNIQUE·FK와 아래 트리거. 원본: mmd/$ar.mmd\n-- ============================================================================\n";
  $s .= "SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs;\nSET FOREIGN_KEY_CHECKS = 0;\nSET SESSION sql_mode = CONCAT(\@\@SESSION.sql_mode, ',PIPES_AS_CONCAT');\n\nDROP TABLE IF EXISTS `$en`;\n$ddl;\n";
  if (@trg) { $s .= "\n-- 트리거 " . scalar(@trg) . "개\nDELIMITER //\n";
    for my $g (@trg) { my ($n, $tm, $ev, $body) = @$g; $body =~ s/\\n/\n/g; $body =~ s/\\t/\t/g;
      # 원문은 SHOW CREATE TRIGGER로 (information_schema는 문자열 안의 '' 를 ' 하나로 돌려줘서 그대로 쓰면 깨짐)
      my ($sc) = dbq("SHOW CREATE TRIGGER `$n`"); my $orig = $sc->[2]; $orig =~ s/^CREATE\s+DEFINER=\S+\s+TRIGGER/CREATE TRIGGER/;
      $s .= "DROP TRIGGER IF EXISTS `$n`//\n$orig//\n\n" }
    $s .= "DELIMITER ;\n" }
  $s .= "SET FOREIGN_KEY_CHECKS = 1;\n";
  open my $o, '>:encoding(UTF-8)', "sql/mysql/tables/$ar/$en.sql" or die; print $o $s; close $o; push @order, "$ar/$en.sql" }
# 공통: 시퀀스 표·함수·프로시저·뷰·EVENT (빌드 파일에서 그대로)
open my $c, '>:encoding(UTF-8)', 'sql/mysql/tables/00_공통.sql';
print $c "-- 공통 (여러 표가 함께 쓰는 것): 시퀀스 표·NEXTVAL, 프로시저·함수, 통계 요약 표·뷰·새로 고침 EVENT\n-- 표 파일을 모두 실행한 뒤 실행. 내용은 sql/mysql/00_base·03_auto·03b_manual·04_stats_*·06_ref_data에서 트리거를 뺀 부분\n";
for my $f (qw(00_base 03_auto 03b_manual 03c_rules 04_stats_base 04_stats_auto 04_stats_manual 06_ref_data)) {
  open my $h, '<:encoding(UTF-8)', "sql/mysql/$f.sql" or next; local $/; my $x = <$h>; close $h;
  # 트리거는 표 파일에 있으므로 뺌
  $x =~ s/DROP TRIGGER IF EXISTS \w+\/\/\n//g; $x =~ s/(?:--[^\n]*\n)*CREATE TRIGGER \w+.*?\/\/\n//gs;   # 그 문장 끝(//)까지만 (한 줄짜리 트리거도)
  print $c "\n-- ── sql/mysql/$f.sql\n$x" }
close $c;
open my $i, '>:encoding(UTF-8)', 'sql/mysql/tables/install.sh';
print $i "#!/bin/bash\n# 테이블당 파일로 스키마 전체 만들기: 표 ". scalar(@order) . "개 → 공통(함수·프로시저·뷰·기준 데이터)\n# 사용법: bash sql/mysql/tables/install.sh [DB 이름]\ncd \"\$(dirname \"\$0\")\"; DB=\${1:-shop}; C=\${C:-mysql84}\n"
  . "docker exec \$C mysql -uroot -proot -e \"CREATE DATABASE IF NOT EXISTS \$DB; SET GLOBAL log_bin_trust_function_creators = 1;\" 2>/dev/null\n"
  . "for f in " . join(' ', map { "'$_'" } @order) . " 00_공통.sql; do\n  docker exec -i \$C mysql -uroot -proot --default-character-set=utf8mb4 --force \$DB < \"\$f\" 2>&1 | grep -v 'Using a password' | sed \"s|^|\$f: |\"\ndone\n";
close $i;
print STDERR "표 파일 " . scalar(@order) . "개, 트리거는 각 표 파일에, 공통 1개\n";

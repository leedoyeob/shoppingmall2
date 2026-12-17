use utf8; use strict; binmode STDOUT,':utf8'; binmode STDERR,':utf8';
# ERD 뷰어 생성 (2026-12-01). mmd 7개 + tools/drawio_cfg(표 칸·영문 이름·선 이름) + tools/erd_fk.tsv(실제 DB FK) + tools/erd_core.pl(핵심)
#   → erd/index.html (데이터를 안에 넣음, 파일을 바로 열어도 됨) + erd/erd-data.json
# 사용법: 프로젝트 폴더에서 perl tools/erd_page.pl
#   erd_fk.tsv는 빌드한 MySQL shop DB에서 뽑음: tools/erd_fk.sql 머리말의 명령
use File::Spec; use FindBin;
my $root = File::Spec->rel2abs("$FindBin::Bin/..");
sub slurp { open my $f, '<:encoding(UTF-8)', shift or die "$!"; local $/; my $t = <$f>; $t =~ s/\r//g; $t }
sub js { my $s = shift; return 'null' unless defined $s; $s =~ s/\\/\\\\/g; $s =~ s/"/\\"/g; $s =~ s/\n/\\n/g; $s =~ s/\t/ /g; $s =~ s{</}{<\\/}g; qq{"$s"} }
sub jarr { '[' . join(',', @_) . ']' }

my $areas = do "$root/tools/erd_core.pl" or die "erd_core.pl: $@ $!";
my (%T, @order, %labels, $ncol);
for my $a (@$areas) {
  my $cfgname = $a->{cfg} // $a->{mmd};   # 관리자·통계는 관리통계.mmd를 함께 쓰고 cfg로 나눔 (2026-12-02)
  my $cfg = do "$root/tools/drawio_cfg/$cfgname.pl" or die "cfg $cfgname: $@";
  my %cfgT = %{$cfg->{tables}};
  # 선 이름: cfg 선 (부모.칸 → 자식.칸, 이름)
  for my $e (@{$cfg->{edges}}) { my ($f, $t, $label) = @$e; $labels{"$f|$t"} = $label }
  my $txt = slurp("$root/mmd/$a->{mmd}.mmd");
  my ($t, $g);
  for (split /\n/, $txt) {
    if (/^    (\S+) \{\s*$/) {
      my $kn = $1; my $c = $cfgT{$kn};
      if (!$c && $a->{cfg}) { $t = undef; next }   # 같은 mmd의 다른 하위 영역 표
      $c or die "cfg에 테이블 없음: $kn";
      (my $en = $c->[0]) =~ s/\s*\(.*\)$//;
      my $kind = $en =~ /^MV_/ ? 'mv' : $en =~ /^V_/ ? 'view' : 'table';
      $t = { en => $en, kn => $kn, area => $a->{slug}, col => $c->[2], kind => $kind, groups => [] };
      $T{$en} = $t; push @{$a->{tables}}, $en; push @order, $en; $g = undef; next;
    }
    if (/^    \}/) { $t = undef; next }
    next unless $t;
    if (/^\s+%% ── (.+?)\s*$/) { $g = { name => $1, cols => [] }; push @{$t->{groups}}, $g; next }
    if (/^\s{8}(\S+)\s+(\S+)\s+((?:PK|FK|UK)(?:,\s*(?:PK|FK|UK))*)?\s*"([A-Z_0-9]+)(?: · (.*))?"\s*$/) {
      my ($type, $kn, $keys, $en, $desc) = ($1, $2, $3 // '', $4, $5 // '');
      my $req = $desc =~ s/^\[필수\]\s*// ? 1 : 0; $req = 1 if $keys =~ /PK/;
      unless ($g) { $g = { name => '', cols => [] }; push @{$t->{groups}}, $g }
      push @{$g->{cols}}, { en => $en, kn => $kn, type => $type, keys => $keys, req => $req, desc => $desc }; $ncol++;
    }
  }
}
# 실제 DB FK
my @rels;
open my $fk, '<:encoding(UTF-8)', "$root/tools/erd_fk.tsv" or die "erd_fk.tsv: $!";
while (<$fk>) { s/\r?\n//; next unless /\t/; my ($name, $ct, $cc, $pt, $pc) = split /\t/;
  next unless $T{$ct} && $T{$pt};   # 테스트용 표 등 mmd에 없는 표는 뺌
  my @cc = split /,/, $cc; my @pc = split /,/, $pc;
  my %kn = map { my $tt = $_; map { ("$tt->{en}.$_->{en}" => "$tt->{kn}.$_->{kn}") } map { @{$_->{cols}} } @{$tt->{groups}} } ($T{$ct}, $T{$pt});
  my $label = '';
  for my $i (0..$#cc) { my $k = ($kn{"$pt.$pc[$i]"} // '') . '|' . ($kn{"$ct.$cc[$i]"} // ''); if ($labels{$k}) { $label = $labels{$k}; last } }
  push @rels, { name => $name, from => $ct, fcols => \@cc, to => $pt, tcols => \@pc, label => $label };
}
close $fk;
# JSON
my @tj;
for my $en (@order) { my $t = $T{$en};
  my @gj = map { my $g = $_; '{"name":' . js($g->{name}) . ',"cols":' . jarr(map { '{"en":' . js($_->{en}) . ',"kn":' . js($_->{kn}) . ',"type":' . js($_->{type}) . ',"keys":' . js($_->{keys}) . ',"req":' . $_->{req} . ',"desc":' . js($_->{desc}) . '}' } @{$g->{cols}}) . '}' } @{$t->{groups}};
  push @tj, js($en) . ':{"kn":' . js($t->{kn}) . ',"area":' . js($t->{area}) . ',"col":' . $t->{col} . ',"kind":' . js($t->{kind}) . ',"groups":' . jarr(@gj) . '}';
}
my @aj = map { my $a = $_; '{"slug":' . js($a->{slug}) . ',"domain":' . js($a->{domain}) . ',"name":' . js($a->{name}) . ',"one":' . js($a->{one}) . ',"core":' . jarr(map { js($_) } @{$a->{core}}) . ',"tables":' . jarr(map { js($_) } @{$a->{tables}}) . '}' } @$areas;
my @rj = map { '{"name":' . js($_->{name}) . ',"from":' . js($_->{from}) . ',"fcols":' . jarr(map { js($_) } @{$_->{fcols}}) . ',"to":' . js($_->{to}) . ',"tcols":' . jarr(map { js($_) } @{$_->{tcols}}) . ',"label":' . js($_->{label}) . '}' } @rels;
my @lt = localtime; my $date = sprintf('%04d-%02d-%02d', $lt[5] + 1900, $lt[4] + 1, $lt[3]);
my $json = '{"meta":{"generated":"' . $date . '","tables":' . scalar(@order) . ',"columns":' . $ncol . ',"relations":' . scalar(@rels) . ',"db":"MySQL 8.4"},'
         . '"areas":' . jarr(@aj) . ',"tables":{' . join(',', @tj) . '},"rels":' . jarr(@rj) . '}';
mkdir "$root/erd";
# erd-data.json은 index.html 안의 데이터와 같아서 만들지 않음 (2026-12-02 폴더 정리)
my $tpl = slurp("$root/tools/erd_template.html");
(my $page = $tpl) =~ s{/\*__ERD_DATA__\*/}{window.ERD_DATA = $json;} or die "템플릿에 자리 표시 없음";
open my $o, '>:encoding(UTF-8)', "$root/erd/index.html" or die; print $o $page; close $o;
print STDERR "areas=" . scalar(@$areas) . " tables=" . scalar(@order) . " columns=$ncol rels=" . scalar(@rels) . " labeled=" . scalar(grep { $_->{label} } @rels) . " json=" . length($json) . "\n";

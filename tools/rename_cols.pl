use utf8; use strict; binmode STDOUT, ':utf8'; binmode STDERR, ':utf8';
# 칸 이름을 쉬운 말로 바꾸고, 칸 설명 맨 앞에 "왜 있는지" 한 문장을 붙임 (2026-12-02)
# 사용법: 프로젝트 폴더에서 perl tools/rename_cols.pl tools/rename/주문.tsv [더 많은 tsv ...]
#   tsv 한 줄 = 표(한글) | 영문 칸 | 새 한글 이름(비우면 그대로) | 왜 있는지 한 문장(비우면 설명 그대로)
#   # 로 시작하는 줄·빈 줄은 건너뜀. mmd 파일은 표가 들어 있는 파일을 찾아서 고침
# 하는 일
#   1) mmd 칸 줄: 한글 이름 바꿈 (줄 맞춤 유지), 설명 = [필수] + 왜 + ". " + 원래 설명(어려운 낱말은 쉬운 말로)
#   2) 다른 곳의 "표.옛이름" → "표.새이름" (mmd 주석, tools/drawio_cfg, tools/erd_core.pl, docs, README, tests 주석)
#   3) 옛이름만 단독으로 쓰인 곳: 그 옛이름을 쓰는 표가 모두 같은 새 이름으로 바뀔 때만 바꿈 (5글자 이상)
#   이미 바뀐 칸(설명이 왜 문장으로 시작)은 다시 붙이지 않음 → 여러 번 돌려도 같음
# DB 영문 이름은 바꾸지 않음 (SQL·테스트 그대로)
use File::Find;
sub slurp { open my $f, '<:encoding(UTF-8)', $_[0] or die "$_[0]: $!"; local $/; my $t = <$f>; $t }
sub spew { open my $f, '>:encoding(UTF-8)', $_[0] or die "$_[0]: $!"; print $f $_[1] }
sub dw { my $w = 0; $w += (ord($_) > 0x2E80 ? 2 : 1) for split //, $_[0]; $w }
sub pad { my ($s, $w) = @_; my $d = dw($s); $s . ' ' x ($d < $w ? $w - $d : 1) }
# 설명 안 어려운 낱말 → 쉬운 말 (긴 것부터)
my @plain = (
  ['취소교환반품신청고유식별번호', '취소교환반품ID'], ['고유식별번호', 'ID'], ['고객노출주문번호', '주문번호'],
  ['안분', '나눈'], ['청약철회', '반품 제한'], ['귀책', '잘못'], ['스냅샷', '그때 값'], ['반정규화', '빨리 보려고 따로 저장'],
);
my (%map, %why, %old2new);   # $map{표}{EN} = 새이름
for my $tsv (@ARGV) { for (split /\n/, slurp($tsv)) { s/\r//; next if /^\s*(#|$)/;
  my ($t, $en, $new, $why) = split /\s*\|\s*/; die "칸 4개가 아님: $_\n" unless defined $why || defined $new;
  $map{$t}{$en} = $new if defined $new && $new ne ''; $why{$t}{$en} = $why if defined $why && $why ne ''; } }
my @mmd = glob 'mmd/*.mmd'; my %done; my $nn = 0; my $nw = 0;
for my $f (@mmd) { my $s = slurp($f); my $cur; my @out;
  for my $line (split /\n/, $s, -1) {
    if ($line =~ /^    (\S+) \{\s*$/) { $cur = $1; push @out, $line; next }
    if ($line =~ /^    \}/) { $cur = undef; push @out, $line; next }
    if ($cur && $line =~ /^(\s{8})(\S+)(\s+)(\S+)(\s+)((?:PK|FK|UK)(?:,\s*(?:PK|FK|UK))*)?(\s*)"([A-Z_0-9]+)(?: · (.*))?"(\s*)$/) {
      my ($ind, $type, $kn, $keys, $en, $desc) = ($1, $2, $4, $6 // '', $8, $9 // '');
      my %sys = (CREATED_BY => '이 행을 누가 만들었는지 (문제가 생기면 따라가 보려고)', CREATED_AT => '이 행을 언제 만들었는지',
                 UPDATED_BY => '이 행을 마지막으로 누가 고쳤는지', UPDATED_AT => '이 행을 마지막으로 언제 고쳤는지');
      my %sysname = (CREATED_BY => '만든사람', CREATED_AT => '만든일시', UPDATED_BY => '고친사람', UPDATED_AT => '고친일시');   # 모든 표 공통
      next if !$map{$cur} && !$why{$cur} && !$sysname{$en} and push @out, $line;
      my $new = $map{$cur}{$en} // $sysname{$en} // $kn; my $w = $why{$cur}{$en} // $sys{$en};
      if ($new ne $kn) { $old2new{$kn}{$new}++; $done{"$cur.$kn"} = "$cur.$new"; $nn++ }
      if (defined $w) { my $req = $desc =~ s/^\[필수\]\s*// ? '[필수] ' : '';
        for my $p (@plain) { $desc =~ s/\Q$p->[0]\E/$p->[1]/g }
        (my $wq = $w) =~ s/\.$//;
        unless (index($desc, $wq) == 0) { $desc = $wq . ($desc ne '' ? '. ' . $desc : ''); $nw++ }
        $desc = $req . $desc; $desc =~ s/"/'/g; }
      push @out, $ind . pad($type, 15) . pad($new, 24) . ($keys ne '' ? pad($keys, 4) : '    ') . qq{"$en · $desc"}; next;
    }
    push @out, $line;
  }
  spew($f, join "\n", @out);
}
# 다른 영역 표에서 같은 옛이름을 다른 이름으로 바꾸면 단독 이름은 바꾸지 않음
my %bare; for my $o (keys %old2new) { my @n = keys %{$old2new{$o}}; $bare{$o} = $n[0] if @n == 1 && length($o) >= 5 }
# 바꾼 이름을 쓰는 다른 파일
my @files = (@mmd, glob('tools/drawio_cfg/*.pl'), 'tools/erd_core.pl', glob('docs/*.md'), 'README.md', 'tests/README.md');
find(sub { push @files, $File::Find::name if /\.(sql|pl|ps1)$/ && $File::Find::name !~ m{/(tools/rename_cols\.pl)$} }, 'tests', 'sql');
my $nr = 0;
for my $f (@files) { next unless -f $f; my $s = slurp($f); my $o = $s;
  for my $k (sort { length($b) <=> length($a) } keys %done) { my $v = $done{$k}; $s =~ s/\Q$k\E(?![가-힣A-Za-z0-9])/$v/g }
  # 단독 이름은 글 속에서만 바꿈. 칸 정의 줄(다른 표의 칸 이름)은 건드리지 않음 (같은 옛이름이라도 다른 표에선 뜻이 다를 수 있어서)
  $s = join "\n", map { my $l = $_;
    if ($l !~ /^\s{8}\S+\s+\S+\s+.*"[A-Z_0-9]+ · /) { for my $k (sort { length($b) <=> length($a) } keys %bare) { my $v = $bare{$k}; $l =~ s/(?<![가-힣])\Q$k\E(?![가-힣])/$v/g } }
    $l } split /\n/, $s, -1;
  if ($s ne $o) { spew($f, $s); $nr++ } }
print "이름 바꿈 ${nn}칸 · 왜 문장 붙임 ${nw}칸 · 다른 파일 ${nr}개 고침\n";

use utf8; use strict; binmode STDOUT,':utf8'; binmode STDERR,':utf8';
# mmd 테이블 안 칸을 주제별로 묶고(%% ── 묶음 이름) 줄을 맞춤 (결제.mmd v34와 같은 모양). 2026-12-01
# 사용법: perl tools/group_mmd.pl mmd/영역.mmd tools/mmd_groups/영역.pl
#   묶음 설정에 없는 테이블은 그대로. 설정에 있는 테이블은 모든 칸이 정확히 한 번씩 들어가야 함 (빠지거나 두 번이면 멈춤)
#   시스템 컬럼(CREATED_BY·CREATED_AT·UPDATED_BY·UPDATED_AT)은 마지막 "시스템 컬럼" 묶음으로 자동
#   칸 내용(타입·이름·키·설명)은 바꾸지 않고 순서와 줄맞춤만 (한글은 2칸으로 셈)
my ($mmdf, $cfgf) = @ARGV;
use File::Spec; my $spec = do File::Spec->rel2abs($cfgf); die "설정: $@ $!" unless ref $spec;
open my $in, '<:encoding(UTF-8)', $mmdf or die; my @l = <$in>; close $in;
my $crlf = grep { /\r\n$/ } @l; s/\r?\n$// for @l;
sub dw { my $s = shift; my $w = 0; $w += (ord($_) > 0x2E80 ? 2 : 1) for split //, $s; $w }
sub pad { my ($s, $w) = @_; my $d = dw($s); $s . ' ' x ($d < $w ? $w - $d : 1) }
my (@out, $t, @cols, $n);
for my $line (@l) {
  if ($line =~ /^    (\S+) \{\s*$/) { $t = $1; @cols = (); push @out, $line; next }
  if ($t && $line =~ /^    \}/) {
    if (my $g = $spec->{$t}) {
      my %by = map { $_->{en} => $_ } @cols; my %used;
      my @groups = (@$g, ['시스템 컬럼', grep { /^(CREATED|UPDATED)_(BY|AT)$/ } map { $_->{en} } @cols]);
      my $first = 1;
      for my $grp (@groups) { my ($name, @ens) = @$grp; next unless @ens;
        push @out, '' unless $first; $first = 0;
        push @out, "        %% ── $name";
        for my $en (@ens) {
          my $c = $by{$en} or die "[$t] 묶음에 적은 칸이 테이블에 없음: $en\n"; die "[$t] 두 번 넣음: $en\n" if $used{$en}++;
          push @out, '        ' . pad($c->{type}, 15) . pad($c->{kn}, 24) . ($c->{keys} ? pad($c->{keys}, 4) : '    ') . $c->{rest};
        } }
      my @miss = grep { !$used{$_->{en}} } @cols; die "[$t] 묶음에서 빠진 칸: " . join(', ', map { $_->{en} } @miss) . "\n" if @miss;
      $n++;
    } else { push @out, map { $_->{raw} } @cols }
    push @out, $line; $t = undef; next;
  }
  if ($t) {
    next if $line =~ /^\s*(%%.*)?$/;   # 예전 묶음 줄·빈 줄은 다시 만듦
    $line =~ /^\s{8}(\S+)\s+(\S+)\s+((?:PK|FK|UK)(?:,\s*(?:PK|FK|UK))*)?\s*("([A-Z_0-9]+).*")\s*$/ or die "[$t] 못 읽는 줄: $line\n";
    push @cols, { type => $1, kn => $2, keys => $3 // '', rest => $4, en => $5, raw => $line }; next;
  }
  push @out, $line;
}
my $eol = $crlf ? "\r\n" : "\n";
open my $o, '>:encoding(UTF-8)', $mmdf or die; print $o join($eol, @out), $eol; close $o;
print "$mmdf: 테이블 ${n}개 묶음\n";

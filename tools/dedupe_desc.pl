use utf8; use strict; binmode STDOUT, ':utf8';
# 칸 설명 정리 (2026-12-02): 맨 앞 "왜" 문장(tools/rename/*.tsv)과 거의 같은 말을 하는 예전 문장을 지움. 규칙 문장(CHECK·트리거·필수 등)은 남김
# 사용법: 프로젝트 폴더에서 perl tools/dedupe_desc.pl   (여러 번 돌려도 같음)
sub slurp { open my $f, '<:encoding(UTF-8)', $_[0] or die; local $/; my $t = <$f>; $t }
sub spew { open my $f, '>:encoding(UTF-8)', $_[0] or die; print $f $_[1] }
my %why; for my $f (glob 'tools/rename/*.tsv') { for (split /\n/, slurp($f)) { s/\r//; next if /^\s*(#|$)/; my ($t, $en, $n, $w) = split /\s*\|\s*/; next unless $w; $w =~ s/\.$//; $w =~ s/"/'/g; $why{"$t|$en"} = $w } }
my %sys = (CREATED_BY => '이 행을 누가 만들었는지 (문제가 생기면 따라가 보려고)', CREATED_AT => '이 행을 언제 만들었는지', UPDATED_BY => '이 행을 마지막으로 누가 고쳤는지', UPDATED_AT => '이 행을 마지막으로 언제 고쳤는지');
sub grams { my $s = shift; $s =~ s/[^가-힣A-Za-z0-9]//g; my %g; $g{substr($s, $_, 2)}++ for 0 .. length($s) - 2; \%g }
sub similar { my ($a, $b) = map { grams($_) } @_; my ($in, $n) = (0, scalar keys %$b); return 0 unless $n; $in += exists $a->{$_} ? 1 : 0 for keys %$b; $in / $n }
my $cut = 0;
for my $f (glob 'mmd/*.mmd') { my $t; my @out;
  for my $l (split /\n/, slurp($f), -1) {
    if ($l =~ /^    (\S+) \{\s*$/) { $t = $1 } elsif ($l =~ /^    \}/) { $t = undef }
    elsif ($t && $l =~ /^(.*"([A-Z_0-9]+) · )(.*)"(\s*)$/) { my ($head, $en, $desc, $tail) = ($1, $2, $3, $4);
      my $w = $why{"$t|$en"} // $sys{$en};
      if ($w) { my $req = $desc =~ s/^\[필수\]\s*// ? '[필수] ' : '';
        if (index($desc, $w) == 0) { my $rest = substr($desc, length $w); $rest =~ s/^\.\s*//;
          # 예전 설명을 문장으로 나눠, 왜 문장과 겹치는 말(두 글자 조각 60% 이상)이고 규칙 표시가 없는 문장은 지움
          my @keep; for my $s (split /(?<=[.)])\s+(?=\S)/, $rest) {
            my $rule = $s =~ /CHECK|트리거|UNIQUE|UQ|FK|-20\d{3}|\(기본값|인덱스/;   # DB가 지키는 규칙 문장은 겹쳐도 남김
            if (!$rule && similar($w, $s) >= 0.6) { $cut++; next } push @keep, $s }
          $desc = $w . (@keep ? '. ' . join(' ', @keep) : '') }
        $desc = $req . $desc; $l = $head . $desc . '"' . $tail } }
    push @out, $l }
  spew($f, join "\n", @out) }
print "겹치는 문장 ${cut}개 지움\n";

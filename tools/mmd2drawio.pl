use utf8; use strict; binmode STDOUT,':utf8'; binmode STDERR,':utf8';
# mmd(묶음 %% ── 줄 포함) → drawio ERD. 사용법: perl tools/mmd2drawio.pl mmd/영역.mmd tools/drawio_cfg/영역.pl > drawio/영역_ERD.drawio
# 2026-12-01: 프로젝트로 옮김 (예전엔 세션 임시 폴더). 선 규칙 (memory: 선이 표를 가로지르지 않게, 선끼리 겹치지 않게)
#   - 표는 칸(col)에 세로로 쌓음. 선으로 잇는 표는 같은 칸이나 바로 옆 칸만 (한 칸 건너뛰면 표를 가로지르므로 멈춤)
#   - 선 = 출발 행 → 표 사이 통로의 자기 차선(세로) → 도착 행. 통로마다 차선을 하나씩 따로 줌
#   - 한 행에서 선이 여러 개 나가거나 들어오면 행 높이 안에서 위아래로 나눠 가로선이 겹치지 않게
#   - 만든 뒤 가로선끼리·세로선끼리 같은 줄에서 겹치는지, 차선이 통로를 넘어 표에 닿는지 검사 → 있으면 높이를 옮겨 다시, 그래도 있으면 멈춤
my ($mmdf,$cfgf)=@ARGV;
sub slurp{open my $f,'<:utf8',shift or die "$!"; local $/; <$f>}
sub esc{my $s=shift; $s=~s/&/&amp;/g; $s=~s/"/&quot;/g; $s=~s/</&lt;/g; $s=~s/>/&gt;/g; $s}
use File::Spec; $cfgf = File::Spec->rel2abs($cfgf);   # do는 현재 폴더를 찾지 않음 → 절대 경로로
my $cfg = do $cfgf; die "cfg: $@ $!" unless ref $cfg; my %cfg=%$cfg;
my $W = 670; my $RH = 22;
my (%T,@order,$t);
for (split /\n/, slurp($mmdf)) {
  s/\r//;
  if (/^    (\S+) \{\s*$/) { $t=$1; push @order,$t; $T{$t}=[]; next }
  if (/^    \}/) { $t=undef; next }
  next unless $t;
  if (/^\s+%% ── (.+?)\s*$/) { push @{$T{$t}}, {g=>$1}; next }
  if (/^\s{8}(\S+)\s+(\S+)\s+((?:PK|FK|UK)(?:,\s*(?:PK|FK|UK))*)?\s*"(([A-Z_0-9]+)(?: · .*)?)"\s*$/) {
    push @{$T{$t}}, {type=>$1, kn=>$2, keys=>($3//''), desc=>$4, en=>$5};
  }
}
my $id=100; my $out=''; my %rowid; my %rowy; my %H; my %pos; my %colof; my %tabley; my %tableh;
my %bc=(PK=>'#2f6b4f',UK=>'#6b5ca5',FK=>'#b5651d'); my %bl=(PK=>'PK',UK=>'UQ',FK=>'FK');
sub badge { join ' ', map { esc(qq{<span style="background:$bc{$_};color:#fff;font-size:9px;font-weight:bold;padding:0 2px;">$bl{$_}</span>}) } split /,\s*/, shift }
my $cell = 'shape=partialRectangle;connectable=0;fillColor=none;top=0;left=0;bottom=0;right=0;overflow=hidden;html=1;whiteSpace=nowrap;';
sub rowsty { my ($fill,$top)=@_; "shape=tableRow;horizontal=0;startSize=0;swimlaneHead=0;swimlaneBody=0;fillColor=$fill;collapsible=0;dropTarget=0;points=[[0,0.5],[1,0.5]];portConstraint=eastwest;top=$top;left=0;right=0;bottom=0;strokeColor=#c7cfd6;" }
for my $tn (@order) {
  my $tc = $cfg{tables}{$tn} or die "설정에 테이블 없음: $tn"; my ($en,$x,$col)=@$tc;
  my $tid="t$id"; $id++; my $y=34; my $rows='';
  for my $r (@{$T{$tn}}) {
    my $rid="r$id"; $id++;
    if ($r->{g}) {
      $rows.=qq{<mxCell id="$rid" value="" style="}.rowsty('#f3f4f6',1).qq{" vertex="1" parent="$tid"><mxGeometry y="$y" width="$W" height="18" as="geometry"/></mxCell>};
      my $cx=0; my $i=0;
      for my $w (40,260,250,120) { $i++; my $v=$i==2?esc("── $r->{g}"):'';
        $rows.=qq{<mxCell id="${rid}_$i" value="$v" style="${cell}align=left;spacingLeft=4;fontSize=10;fontStyle=3;fontColor=#4b5563;" vertex="1" parent="$rid"><mxGeometry x="$cx" width="$w" height="18" as="geometry"><mxRectangle width="$w" height="18" as="alternateBounds"/></mxGeometry></mxCell>}; $cx+=$w }
      $y+=18; next;
    }
    my $sys = $r->{en} =~ /^(CREATED|UPDATED)_(BY|AT)$/; $rowid{"$tn.$r->{kn}"}=$rid; $rowy{"$tn.$r->{kn}"}=$y;   # 시스템 칸 = 영문 이름으로 (2026-12-02)
    $rows.=qq{<mxCell id="$rid" value="" style="}.rowsty('none',0).qq{" vertex="1" parent="$tid"><mxGeometry y="$y" width="$W" height="$RH" as="geometry"/></mxCell>};
    my $b = $r->{keys} ? badge($r->{keys}) : '';
    $rows.=qq{<mxCell id="${rid}_1" value="$b" style="${cell}align=center;" vertex="1" parent="$rid"><mxGeometry x="0" width="40" height="$RH" as="geometry"><mxRectangle width="40" height="$RH" as="alternateBounds"/></mxGeometry></mxCell>};
    my $env = $sys ? $r->{en} : esc("<b>$r->{en}</b>"); my $gc = $sys ? 'fontColor=#9ca3af;' : '';
    $rows.=qq{<mxCell id="${rid}_2" value="$env" style="${cell}align=left;spacingLeft=4;fontFamily=Courier New;fontSize=11;$gc" vertex="1" parent="$rid"><mxGeometry x="40" width="260" height="$RH" as="geometry"><mxRectangle width="260" height="$RH" as="alternateBounds"/></mxGeometry></mxCell>};
    $rows.=qq{<UserObject label="}.esc($r->{kn}).qq{" tooltip="}.esc($r->{desc}).qq{" id="${rid}_3"><mxCell style="${cell}align=left;spacingLeft=4;fontSize=11;$gc" vertex="1" parent="$rid"><mxGeometry x="300" width="250" height="$RH" as="geometry"><mxRectangle width="250" height="$RH" as="alternateBounds"/></mxGeometry></mxCell></UserObject>};
    $rows.=qq{<mxCell id="${rid}_4" value="}.esc($r->{type}).qq{" style="${cell}align=right;spacingRight=6;fontFamily=Courier New;fontSize=10;fontColor=#6b7280;" vertex="1" parent="$rid"><mxGeometry x="550" width="120" height="$RH" as="geometry"><mxRectangle width="120" height="$RH" as="alternateBounds"/></mxGeometry></mxCell>};
    $y+=$RH;
  }
  $H{$tn}=[$tid,$en,$x,$col,$y,$rows];
}
my %cy; my %colx;
for my $tn (@order) {
  my ($tid,$en,$x,$col,$h,$rows)=@{$H{$tn}}; $cy{$col} //= 130; my $ty=$cy{$col}; $cy{$col}+=$h+90;
  $pos{$tn}=$x; $colof{$tn}=$col; $tabley{$tn}=$ty; $tableh{$tn}=$h; $colx{$col}=$x;
  my $title = esc(qq{<b>$en</b>&nbsp; $tn&nbsp;&nbsp;<span style="font-size:10px;color:#6b7280">$cfg{area}</span>});
  $out.=qq{<mxCell id="$tid" value="$title" style="shape=table;startSize=34;container=1;collapsible=1;childLayout=tableLayout;fixedRows=1;rowLines=0;fontStyle=0;align=left;spacingLeft=8;resizeLast=1;html=1;fillColor=#e3e9ee;strokeColor=#8a99a8;fontSize=13;" vertex="1" parent="1"><mxGeometry x="$x" y="$ty" width="$W" height="$h" as="geometry"/></mxCell>$rows};
}
# ── 선 배치: 출발·도착 쪽, 통로, 차선
my @E; my %lane; my %slots;   # slots{"행|쪽"} = [선 번호...]
for my $ed (@{$cfg{edges}}) {
  my ($from,$to,$label,$must)=@$ed; my ($ft)=split /\./,$from; my ($tt)=split /\./,$to;
  $rowid{$from} or die "선 시작 행 없음: $from"; $rowid{$to} or die "선 끝 행 없음: $to";
  abs($colof{$ft} - $colof{$tt}) <= 1 or die "선이 칸을 건너뜀 (표를 가로지름): $from → $to (칸 $colof{$ft} → $colof{$tt}). 설정에서 표 칸을 옮기세요\n";
  my ($ex,$nx,$gap);
  if ($pos{$tt} > $pos{$ft}) { ($ex,$nx,$gap)=(1,0,$pos{$ft}+$W) }
  elsif ($pos{$tt} < $pos{$ft}) { ($ex,$nx,$gap)=(0,1,$pos{$tt}+$W) }
  else { ($ex,$nx,$gap)=(1,1,$pos{$ft}+$W) }
  my $k = $lane{$gap}++; my $lx = $gap + 40 + 34*$k;
  my $e = {from=>$from,to=>$to,ft=>$ft,tt=>$tt,label=>$label,must=>$must,ex=>$ex,nx=>$nx,lx=>$lx,gap=>$gap};
  push @E, $e; push @{$slots{"$from|$ex"}}, [$e,'s']; push @{$slots{"$to|$nx"}}, [$e,'d'];
}
# 한 행·한 쪽에 선이 n개면 행 가운데부터 아래로 8px씩 표 테두리를 따라 벌림 (행 22px 안에서 나누면 간격이 4px도 안 돼 겹쳐 보임)
#   exitY·entryY는 행 높이 기준 비율이라 1을 넘으면 그 아래 행 높이의 표 테두리 (같은 x)
for my $k (keys %slots) { my @s = @{$slots{$k}}; my $i = 0;
  for (@s) { my ($e,$w)=@$_; $e->{$w eq 's' ? 'fy' : 'ty'} = sprintf('%.3f', 0.5 + 8*$i/$RH); $i++ } }
sub absy { my ($key,$f)=@_; my ($tn)=split /\./,$key; $tabley{$tn} + $rowy{$key} + $f*$RH }
sub segs { my $e=shift; my $sx = $e->{ex} ? $pos{$e->{ft}}+$W : $pos{$e->{ft}}; my $dx = $e->{nx} ? $pos{$e->{tt}}+$W : $pos{$e->{tt}};
  my $ys = absy($e->{from},$e->{fy}); my $yd = absy($e->{to},$e->{ty});
  return ([h=>$ys,$sx,$e->{lx}], [v=>$e->{lx},$ys,$yd], [h=>$yd,$e->{lx},$dx]) }
sub ovl { my ($a1,$a2,$b1,$b2)=@_; ($a1,$a2)=sort {$a<=>$b} ($a1,$a2); ($b1,$b2)=sort {$a<=>$b} ($b1,$b2); my $lo = $a1>$b1?$a1:$b1; my $hi = $a2<$b2?$a2:$b2; $hi - $lo > 1 }
sub conflicts { my @c;
  for my $i (0..$#E) { for my $j ($i+1..$#E) { for my $p (segs($E[$i])) { for my $q (segs($E[$j])) {
    next unless $p->[0] eq $q->[0] && abs($p->[1]-$q->[1]) < 4;
    push @c, [$i,$j,$p->[0],$p->[1]] if ovl($p->[2],$p->[3],$q->[2],$q->[3]) } } } }
  @c }
# 겹치면 나중 선의 끝 높이를 같은 행 안에서 옮겨 봄
my $try = 0;
while (my @c = conflicts()) {
  last if ++$try > 60;
  my ($i,$j,$kind,$y) = @{$c[0]}; my $e = $E[$j];
  if ($kind eq 'h') { my $w = abs(absy($e->{from},$e->{fy}) - $y) < 4 ? 'fy' : 'ty'; my $v = $e->{$w}; $e->{$w} = $v >= 0.5 ? $v - 0.27 : $v + 0.27; $e->{$w} = 0.5 if $e->{$w} < 0.1 || $e->{$w} > 0.9 }
  else { $e->{lx} += 17 }
}
my @left = conflicts();
die "선 겹침이 남음: " . join('; ', map { "$E[$_->[0]]{from}→$E[$_->[0]]{to} / $E[$_->[1]]{from}→$E[$_->[1]]{to}" } @left) . "\n" if @left;
# 차선이 통로를 넘어 다음 칸 표에 닿는지
my @cols = sort { $a <=> $b } values %colx;
for my $e (@E) { my ($next) = grep { $_ > $e->{gap} } @cols; die "통로가 좁음: $e->{from} → $e->{to} 차선 x=$e->{lx}, 다음 칸 x=$next\n" if defined $next && $e->{lx} > $next - 20 }
# 가로선이 다른 표를 지나가는지 (출발·도착 표 빼고)
for my $e (@E) { for my $s (grep { $_->[0] eq 'h' } segs($e)) { my ($y,$x1,$x2) = @$s[1..3]; ($x1,$x2) = sort {$a<=>$b} ($x1,$x2);
  for my $tn (@order) { next if $tn eq $e->{ft} || $tn eq $e->{tt};
    die "선이 표를 지나감: $e->{from} → $e->{to} ($tn)\n" if $y > $tabley{$tn} && $y < $tabley{$tn}+$tableh{$tn} && ovl($x1+1,$x2-1,$pos{$tn},$pos{$tn}+$W) } } }
my $n=0;
for my $e (@E) {
  my $st = $e->{must} ? 'startArrow=ERmandOne;' : 'startArrow=ERzeroToOne;dashed=1;';
  my $ys = absy($e->{from},$e->{fy}); my $yd = absy($e->{to},$e->{ty});
  $out.=qq{<mxCell id="e$n" value="}.esc($e->{label}).qq{" style="edgeStyle=orthogonalEdgeStyle;rounded=1;jumpStyle=arc;jumpSize=8;html=1;fontSize=9;fontColor=#374151;labelBackgroundColor=#ffffff;strokeColor=#222222;endArrow=ERzeroToMany;endFill=0;startFill=0;${st}exitX=$e->{ex};exitY=$e->{fy};exitDx=0;exitDy=0;entryX=$e->{nx};entryY=$e->{ty};entryDx=0;entryDy=0;" edge="1" parent="1" source="$rowid{$e->{from}}" target="$rowid{$e->{to}}"><mxGeometry relative="1" as="geometry"><Array as="points"><mxPoint x="$e->{lx}" y="$ys"/><mxPoint x="$e->{lx}" y="$yd"/></Array></mxGeometry></mxCell>};
  $n++;
}
my $head = qq{<mxCell id="title" value="}.esc(qq{<b style="font-size:22px">$cfg{title}</b><br><span style="font-size:12px;color:#4b5563">$cfg{sub}</span>}).qq{" style="text;html=1;align=left;verticalAlign=top;whiteSpace=wrap;" vertex="1" parent="1"><mxGeometry x="40" y="10" width="2400" height="60" as="geometry"/></mxCell>}
 .qq{<mxCell id="legend" value="}.esc($cfg{legend}).qq{" style="text;html=1;align=left;fontSize=11;fontColor=#374151;strokeColor=#d1d5db;rounded=1;spacingLeft=8;" vertex="1" parent="1"><mxGeometry x="40" y="74" width="2400" height="26" as="geometry"/></mxCell>};
print qq{<mxfile host="app.diagrams.net"><diagram name="}.esc($cfg{title}).qq{" id="erd"><mxGraphModel dx="1600" dy="1000" grid="1" gridSize="10" guides="1" tooltips="1" connect="1" arrows="1" fold="1" page="0" pageScale="1" pageWidth="2000" pageHeight="1400" math="0" shadow="0"><root><mxCell id="0"/><mxCell id="1" parent="0"/>$head$out</root></mxGraphModel></diagram></mxfile>};
print STDERR "tables=".scalar(@order)." rows=".scalar(keys %rowid)." edges=$n overlap_fix=".($try>0?$try-1:0)."\n";

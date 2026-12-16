package Xplot::Objects::Shapes;
use strict; use warnings;
use Xplot::Typography;
use Xplot::Axis qw(fmt is_num);
sub e { Xplot::SVG::esc($_[0]) }
sub num { my ($v,$name)=@_; die "Invalid $name" unless is_num($v); return 0+$v }
# A full ellipse needs two arcs. Separate closed subpaths avoid a radial
# stroke at the join and opposite winding leaves the centre transparent.
sub sector {
 my ($x,$y,$rx,$ry,$inner,$a,$b)=@_;
 my $pi=atan2(0,-1);
 my $full=abs($b-$a)>=2*$pi-1e-10;
 my $point=sub {my ($r,$t)=@_;return fmt($x+$rx*$r*cos($t)).' '.fmt($y+$ry*$r*sin($t))};
 my $arc=sub {
  my ($r,$from,$to)=@_;
  my $cmd=' A '.fmt($rx*$r).' '.fmt($ry*$r).' 0 0 '.($to>$from?1:0).' ';
  return (abs($to-$from)>$pi?$cmd.$point->($r,($from+$to)/2):'').$cmd.$point->($r,$to);
 };
 my $d='M '.$point->(1,$a).$arc->(1,$a,$b);
 if ($inner) {
  $d.=($full?' Z M ':' L ').$point->($inner,$b).$arc->($inner,$b,$a);
 } elsif (!$full) { $d.=' L '.fmt($x).' '.fmt($y) }
 return $d.' Z';
}

sub polar_stops {
 my ($g)=@_;
 die 'Invalid polar scope' unless ($g->{scope}//'element') =~ /\A(element|object)\z/;
 die 'Invalid polar stops' unless ref($g->{stops}) eq 'ARRAY' && @{$g->{stops}}>=2;
 my @stops;
 for (@{$g->{stops}}) {
  my ($at,$color,$opacity)=@$_;
  die 'Invalid polar stop' unless is_num($at) && $at>=0 && $at<=1 && (!@stops || $at>=$stops[-1][0]);
  $opacity//=1;
  die 'Invalid stop opacity' unless is_num($opacity) && $opacity>=0 && $opacity<=1;
  $opacity=0 if $color =~ /^(transparent|none)$/;
  $color='#fff' if $color eq 'white';
  $color='#000' if $color =~ /^(black|transparent|none)$/;
  $color =~ s/^#(.)(.)(.)$/#$1$1$2$2$3$3/;
  die 'Invalid polar color' unless $color =~ /\A#[a-fA-F0-9]{6}\z/;
  push @stops,[$at,(map {hex} $color =~ /([a-fA-F0-9]{2})/g),$opacity];
 }
 return @stops;
}

sub polar_fill {
 my ($g,$id,$path,$geom,$a,$span,$from,$fraction,$opacity)=@_;
 my @stops=polar_stops($g);
 my $object=($g->{scope}//'element') eq 'object';
 my $radius=$geom->[2]>$geom->[3]?$geom->[2]:$geom->[3];
 my $n=1+int(abs($span)*($radius/3+5));
 $n=256 if $n>256;
 my $clip=$id.'-polar-'.++$Xplot::SVG::GRAD_SEQUENCE;
 my @out=('<defs><clipPath id="'.$clip.'"><path d="'.$path.'"/></clipPath></defs>',
          '<g clip-path="url(#'.$clip.')" shape-rendering="crispEdges">');
 # Adjacent edges use identical endpoints. Clip the oversized fan once
 # to antialias the curved boundaries without compositing adjacent slices.
 my $j=0;
 for my $i (0..$n-1) {
  my $u=($i+.5)/$n;
  $u=$from+$fraction*$u if $object;
  ++$j while $j<$#stops && $stops[$j+1][0]<=$u;
  my $lo=$stops[$j]; my $hi=$stops[$j+1]//$lo;
  my $k=$u<=$lo->[0] || $lo==$hi ? 0 : ($u-$lo->[0])/($hi->[0]-$lo->[0]);
  my @rgba=map {$lo->[$_]+$k*($hi->[$_]-$lo->[$_])} 1..4;
  my $color=sprintf('#%02x%02x%02x',map {int($_+.5)} @rgba[0..2]);
  my ($x,$y,$rx,$ry)=@$geom;
  my $d=sector($x,$y,$rx+2,$ry+2,0,$a+$span*$i/$n,$a+$span*($i+1)/$n);
  push @out,'<path d="'.$d.'" fill="'.$color.'" fill-opacity="'.fmt($opacity*$rgba[3]).'"/>';
 }
 return (@out,'</g>');
}

sub render {
 my ($o,$x,$y,$id,$grid)=@_; my $t=$o->{type}; my $s=$o->{style}//{};
 my $w=num($o->{width}//100,'width'); my $h=num($o->{height}//($t =~ /^(pie|ring)$/?$w:100),'height'); die 'Invalid object dimensions' unless $w>0 && $h>0;
 ($x,$y)=Xplot::Typography::anchor($o,$x,$y,$w,$h);
 my $three=($o->{three_d}//'true') =~ /^(?:true|1)$/i; my $horizontal=($o->{orientation}//'vertical') eq 'horizontal'; die 'Invalid orientation' unless ($o->{orientation}//'vertical') =~ /^(vertical|horizontal)$/;
 my @seg; my $partial=!exists $o->{segments}; die 'Use either segments or z/zmax' if !$partial && (exists($o->{z}) || exists($o->{zmax}));
 if (!$partial) {die 'Invalid segments' unless ref($o->{segments}) eq 'ARRAY' && @{$o->{segments}}; @seg=map {die 'Invalid segment' unless ref($_) eq 'HASH'; [num($_->{z},'segment z'),$_->{style}{fill}//$_->{fill}//$_->{color}//$s->{fill}//'#4682b4',$_->{text},Xplot::Typography::merge($s,$_->{style}),$_->{text_position}//$o->{text_position}//'auto']} @{$o->{segments}};}
 else {my $z=num($o->{z},'z');my $max=num($o->{zmax},'zmax');die 'Invalid fill range' unless $max>0 && $z>=0 && $z<=$max; @seg=([$z,$s->{fill}//'#4682b4',undef],[$max-$z,$o->{empty_fill}//'none',undef]);}
 my $sum=0; for (@seg){die 'Negative segment' if $_->[0]<0;$sum+=$_->[0]} die 'Empty segments' unless $sum>0;
 my @out; my $edge=' stroke="'.e($s->{stroke}//$grid).'" stroke-width="'.fmt($s->{width}//1).'"'; my $op=' fill-opacity="'.fmt($s->{fill_opacity}//1).'"';
 my $outside_color=sub {my ($st,$paint)=@_;return $st->{text_fill_outside} if defined $st->{text_fill_outside};if(ref($paint) eq 'HASH'){return $paint->{color}//'currentColor' if ($paint->{type}//'') eq 'hatch';my @st=sort {abs($a->[0]-.5)<=>abs($b->[0]-.5)} @{$paint->{stops}};return $st[0][1];}return $paint;};
 my $position=exists $o->{title_position} ? $o->{title_position} : 'top';
 die 'Invalid title_position' unless defined($position) && !ref($position) && $position =~ /\A(?:top|bottom|left|right|center)\z/;
 my $gap=num(exists($o->{title_gap}) ? $o->{title_gap} : 4,'title_gap');
 die 'Invalid title_gap' if $gap<0;
 # The shape dimensions already include the cylinder caps and pie depth.
 my ($left,$right,$top,$bottom)=($x-$w/2,$x+$w/2,$y-$h/2,$y+$h/2);
 my $label=sub {my ($a,$b,$txt,$st,$anchor)=@_;return unless defined $txt;$st//=$s;
  if (defined $o->{title}) {
   my $half=Xplot::Typography::size($st,12)/2;
   my $width=Xplot::Typography::width($st,$txt,12);
   my $start=$a-($anchor && $anchor eq 'end' ? $width : $anchor && $anchor eq 'start' ? 0 : $width/2);
   $top=$b-$half if $b-$half<$top;
   $bottom=$b+$half if $b+$half>$bottom;
   $left=$start if $start<$left;
   $right=$start+$width if $start+$width>$right;
  }
  push @out,'<text x="'.fmt($a).'" y="'.fmt($b).'" text-anchor="'.($anchor//'middle').'" dominant-baseline="central" '.Xplot::Typography::attrs($st,12,'currentColor').'>'.e($txt).'</text>';};
 my $f=0; my @labels;
 if ($t eq 'cylinder') {
  my ($breadth,$length)= $horizontal?($h,$w):($w,$h); my $r=$breadth/2;my $d=$three?($breadth*.12):0; $d=$length/4 if $d>$length/4;my $l=$length-2*$d;
  push @out,'<g transform="translate('.fmt($x).' '.fmt($y).')'.($horizontal?' rotate(90)':'').'">';
  for my $p (@seg) {my $a=$length/2-$d-$l*$f;my $b=$a-$l*$p->[0]/$sum;$f+=$p->[0]/$sum;next if $p->[0]==0;my ($paint,$def)=Xplot::SVG::gradient($p->[1],$id,undef,$horizontal?90:0);push @out,$def if $def;
   if ($three) {my $path=join(' ', 'M',-$r,$b,'A',$r,$d,0,0,0,$r,$b,'L',$r,$a,'A',$r,$d,0,0,1,-$r,$a,'Z');push @out,'<path d="'.$path.'" fill="'.e($paint).'"'.$edge.$op.'/>';push @out,'<ellipse cx="0" cy="'.fmt($b).'" rx="'.fmt($r).'" ry="'.fmt($d).'" fill="'.e($paint).'"'.$edge.$op.'/>';push @out,'<ellipse cx="0" cy="'.fmt($b).'" rx="'.fmt($r).'" ry="'.fmt($d).'" fill="white" fill-opacity="0.25"/>' if $paint ne 'none';}
   else {push @out,'<rect x="'.fmt(-$r).'" y="'.fmt($b).'" width="'.fmt($breadth).'" height="'.fmt($a-$b).'" fill="'.e($paint).'"'.$edge.$op.'/>';}
   push @labels,[0,($a+$b)/2,$p->[2],$p->[3],$p->[1],$a-$b,$p->[4]];
  } if($three){my $a=$length/2-$d;my $b=-$length/2+$d;push @out,'<path d="M '.fmt(-$r).' '.fmt($b).' L '.fmt(-$r).' '.fmt($a).' A '.fmt($r).' '.fmt($d).' 0 0 0 '.fmt($r).' '.fmt($a).' L '.fmt($r).' '.fmt($b).'" fill="none"'.$edge.'/>';} push @out,'</g>'; if ($partial){my $q=$seg[0][0]/$sum;my $v=$length/2-$d-$l*($q>.5?$q/2:($q+1)/2);my $st={%$s};$st->{text_fill}=$outside_color->($st,$seg[0][1]) if $q<=.5;@labels=([0,$v,$o->{text},$st,$seg[0][1],$l*($q>.5?$q:1-$q),$o->{text_position}//'inside']);}
  my $alternate=0;my %last;for my $p (@labels){next unless defined $p->[2];my ($lx,$ly)=($x+($horizontal?-$p->[1]:$p->[0]),$y+($horizontal?$p->[0]:$p->[1]));my $st=$p->[3]//$s;my $fs=Xplot::Typography::size($st,12);my $tw=Xplot::Typography::width($st,$p->[2],12);my $pos=$p->[6]//'auto';die 'Invalid text_position' unless $pos =~ /^(auto|inside|outside|top|bottom|left|right)$/;my $fits=$horizontal?($tw+4<=$p->[5] && $fs+4<=$h):($fs+4<=$p->[5] && $tw+4<=$w);my $anchor='middle';if($pos eq 'outside'||($pos eq 'auto'&&!$fits)){$pos=$horizontal?($alternate++%2?'bottom':'top'):($alternate++%2?'right':'left');}if($pos =~ /^(top|bottom|left|right)$/){$st={%$st,text_fill=>$outside_color->($st,$p->[4])};if($pos eq 'top'||$pos eq 'bottom'){$ly=$y+($pos eq 'top'?-1:1)*($h/2+$fs*.8+3);if(defined $last{$pos} && $lx-$tw/2<$last{$pos}){$lx=$last{$pos}+$tw/2+3;}$last{$pos}=$lx+$tw/2;}else{$lx=$x+($pos eq 'left'?-1:1)*($w/2+4);$anchor=$pos eq 'left'?'end':'start';if(defined $last{$pos} && $ly+$fs/2>$last{$pos}){$ly=$last{$pos}-$fs/2-3;}$last{$pos}=$ly-$fs/2;}}$label->($lx,$ly,$p->[2],$st,$anchor);}

 } elsif ($t eq 'ring' || grep {ref($_->[1]) eq 'HASH' && ($_->[1]{type}//'') eq 'polar'} @seg) {
  my $ring=$t eq 'ring';
  my $inner=$ring?num($o->{inner_radius}//70,'inner_radius'):0;
  my $outer=$ring?num($o->{outer_radius}//100,'outer_radius'):100;
  die 'Invalid ring radii' unless 0<=$inner && $inner<$outer && $outer<=100;
  my $pi=atan2(0,-1);
  my $start=(num($o->{start_angle}//0,'start_angle')-90)*$pi/180;
  my $sweep=num($o->{sweep_angle}//360,'sweep_angle')*$pi/180;
  die 'Invalid sweep_angle' unless abs($sweep)>0 && abs($sweep)<=2*$pi;
  my ($rx,$ry)=($w*$outer/200,$h*$outer/200);
  my @geom=($x,$y,$rx,$ry);
  my @edges;
  for my $i (0..$#seg) {
   my ($z,$fill,$txt,$st,$pos)=@{$seg[$i]};
   next unless $z;
   my $q=$z/$sum;
   my $a=$start+$sweep*$f;
   my $span=$sweep*$q;
   my $path=sector(@geom,$inner/$outer,$a,$a+$span);
   my $opacity=$partial ? 1 : ($o->{segments}[$i]{style}{fill_opacity}//1);
   die 'Invalid segment opacity' unless is_num($opacity) && $opacity>=0 && $opacity<=1;
   $opacity*=num($s->{fill_opacity}//1,'fill_opacity');
   if (ref($fill) eq 'HASH' && ($fill->{type}//'') eq 'polar') {
    push @out,polar_fill($fill,$id,$path,\@geom,$a,$span,$f,$q,$opacity);
   } else {
    my ($paint,$def)=Xplot::SVG::gradient($fill,$id,\@geom);
    push @out,$def if $def;
    push @out,'<path d="'.$path.'" fill="'.e($paint).'" fill-opacity="'.fmt($opacity).'"/>';
   }
   push @edges,'<path d="'.$path.'" fill="none"'.$edge.'/>';
   $f+=$q;
   ($txt,$st,$pos)=($o->{text},$s,$o->{text_position}) if $partial && $i==($seg[0][0]?0:1);
   next unless defined $txt;
   my $m=$a+$span/2;
   my $r=(1+$inner/$outer)/2;
   my $min=$rx<$ry?$rx:$ry;
   my $fs=Xplot::Typography::size($st,12);
   my $tw=Xplot::Typography::width($st,$txt,12);
   $pos//='auto';
   if ($pos eq 'outside' || ($pos eq 'auto' && ($tw+4>$min*$r*abs($span) || $fs+2>$min*(1-$inner/$outer)))) {
    $r=1+($fs+4)/$min;
    $st={%$st,text_fill=>$outside_color->($st,$fill)};
   }
   push @labels,[$x+$rx*$r*cos($m),$y+$ry*$r*sin($m),$txt,$st,
     $r<=1 || abs(cos($m))<.25?'middle':cos($m)>0?'start':'end'];
  }
  push @out,@edges;
  $label->(@$_) for @labels;
 } else {
  my $rx=$w/2;my $depth=$three?$h*.15:0;my $ry=($h-$depth)/2;my $cy=$y-$depth/2;my $pi=atan2(0,-1);my @paths;
  for my $p (@seg){my $a=2*$pi*$f-$pi/2;my $q=$p->[0]/$sum;$f+=$q;next unless $q;my $b=$a+2*$pi*$q;my ($paint,$def)=Xplot::SVG::gradient($p->[1],$id,[$x,$cy,$rx,$ry]);push @out,$def if $def;# Keep hatch coordinates fixed while extruding a transparent segment.
   my $path_at=sub {
    my $center=$cy+shift;
    my $path='M '.fmt($x).' '.fmt($center).' L '.fmt($x+$rx*cos($a)).' '.fmt($center+$ry*sin($a));
    for my $end ($q>.5?($a+($b-$a)/2,$b):($b)) {
     $path.=' A '.fmt($rx).' '.fmt($ry).' 0 0 1 '.fmt($x+$rx*cos($end)).' '.fmt($center+$ry*sin($end));
    }
    return $path.' Z';
   };
   my $hatch=ref($p->[1]) eq 'HASH' && ($p->[1]{type}//'') eq 'hatch';
   push @paths,[$path_at->(0),$paint,$hatch ? $path_at : undef];
   my $m=($a+$b)/2;push @labels,[$x+.55*$rx*cos($m),$cy+.55*$ry*sin($m),$partial?undef:$p->[2],$p->[3]//$s,$p->[4],$p->[1]];}
  if ($three) {
   for my $i (0..12) {
    my $dy=$depth*(12-$i)/12;
    for my $item (@paths) {
     my ($path,$paint,$path_at)=@$item;
     my $transform=$path_at ? '' : ' transform="translate(0 '.fmt($dy).')"';
     $path=$path_at->($dy) if $path_at;
     push @out,'<path'.$transform.' d="'.$path.'" fill="'.e($paint).'" stroke="none"'.$op.'/>';
    }
   }
  }
  if($three){push @out,'<path class="xplot-pie-bottom" d="M '.fmt($x-$rx).' '.fmt($cy).' v '.fmt($depth).' A '.fmt($rx).' '.fmt($ry).' 0 0 0 '.fmt($x+$rx).' '.fmt($cy+$depth).' v '.fmt(-$depth).'" fill="none"'.$edge.'/>';}
  for (@paths){push @out,'<path d="'.$_->[0].'" fill="'.e($_->[1]).'"'.$edge.$op.'/>'; } if($partial){my $q=$seg[0][0]/$sum;my $m=2*$pi*($q>.5?$q/2:($q+1)/2)-$pi/2;my $st={%$s};$st->{text_fill}=$outside_color->($st,$seg[0][1]) if $q<=.5;@labels=([$x+.55*$rx*cos($m),$cy+.55*$ry*sin($m),$o->{text},$st,$o->{text_position},$seg[0][1]]);}
  for my $p (@labels) {
   my ($lx,$ly,$txt,$st,$pos,$paint)=@$p;
   next unless defined $txt;
   $pos//='inside';
   my $anchor='middle';
   if ($pos eq 'outside') {
    $pos=abs($lx-$x)/$rx>abs($ly-$cy)/$ry
      ? ($lx<$x?'left':'right') : ($ly<$cy?'top':'bottom');
   }
   if ($pos =~ /^(top|bottom|left|right)$/) {
    $st={%$st,text_fill=>$outside_color->($st,$paint)};
    my $gap=4+Xplot::Typography::size($st,12)/2;
    $ly=$y-$h/2-$gap if $pos eq 'top';
    $ly=$y+$h/2+$gap if $pos eq 'bottom';
    ($lx,$anchor)=($x-$rx-4,'end') if $pos eq 'left';
    ($lx,$anchor)=($x+$rx+4,'start') if $pos eq 'right';
   }
   $label->($lx,$ly,$txt,$st,$anchor);
  }
 }
 if (defined $o->{title} && length $o->{title}) {
  die 'Invalid object title' if ref $o->{title};
  my $fs=Xplot::Typography::size($s,12);
  my ($tx,$ty,$anchor)=($x,$y,'middle');
  $ty=$top-$fs/2-$gap if $position eq 'top';
  $ty=$bottom+$fs/2+$gap if $position eq 'bottom';
  ($tx,$anchor)=($left-$gap,'end') if $position eq 'left';
  ($tx,$anchor)=($right+$gap,'start') if $position eq 'right';
  $label->($tx,$ty,$o->{title},$s,$anchor);
 }
 return @out;
}
1;

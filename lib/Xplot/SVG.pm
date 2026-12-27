########################################################################################
#
# SVG.pm
#
# FHEM module for Xplot
#
# Prof. Dr. Peter A. Henning and ChatGPT
#
# $Id: SVG.pm 2026-11-22 pahenning $
#
########################################################################################

package Xplot::SVG;
use Xplot::Typography;
use Xplot::Objects::Shapes;
use Xplot::Objects::Media;
our $CLIP_SEQUENCE = 0;
use strict; use warnings; use utf8;
use Xplot::Axis qw(is_num fmt subticks calendar_period);
use Xplot::Coordinates qw(map_x map_y);
#-----------------------------------------------
# Escape XML text
sub esc {
  my $s = defined($_[0]) ? $_[0] : '';
  $s =~ s/[\x00-\x08\x0B\x0C\x0E-\x1F]/\x{FFFD}/g;
  $s =~ s/&/&amp;/g;
  $s =~ s/</&lt;/g;
  $s =~ s/>/&gt;/g;
  $s =~ s/"/&quot;/g;
  $s =~ s/'/&apos;/g;
  # ASCII-only XML output: protect Unicode text from later encoding mismatches.
  $s =~ s/([^\x00-\x7F])/sprintf('&#x%X;', ord($1))/ge;
  return $s;
}
#-----------------------------------------------
# Inline SVG styles
sub inline_styles {
 my ($svg)=@_;
 $svg =~ s{<([A-Za-z][A-Za-z0-9]*)(\s[^<>]*?)?(/?)>}{
   my ($tag,$attrs,$close)=($1,$2//'',$3);
   my @css;
   while ($attrs =~ /\s(fill|stroke|stroke-width|stroke-dasharray|fill-opacity|stroke-opacity|stop-color|stop-opacity|opacity|font-family|font-size|font-weight|font-style|text-anchor|dominant-baseline)="([^"]*)"/g) {
     push @css, "$1:$2";
   }
   '<'.$tag.$attrs.(@css ? ' style="'.join(';',@css).';"' : '').$close.'>';
 }ge;
 return $svg;
}
#-----------------------------------------------
# Format SVG attributes
sub attr {
 my ($o)=@_; my $s=$o->{style}//{}; my $color=$s->{stroke}//'#0066aa';
 die 'Invalid stroke color' unless $color =~ /\A(?:#[0-9a-fA-F]{3}(?:[0-9a-fA-F]{3})?|[a-zA-Z]+)\z/;
 my $width=$s->{width}//2; die 'Invalid stroke width' unless is_num($width)&&$width>=0;
 my $dash=$s->{dash}//'solid'; my %d=(solid=>'',dashed=>'6 4',dotted=>'2 4',longdash=>'12 5',shortdash=>'3 3',dashdot=>'8 3 2 3',longdashdot=>'12 4 2 4',dashdotdot=>'8 3 2 3 2 3'); die 'Invalid dash' unless exists $d{$dash};
 return ('stroke="'.esc($color).'" stroke-width="'.fmt($width).'"'.($d{$dash}?' stroke-dasharray="'.$d{$dash}.'"':''),$color);
}
sub _bar_spans {
   my ($rows,$ix,$sx,$log)=@_;
   my %bar_span;
   my %seen;
   my @xs=sort {$a <=> $b} grep {
    is_num($_) && (!$log || $_>0) && !$seen{0+$_}++
   } map {$_->[$ix]} grep {ref($_) eq 'ARRAY'} @$rows;
   my @px=map {$sx->($_)} @xs;
   for my $i (0..$#xs) {
    my $prev=$i ? $px[$i]-$px[$i-1] : undef;
    my $next=$i<$#xs ? $px[$i+1]-$px[$i] : undef;
    $bar_span{0+$xs[$i]}=[$prev//$next//5,$next//$prev//5];
   }
   return %bar_span;
}

# Boundary between consecutive step samples.
#-----------------------------------------------
# Determine a bar interval boundary
sub interval_boundary {
 my ($a,$b,$align)=@_;
 return $align eq 'left' ? $b : $align eq 'right' ? $a : ($a+$b)/2;
}
#-----------------------------------------------
# Determine bar fill styling
our $GRAD_SEQUENCE=0;
sub object_dimensions {my ($o,$pw,$ph)=@_;my $mode=$o->{size}//'absolute';die 'Invalid size mode' unless $mode =~ /^(absolute|relative)$/;my $w=$o->{width}//100;my $h=$o->{height}//($o->{type} =~ /^(pie|ring)$/?$w:100);die 'Missing media dimensions' if $o->{type} =~ /^(image|video)$/ && (!defined($o->{width})||!defined($o->{height}));if($mode eq 'relative'){die 'Invalid relative dimensions' unless is_num($w)&&is_num($h)&&$w>0&&$h>0&&$w<=1&&$h<=1;($w,$h)=($w*$pw,$h*$ph);}return ($w,$h);}
sub _pattern {
 my ($fill,$prefix,$rotation)=@_;
 require Xplot::Theme;
 my $p=Xplot::Theme::hatch($fill,'currentColor');
 my $id=$prefix.'-hatch-'.++$GRAD_SEQUENCE;
 my $size=0+$p->{spacing};
 my $mid=$size/2;
 my $angle=-$p->{angle}-($rotation//0);
 my $tile=qq{width="$size" height="$size"};
 my $svg=qq{<defs><pattern id="$id" patternUnits="userSpaceOnUse" $tile patternTransform="rotate($angle)">};
 $svg.='<rect '.$tile.' fill="'.esc($p->{background}).'"/>' if $p->{background} ne 'none';
 my $path="M0 $mid H$size";
 $path.=" M$mid 0 V$size" if $p->{cross};
 $svg.='<path d="'.$path.'" fill="none" stroke="'.esc($p->{color}).'" stroke-width="'.esc($p->{width}).'"/></pattern></defs>';
 return ("url(#$id)",$svg);
}

sub gradient {
 my ($g,$prefix,$geometry)=@_; return ($g,'') unless ref $g;
 return _pattern($g,$prefix,$_[3]) if ref($g) eq 'HASH' && ($g->{type}//'') eq 'hatch';
 die 'Invalid gradient' unless ref($g) eq 'HASH' && ref($g->{stops}) eq 'ARRAY' && @{$g->{stops}}>=2;
 my $type=$g->{type}//'linear'; die 'Invalid gradient type' unless $type =~ /^(linear|radial)$/;
 my $id=$prefix.'-gradient-'.++$GRAD_SEQUENCE; my $tag=$type.'Gradient';
 my %dir=(right=>'x1="0%" y1="0%" x2="100%" y2="0%"',left=>'x1="100%" y1="0%" x2="0%" y2="0%"',down=>'x1="0%" y1="0%" x2="0%" y2="100%"',up=>'x1="0%" y1="100%" x2="0%" y2="0%"');
 my $a=$type eq 'linear'?($dir{$g->{direction}//'down'}//die 'Invalid gradient direction'):'';
 if ($type eq 'radial' && $geometry && ($g->{scope}//'element') eq 'object') {my ($cx,$cy,$rx,$ry)=@$geometry;$a='gradientUnits="userSpaceOnUse" cx="0" cy="0" r="1" gradientTransform="translate('.fmt($cx).' '.fmt($cy).') scale('.fmt($rx).' '.fmt($ry).')"';}
 my $s='<defs><'.$tag.' id="'.$id.'" '.$a.'>'; my $last=-1;
 for my $stop (@{$g->{stops}}) {die 'Invalid gradient stop' unless ref($stop) eq 'ARRAY' && @$stop>=2 && is_num($stop->[0]) && $stop->[0]>=$last && $stop->[0]>=0 && $stop->[0]<=1 && $stop->[1]=~/^(?:#[0-9a-fA-F]{3}(?:[0-9a-fA-F]{3})?|[a-zA-Z]+)$/; $last=$stop->[0];my $op=$stop->[2]//1;die 'Invalid stop opacity' unless is_num($op)&&$op>=0&&$op<=1;$s.='<stop offset="'.fmt($last*100).'%" stop-color="'.esc($stop->[1]).'" stop-opacity="'.fmt($op).'"/>';}
 return ('url(#'.$id.')',$s.'</'.$tag.'></defs>');
}
sub point_symbol {
 my ($pt,$shape,$size,$color,$a)=@_; my @out;
     my ($x,$y)=@$pt; my $q=fmt($size);
     if ($shape eq 'circle') { push @out,'<circle cx="'.fmt($x).'" cy="'.fmt($y).'" r="'.$q.'" fill="'.esc($color).'"/>'; return @out }
     my $points;
     if ($shape eq 'square') { push @out,'<rect x="'.fmt($x-$size).'" y="'.fmt($y-$size).'" width="'.fmt(2*$size).'" height="'.fmt(2*$size).'" fill="'.esc($color).'"/>'; return @out }
     if ($shape eq 'plus' || $shape eq 'cross' || $shape eq 'minus') {
      my @lines=$shape eq 'minus' ? ([-1,0,1,0]) : $shape eq 'plus' ? ([-1,0,1,0],[0,-1,0,1]) : ([-1,-1,1,1],[-1,1,1,-1]);
      for my $l (@lines) { push @out,'<line x1="'.fmt($x+$size*$l->[0]).'" y1="'.fmt($y+$size*$l->[1]).'" x2="'.fmt($x+$size*$l->[2]).'" y2="'.fmt($y+$size*$l->[3]).'" '.$a.'/>' } return @out;
     }
     my @offsets=$shape eq 'triangleup' ? ([0,-1],[-1,1],[1,1]) : $shape eq 'triangledown' ? ([-1,-1],[1,-1],[0,1]) : ([-1,0],[0,-1],[1,0],[0,1]);
     $points=join ' ',map { fmt($x+$size*$_->[0]).','.fmt($y+$size*$_->[1]) } @offsets;
     push @out,'<polygon points="'.$points.'" fill="'.esc($color).'"/>';
 return @out;
}
sub spiderweb {
 my ($o,$box,$id,$d,$draw_grid)=@_; my $n=$o->{axes}; my $max=$o->{radius}; my $min=$o->{min}//0; my $intervals=$o->{intervals}//5;
 die 'Invalid spiderweb axes' unless is_num($n) && $n>=3 && $n==int($n);
 die 'Invalid spiderweb radius' unless is_num($max) && is_num($min) && $max>$min;
 die 'Invalid spiderweb intervals' unless is_num($intervals) && $intervals>=1 && $intervals==int($intervals);
 my $dataset=$o->{dataset}//'';
 my $context="in dataset '$dataset'";
 die "Missing spiderweb dataset '$dataset'" unless ref($d) eq 'HASH' && ref($d->{columns}) eq 'ARRAY' && ref($d->{rows}) eq 'ARRAY';
 my %idx=map {$d->{columns}[$_]=>$_} 0..$#{$d->{columns}};
 my ($xc,$ic)=($o->{x}//'x',$o->{y}//'n');
 die "Missing spiderweb column $xc or $ic $context" unless exists($idx{$xc}) && exists($idx{$ic});
 my %v; my $row=0;
 my $display=sub { !defined($_[0]) ? '<undefined>' : ref($_[0]) ? '<non-scalar>' : "'$_[0]'" };
 for my $p (@{$d->{rows}}) {
  ++$row;
  die "Invalid spiderweb row $row $context" unless ref($p) eq 'ARRAY';
  my ($x,$i)=@$p[$idx{$xc},$idx{$ic}];
  die "Invalid spiderweb axis ".$display->($i)." $context, row $row, value ".$display->($x).": expected integer 1..$n" unless is_num($i) && $i==int($i) && $i>=1 && $i<=$n;
  $i=0+$i;
  die "Invalid spiderweb value ".$display->($x)." $context, axis $i, row $row: expected numeric value" unless is_num($x);
  die "Duplicate spiderweb axis $i $context, row $row, value ".$display->($x) if exists($v{$i});
  $v{$i}=$x<$min?$min:$x>$max?$max:0+$x;
 }
 my @missing=grep {!exists($v{$_})} 1..$n;
 die "Missing spiderweb sample $context: axes ".join(', ',@missing) if @missing;
 my ($cx,$cy)=($box->{x}+$box->{width}/2,$box->{y}+$box->{height}/2); my $r=0.34*($box->{width}<$box->{height}?$box->{width}:$box->{height});
 my @out; my ($a,$color)=attr($o); my $point=sub {my ($i,$f)=@_;my $t=6.283185307179586*($i-1)/$n-1.570796326794897;return (fmt($cx+$r*$f*cos($t)),fmt($cy+$r*$f*sin($t)));};
 my $labels=$o->{axis_labels}//[1..$n]; die 'Invalid spiderweb axis_labels' unless ref($labels) eq 'ARRAY' && @$labels==$n && !grep {ref($_)||!defined($_)} @$labels;
 if ($draw_grid) {
 my $scale=$o->{scale_axis}//1; die 'Invalid scale_axis' unless $scale =~ /^(?:0|1|true|false)$/i;
 if ($scale =~ /^(?:1|true)$/i) {for my $j (0..$intervals) {my $y=fmt($cy-$r*$j/$intervals); push @out,'<line x1="'.fmt($cx-5).'" x2="'.fmt($cx).'" y1="'.$y.'" y2="'.$y.'" stroke="#888"/><text x="'.fmt($cx-8).'" y="'.$y.'" dy="0.35em" text-anchor="end" '.Xplot::Typography::attrs($o->{style},11,'currentColor').'>'.fmt($min+($max-$min)*$j/$intervals).'</text>';}}
 for my $j (1..$intervals) {push @out,'<polygon points="'.join(' ',map {join(',', $point->($_,$j/$intervals))} 1..$n).'" fill="none" stroke="#bbb"/>';}
 for my $i (1..$n) {my ($x,$y)=$point->($i,1);my ($lx,$ly)=$point->($i,1.08);push @out,'<line x1="'.fmt($cx).'" y1="'.fmt($cy).'" x2="'.$x.'" y2="'.$y.'" stroke="#888"/><text x="'.$lx.'" y="'.$ly.'" text-anchor="middle" '.Xplot::Typography::attrs($o->{style},11,'currentColor').'>'.esc($labels->[$i-1]).'</text>';}
 }
 my ($paint,$def)=gradient(bar_fill($o,$color),$id);push @out,$def if $def;push @out,'<polygon points="'.join(' ',map {join(',', $point->($_,($v{$_}-$min)/($max-$min)))} 1..$n).'" fill="'.esc($paint).'" fill-opacity="'.fmt($o->{style}{fill_opacity}//1).'" '.$a.'/>';return @out;
}
sub bar_fill {
 my ($o,$color)=@_;
 my $f=$o->{fill}//1;
 die 'Invalid fill flag' unless !ref($f) && $f =~ /\A(?:0|1|true|false)\z/i;
 return $f =~ /\A(?:0|false)\z/i ? 'none' : ($o->{style}{fill}//$color);
}
#-----------------------------------------------
# Format tick text
sub tick_text {
 my ($value,$axis,$range,$first)=@_;
 return Xplot::Axis::tick_label($value,$axis) unless ($axis->{type}//'linear') eq 'time';
 my @t=localtime($value);
 my $span=defined($range) ? $range->[1]-$range->[0] : 0;
 my $period=calendar_period($range);
 return sprintf('%d.',$t[3]) if $period eq 'month';
 return sprintf('%02d:%02d',$t[2],$t[1]) if $period eq 'day' || $span<=86400;
 return sprintf('%d.%d.',$t[3],$t[4]+1).($first?$t[5]+1900:'') if !$period && $span<=93*86400;
 if ($period =~ /^(year|months)$/) {
  my @months=qw(Jan Feb Mär Apr Mai Jun Jul Aug Sep Okt Nov Dez);
  return $months[$t[4]];
 }
 return sprintf('%d.%04d',$t[4]+1,$t[5]+1900);
}
#-----------------------------------------------
# Sort objects by drawing order
sub _draw_order { return sort {($a->{order}{draw}//0)<=>($b->{order}{draw}//0)} @_ }
#-----------------------------------------------
# Generate the SVG document
sub render {
 my ($req,$layout,$ranges,$tickvals,$coords,$used_x,$used_y)=@_;
 my ($w,$h)=@$layout{qw(width height)}; my $b=$layout->{box}; my ($left,$top,$pw,$ph)=@$b{qw(x y width height)};
 my $axes=$req->{axes}//{};
 my (%auto_padding_x,%auto_padding_y);
 for my $o (@{$req->{objects}//[]}) {
  next unless ($o->{type}//'') =~ /\Apoints(?::|\z)/;
  my $c=$coords->{$o->{coordinates}//'main'}//{};
  my $size=$o->{size}//3;
  if (($o->{type}//'') =~ /:([0-9.]+)\z/) { $size=$1 }
  $size=3 unless is_num($size) && $size>=0;
  my $pad=$size+2;
  my $xa=$c->{x_axis}//'x'; my $ya=$c->{y_axis}//'y';
  $auto_padding_x{$xa}=$pad if !defined($auto_padding_x{$xa}) || $auto_padding_x{$xa}<$pad;
  $auto_padding_y{$ya}=$pad if !defined($auto_padding_y{$ya}) || $auto_padding_y{$ya}<$pad;
 }
 my $padded_box=sub {
  my ($axis,$orientation)=@_;
  my $cfg=$axes->{$axis}//{};
  my $pad=$cfg->{padding};
  if (!defined $pad) {
   my $range=$cfg->{range};
   my $explicit=ref($range) eq 'HASH' && (defined($range->{min}) || defined($range->{max}));
   $pad=$explicit?0:($orientation eq 'x' ? ($auto_padding_x{$axis}//0) : ($auto_padding_y{$axis}//0));
  }
  die "Invalid axis padding for $axis" unless is_num($pad) && $pad>=0;
  my $length=$orientation eq 'x' ? $pw : $ph;
  die "Axis padding exceeds plot size for $axis" unless 2*$pad<$length;
  return $orientation eq 'x'
   ? {x=>$left+$pad,y=>$top,width=>$pw-2*$pad,height=>$ph}
   : {x=>$left,y=>$top+$pad,width=>$pw,height=>$ph-2*$pad};
 };
 my $map_log=sub {my ($v,$axis)=@_; my $r=$ranges->{$axis}; return ($v,$r) unless ($axes->{$axis}{type}//'') eq 'log'; die 'Nonpositive log coordinate' unless $v>0; return (log($v),[map {log($_)} @$r]);};
 my $map_axis_x=sub { my ($v,$axis)=@_; my ($n,$r)=$map_log->($v,$axis); map_x($n,$r,$padded_box->($axis,'x')) };
 my $map_axis_y=sub { my ($v,$axis)=@_; my ($n,$r)=$map_log->($v,$axis); map_y($n,$r,$padded_box->($axis,'y')) };

 my $spacing=$layout->{axis_spacing}; my $tick_gap=$spacing->{tick_labels}; my $title_gap=$spacing->{titles};
 my @xnames=sort keys %$used_x; my @ynames=sort keys %$used_y;
 my $radial=@{$req->{objects}} && !grep {!(($_->{type}//'') eq 'spiderweb' || (($_->{type}//'') =~ /^(?:point(?::.*)?|text)$/ && (defined($_->{n}) || ($_->{coordinates}//'') eq 'relative')))} @{$req->{objects}};
 if ($radial) {@xnames=(); @ynames=();}
 my $primary_x=exists($used_x->{x})?'x':$xnames[0]; my $primary_y=exists($used_y->{y})?'y':$ynames[0];
 my $foreground=esc($req->{canvas}{foreground}//'#444');
 my $grid=esc($req->{canvas}{grid_color}//'#e5e5e5');
 my $frame_color=esc($req->{canvas}{frame_color}//'#444');
 my $frame=$req->{canvas}{frame}//'rect'; die 'Invalid canvas frame' unless $frame eq 'rect' || $frame eq 'rounded' || $frame eq 'none';
 my $radius=$frame eq 'rounded' ? 8.4 : 0;
 my $corner=$radius ? ' rx="8.4" ry="8.4"' : '';
 my $clip_id = "xplot-clip-$$-" . ++$CLIP_SEQUENCE;
 my $fb=$layout->{frame_box}//$b;
 my $innerbg=esc($req->{canvas}{plot_background}//'none');
 my $meta=$layout->{metadata}//{};
 my $attrs=join '',map {' data-xplot-'.$_.'="'.esc($meta->{$_}).'"'} sort keys %$meta;
 my @out=('<?xml version="1.0" encoding="UTF-8"?>','<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="'.fmt($w).'" height="'.fmt($h).'" viewBox="0 0 '.fmt($w).' '.fmt($h).'"'.$attrs.'>','<rect width="100%" height="100%" fill="'.esc($req->{canvas}{background}//'none').'"/>','<defs><clipPath id="'.esc($clip_id).'"><rect x="'.fmt($left).'" y="'.fmt($top).'" width="'.fmt($pw).'" height="'.fmt($ph).'"'.'/></clipPath></defs>');
 my $cs=$req->{canvas}{style};my $ts=Xplot::Typography::merge($cs,$req->{canvas}{title_style});my $fs=Xplot::Typography::size($ts,17);my $ty=$fs*1.4;
 if (!@xnames && !@ynames) {my $upper;for my $o (@{$req->{objects}}){next unless ($o->{type}//'') =~ /^(cylinder|pie|ring|image|video)$/ && ($o->{coordinates}//'relative') eq 'relative';my ($ow,$oh)=object_dimensions($o,$pw,$ph);my (undef,$cy)=Xplot::Typography::anchor($o,$left+$pw*$o->{x},$top+$ph*(1-$o->{y}),$ow,$oh);my $u=$cy-$oh/2;if($o->{type} eq 'cylinder' && ref($o->{segments}) eq 'ARRAY' && ($o->{orientation}//'vertical') eq 'horizontal'){for my $p (@{$o->{segments}}){next unless defined $p->{text};my $ss=Xplot::Typography::merge($o->{style},$p->{style});my $sum=0;$sum+=$_->{z} for @{$o->{segments}};my $span=$sum?$ow*$p->{z}/$sum:0;if(Xplot::Typography::width($ss,$p->{text},12)+4>$span || ($p->{text_position}//$o->{text_position}//'auto') =~ /^(top|outside)$/){my $v=$cy-$oh/2-Xplot::Typography::size($ss,12)*1.3-3;$u=$v if $v<$u;}}}
  $u-=Xplot::Typography::size($o->{style}//{},12)+4
    if $o->{type} =~ /^(pie|ring|cylinder)$/ && length($o->{title}//'');
  $upper=$u if !defined($upper)||$u<$upper;} $ty=$upper-$fs*.5 if defined($upper) && $upper-$fs*.5>$fs;}

 push @out,'<rect x="'.fmt($fb->{x}).'" y="'.fmt($fb->{y}-$radius).'" width="'.fmt($fb->{width}).'" height="'.fmt($fb->{height}+2*$radius).'"'.$corner.' fill="'.$innerbg.'"/>';
 push @out,(!@xnames && !@ynames ? '<g>' : '<g clip-path="url(#'.$clip_id.')">');
 # One grid per viewport, with independently selectable axes.
 my $gc=$req->{grid}//{};
 if (!ref($gc)) {die 'Invalid grid flag' unless $gc =~ /\A(?:0|1|true|false)\z/i; $gc=$gc =~ /\A(?:0|false)\z/i?{x=>0,y=>0}:{};}
 die 'Invalid grid mapping' unless ref($gc) eq 'HASH';
 my $gx=$gc->{x}//1; my $gy=$gc->{y}//'auto';
 die 'Invalid grid x' unless !ref($gx) && $gx =~ /\A(?:0|1|true|false)\z/i;
 die 'Invalid grid y' unless !ref($gy) && $gy =~ /\A(?:0|false|left|right|auto)\z/i;
 my @left_y=grep {$layout->{axes}{$_}{side} eq 'left'} @ynames;
 my @right_y=grep {grep {$_->{side} eq 'right'} @{$layout->{placements}{$_}}} @ynames;
 my $grid_y=$gy eq 'left'?$left_y[0]:$gy eq 'right'?$right_y[0]:$gy eq 'auto'?($left_y[0]//$right_y[0]):undef;
 my ($grid_attr)=attr({style=>{stroke=>$grid,width=>1,dash=>$gc->{style}//'dotted'}});
 for my $v (defined($primary_x) && !$radial && $gx =~ /\A(?:1|true)\z/i ? @{$tickvals->{$primary_x}} : ()) { my $x=fmt($map_axis_x->($v,$primary_x)); push @out,'<line x1="'.$x.'" y1="'.fmt($top).'" x2="'.$x.'" y2="'.fmt($top+$ph).'" '.$grid_attr.'/>' }
 for my $v (defined($grid_y)?@{$tickvals->{$grid_y}}:()) { my $y=fmt($map_axis_y->($v,$grid_y)); push @out,'<line x1="'.fmt($left).'" y1="'.$y.'" x2="'.fmt($left+$pw).'" y2="'.$y.'" '.$grid_attr.'/>' }
 if (($gc->{subticks}//0) =~ /^(?:1|true)$/i && !$radial) {
  for my $spec ([$primary_x,'x',$pw],[$grid_y,'y',$ph]) {my ($name,$dir,$len)=@$spec;next unless defined($name) && ($axes->{$name}{type}//'') eq 'log';next if $dir eq 'x' && $gx !~ /^(?:1|true)$/i;for my $v (@{subticks($ranges->{$name},$tickvals->{$name},$axes->{$name},$len)}) {my $p=fmt($dir eq 'x'?$map_axis_x->($v,$name):$map_axis_y->($v,$name));push @out,($dir eq 'x'?'<line x1="'.$p.'" x2="'.$p.'" y1="'.fmt($top).'" y2="'.fmt($top+$ph).'" ':'<line y1="'.$p.'" y2="'.$p.'" x1="'.fmt($left).'" x2="'.fmt($left+$pw).'" ').'class="subtick-grid" opacity="0.5" '.$grid_attr.'/>';}}
 }
 push @out,'</g>';
 push @out,'<rect x="'.fmt($fb->{x}).'" y="'.fmt($fb->{y}-$radius).'" width="'.fmt($fb->{width}).'" height="'.fmt($fb->{height}+2*$radius).'"'.$corner.' fill="none" stroke="'.$frame_color.'"/>' unless $frame eq 'none';
 # Draw inward marks over opaque fills without repeating the axes.
 my @inward;
 # Axis positions and stacking are supplied by Layout.pm.
 for my $name (@ynames) {
  for my $placement (@{$layout->{placements}{$name}}) { my $side=$placement->{side}; my $foreground=esc($axes->{$name}{style}{stroke}//$req->{canvas}{foreground}//'#444');
  my $axpos=$side eq 'left'?$left-$placement->{offset}:$left+$pw+$placement->{offset};
  my $direction=$side eq 'left'?-1:1;
  my $mode=$axes->{$name}{tick_direction}//'outside';
  my $marks=$mode eq 'outside' ? \@out : \@inward;
  my $start=$mode eq 'both' ? -$direction : 0;
  my $end=$mode eq 'inside' ? -$direction : $direction;
  my $outside=$mode eq 'inside' ? 0 : 4;
  push @out,'<line x1="'.fmt($axpos).'" y1="'.fmt($top).'" x2="'.fmt($axpos).'" y2="'.fmt($top+$ph).'" stroke="'.$foreground.'"/>';
  for my $v (@{subticks($ranges->{$name},$tickvals->{$name},$axes->{$name}//{},$ph)}) {
   my $y=fmt($map_axis_y->($v,$name));
   push @$marks,'<line class="subtick" x1="'.fmt($axpos+2*$start).'" y1="'.$y.'" x2="'.fmt($axpos+2*$end).'" y2="'.$y.'" stroke="'.$foreground.'"/>';
  }
  my $maxchars=0;
  my $label=$axes->{$name}{label}//$name;
  my $lp=$axes->{$name}{label_position}//'side';
  my $title_y=$fb->{y}+12;
  for my $v (@{$tickvals->{$name}}) {
   my $y=fmt($map_axis_y->($v,$name));
   my $txt=Xplot::Axis::tick_label($v,$axes->{$name}); $maxchars=length($txt) if length($txt)>$maxchars;
   push @$marks,'<line x1="'.fmt($axpos+4*$start).'" y1="'.$y.'" x2="'.fmt($axpos+4*$end).'" y2="'.$y.'" stroke="'.$foreground.'"/>';
   # Keep the upper title clear of tick text; retain the tick itself.
   next if $label ne '' && $lp eq 'top' && abs($y+4-$title_y)<13;
   push @out,'<text x="'.fmt($axpos+$direction*($tick_gap+$outside)).'" y="'.$y.'" dy="0.35em" '.Xplot::Typography::attrs(Xplot::Typography::merge($cs,$axes->{$name}{style},$axes->{$name}{tick_style}),11,$req->{canvas}{foreground}//'#444').' text-anchor="'.($side eq 'left'?'end':'start').'">'.esc($txt).'</text>';
  }
  if ($label ne '') {
   if ($lp ne 'side') {
    my $lx=$axpos+$direction*$placement->{extent}/2;
    my $ly=$lp eq 'top'?$title_y:$fb->{y}+$fb->{height}+$title_gap+12;
    push @out,'<text x="'.fmt($lx).'" y="'.fmt($ly).'" text-anchor="middle" '.Xplot::Typography::attrs(Xplot::Typography::merge($cs,$axes->{$name}{style},$axes->{$name}{title_style}),12,$req->{canvas}{foreground}//'#444').'>'.esc($label).'</text>';
   } else {
   my $lx=$axpos+$direction*($outside+$tick_gap+$maxchars*8+$title_gap+6);
   push @out,'<text transform="translate('.fmt($lx).' '.fmt($top+$ph/2).') rotate(-90)" text-anchor="middle" '.Xplot::Typography::attrs(Xplot::Typography::merge($cs,$axes->{$name}{style},$axes->{$name}{title_style}),12,$req->{canvas}{foreground}//'#444').'>'.esc($label).'</text>';
   }
  }
 }
 }
 for my $name (@xnames) {
  for my $placement (@{$layout->{placements}{$name}}) { my $side=$placement->{side}; my $foreground=esc($axes->{$name}{style}{stroke}//$req->{canvas}{foreground}//'#444');
  my $axpos=$side eq 'top'?$top-$placement->{offset}:$top+$ph+$placement->{offset};
  my $direction=$side eq 'top'?-1:1;
  my $mode=$axes->{$name}{tick_direction}//'outside';
  my $marks=$mode eq 'outside' ? \@out : \@inward;
  my $start=$mode eq 'both' ? -$direction : 0;
  my $end=$mode eq 'inside' ? -$direction : $direction;
  my $outside=$mode eq 'inside' ? 0 : 4;
  push @out,'<line x1="'.fmt($left).'" y1="'.fmt($axpos).'" x2="'.fmt($left+$pw).'" y2="'.fmt($axpos).'" stroke="'.$foreground.'"/>';
  for my $v (@{subticks($ranges->{$name},$tickvals->{$name},$axes->{$name}//{},$pw)}) {
   my $x=fmt($map_axis_x->($v,$name));
   push @$marks,'<line class="subtick" x1="'.$x.'" y1="'.fmt($axpos+2*$start).'" x2="'.$x.'" y2="'.fmt($axpos+2*$end).'" stroke="'.$foreground.'"/>';
  }
  for my $v (@{$tickvals->{$name}}) {
   my $x=fmt($map_axis_x->($v,$name));
   push @$marks,'<line x1="'.$x.'" y1="'.fmt($axpos+4*$start).'" x2="'.$x.'" y2="'.fmt($axpos+4*$end).'" stroke="'.$foreground.'"/>';
   my $txt=tick_text($v,$axes->{$name}//{},$ranges->{$name},$v==$tickvals->{$name}[0]);
   my $half=length($txt)*3.5;
   my ($tx,$anchor)=($x,'middle');
   if ($x-$half<$left) { ($tx,$anchor)=($left,'start') }
   elsif ($x+$half>$left+$pw) { ($tx,$anchor)=($left+$pw,'end') }
   push @out,'<text x="'.fmt($tx).'" y="'.fmt($axpos+$direction*($outside+$tick_gap)+($direction>0?11:0)).'" '.Xplot::Typography::attrs(Xplot::Typography::merge($cs,$axes->{$name}{style},$axes->{$name}{tick_style}),11,$req->{canvas}{foreground}//'#444').' text-anchor="'.$anchor.'">'.esc($txt).'</text>';
  }
  my $extra=$placement->{date_row}//0;
  if ($extra) {
   my @d=localtime($ranges->{$name}[0]);
   my @months=qw(Jan Feb Mär Apr Mai Jun Jul Aug Sep Okt Nov Dez);
   my $period=calendar_period($ranges->{$name});
   my $text=$period =~ /^(year|months)$/ ? $d[5]+1900 : ($period eq 'day' ? $d[3].'. ' : '').$months[$d[4]].' '.($d[5]+1900);
   my $y=$axpos+$direction*($outside+$tick_gap+$extra)+($direction>0?11:0);
   my @positions=($ranges->{$name}[0]);
   if ($period =~ /^(year|months)$/) {
    push @positions,grep {$_>$positions[0] && (localtime($_))[4]==0} @{$tickvals->{$name}};
   }
   for my $date (@positions) {
    my $px=$map_axis_x->($date,$name);
    $text=(localtime($date))[5]+1900 if $date!=$positions[0];
    push @out,'<text class="xplot-period" x="'.fmt($px).'" y="'.fmt($y).'" '.Xplot::Typography::attrs(Xplot::Typography::merge($cs,$axes->{$name}{style},$axes->{$name}{tick_style}),11,$req->{canvas}{foreground}//'#444').' text-anchor="start">'.esc($text).'</text>';
   }
  }
  my $label=$axes->{$name}{label}//$name;
  if ($label ne '') {
   my $ly=$axpos+$direction*($outside+$tick_gap+14+$title_gap+$extra)+($direction>0?9:0);
   push @out,'<text x="'.fmt($left+$pw/2).'" y="'.fmt($ly).'" text-anchor="middle" '.Xplot::Typography::attrs(Xplot::Typography::merge($cs,$axes->{$name}{style},$axes->{$name}{title_style}),12,$req->{canvas}{foreground}//'#444').'>'.esc($label).'</text>';
  }
 }
 }
 push @out,(!@xnames && !@ynames ? '<g>' : '<g clip-path="url(#'.$clip_id.')">');
 my $panel;
 if ($req->{_interaction_panels}) {
  $panel={id=>$req->{_panel_id}//'main',box=>{%$b},series=>[]};
  push @{$req->{_interaction_panels}},$panel;
 }
 my %object_id; my $seq=0; $object_id{$_}=++$seq for @{$req->{objects}};
 my $web_signature;
 for my $o (_draw_order(@{$req->{objects}})) {
  my $start_index=scalar @out;
  # A scope guard closes the group even when an object uses next.
  my $guard;
  if ($panel) {push @out,'<g data-xplot-object="'.$object_id{$o}.'">'; $guard=bless [\@out],'Xplot::SVG::GroupGuard';}
  my $type=$o->{type}; my ($a,$color)=attr($type eq 'rect' ? {%$o,style=>{width=>0,%{$o->{style}//{}}}} : $o);
  if ($type eq 'spiderweb') {my $sig=join("\x1e",map {defined($_)?$_:''} @$o{qw(axes radius)},$o->{min}//0,$o->{scale_axis}//1,$o->{intervals}//5,@{$o->{axis_labels}//[]}); die 'Inconsistent spiderweb axes in viewport' if defined($web_signature) && $web_signature ne $sig; push @out,spiderweb($o,$layout->{box},$clip_id,$req->{datasets}{$o->{dataset}},!defined($web_signature));$web_signature=$sig;next;}
  my $c=$coords->{$o->{coordinates}//'main'}//{}; my ($xr,$yr)=($ranges->{$c->{x_axis}//'x'},$ranges->{$c->{y_axis}//'y'});
  my $sx=sub { $map_axis_x->($_[0],$c->{x_axis}//'x') }; my $sy=sub { $map_axis_y->($_[0],$c->{y_axis}//'y') };
  if ($type =~ /^(?:image|video|cylinder|pie|ring)$/) {
   my ($x,$y)=@$o{qw(x y)}; die 'Invalid object coordinates' unless is_num($x)&&is_num($y);
   if (($o->{coordinates}//'relative') eq 'relative') {die 'Invalid relative coordinates' unless $x>=0&&$x<=1&&$y>=0&&$y<=1;($x,$y)=($left+$pw*$x,$top+$ph*(1-$y));}
   else {die 'Unknown object coordinates' unless $coords->{$o->{coordinates}};($x,$y)=($sx->($x),$sy->($y));}
   my ($ow,$oh)=object_dimensions($o,$pw,$ph);$o={%$o,width=>$ow,height=>$oh};
   push @out, $type =~ /^(image|video)$/ ? Xplot::Objects::Media::render($o,$x,$y) : Xplot::Objects::Shapes::render($o,$x,$y,$clip_id,$grid);next;
  }
  if ($type =~ /^(?:point(?::.*)?|text)$/) {
   my ($x,$y);
   if (($o->{coordinates}//'') eq 'relative') {
    die 'Invalid relative coordinates' unless is_num($o->{x}) && is_num($o->{y}) && $o->{x}>=0 && $o->{x}<=1 && $o->{y}>=0 && $o->{y}<=1;
    ($x,$y)=($left+$pw*$o->{x},$top+$ph*(1-$o->{y}));
   } elsif (defined $o->{n}) {
    my ($web)=grep {$_->{type} eq 'spiderweb'} @{$req->{objects}};
    die 'Invalid radial annotation' unless $web && is_num($o->{x}) && is_num($o->{n}) && $o->{x}>=($web->{min}//0) && $web->{radius}>($web->{min}//0) && $o->{n}>=1 && $o->{n}<$web->{axes}+1;
    my $r=.34*($pw<$ph?$pw:$ph)*($o->{x}-($web->{min}//0))/($web->{radius}-($web->{min}//0)); my $t=6.283185307179586*($o->{n}-1)/$web->{axes}-1.570796326794897;
    ($x,$y)=($left+$pw/2+$r*cos($t),$top+$ph/2+$r*sin($t));
   } else {die 'Invalid annotation coordinates' unless is_num($o->{x}) && is_num($o->{y}); ($x,$y)=($sx->($o->{x}),$sy->($o->{y}));} my $st=$o->{style}//{};
   if ($type ne 'text') {my (undef,$shape,$size)=split /:/,$type; $size//=$o->{size}//3;die 'Invalid point size' unless is_num($size)&&$size>=0;push @out,point_symbol([$x,$y],$shape//'circle',$size,$st->{fill}//$color,$a);next;}
   my $anchor=$o->{anchor}//'middle-center';$anchor='middle-center' if $anchor eq 'center';die 'Invalid text anchor' unless $anchor =~ /^(top|middle|bottom)-(left|center|right)$/;my ($v,$h)=($1,$2);my %ha=(left=>'start',center=>'middle',right=>'end');my %va=(top=>'hanging',middle=>'central',bottom=>'text-after-edge');
   my $size=$st->{font_size}//12;my $rot=$o->{rotate}//0;die 'Invalid text size or rotation' unless is_num($size)&&$size>0&&is_num($rot);die 'Missing text' unless defined($o->{text})&&!ref($o->{text});
   die 'Invalid unit' if ref $o->{unit};
   # librsvg applies hanging/central to each font size individually.
   # Offset the whole text chunk once on a common alphabetic baseline.
   my %offset=(top=>.8,middle=>.35,bottom=>-.2);
   my $baseline=length($o->{unit}//'')
     ? 'dominant-baseline="alphabetic" dy="'.fmt($offset{$v}*$size).'"'
     : 'dominant-baseline="'.$va{$v}.'"';
   my $unit=length($o->{unit}//'') ? '<tspan dx="'.fmt(.15*$size).'" font-size="'.fmt(.5*$size).'">'.esc($o->{unit}).'</tspan>' : '';
   push @out,'<text x="'.fmt($x).'" y="'.fmt($y).'" transform="rotate('.fmt($rot).' '.fmt($x).' '.fmt($y).')" text-anchor="'.$ha{$h}."\" ".$baseline.' font-size="'.fmt($size).'" font-family="'.esc($st->{font_family}//'sans-serif').'" font-weight="'.esc($st->{font_weight}//'normal').'" font-style="'.esc($st->{font_style}//'normal').'" fill="'.esc($st->{text_fill}//$st->{fill}//$color).'" fill-opacity="'.fmt($st->{text_opacity}//$st->{fill_opacity}//1).'">'.esc($o->{text}).$unit.'</text>';next;
  }
  if ($type eq 'hline' || $type eq 'vline') {
   my ($x1,$y1,$x2,$y2);
   if ($type eq 'hline') { die 'Invalid hline' unless is_num($o->{y}); ($x1,$x2)=($sx->($o->{from}//$xr->[0]),$sx->($o->{to}//$xr->[1])); $y1=$y2=$sy->($o->{y}) }
   else { die 'Invalid vline' unless is_num($o->{x}); ($y1,$y2)=($sy->($o->{from}//$yr->[0]),$sy->($o->{to}//$yr->[1])); $x1=$x2=$sx->($o->{x}) }
   push @out,'<line x1="'.fmt($x1).'" y1="'.fmt($y1).'" x2="'.fmt($x2).'" y2="'.fmt($y2).'" '.$a.'/>'; next;
  }
  if ($type eq 'rect') {
   my ($x1,$x2)=map {$sx->($_)} ($o->{x1}//$xr->[0],$o->{x2}//$xr->[1]);
   my ($y1,$y2)=map {$sy->($_)} ($o->{y1}//$yr->[0],$o->{y2}//$yr->[1]);
   my $fill=bar_fill($o,$color); my ($paint,$def)=gradient($fill,$clip_id); push @out,$def if $def;
   push @out,'<rect x="'.fmt($x1<$x2?$x1:$x2).'" y="'.fmt($y1<$y2?$y1:$y2).'" width="'.fmt(abs($x2-$x1)).'" height="'.fmt(abs($y2-$y1)).'" fill="'.esc($paint).'" fill-opacity="'.fmt($o->{style}{fill_opacity}//1).'" '.$a.'/>'; next;
  }
  if ($type eq 'spiderweb') { push @out,spiderweb($o,$layout->{box},$clip_id,$req->{datasets}{$o->{dataset}}); next; }
  my $d=$req->{datasets}{$o->{dataset}}; my %idx=map { $d->{columns}[$_]=>$_ } 0..$#{$d->{columns}};
  my ($ix,$iy)=@idx{$o->{x}//'x',$o->{y}//'y'}; die 'Missing dataset column' unless defined($ix)&&defined($iy);
  my @segments; my @segment;
  my $series;
  if ($panel && ($req->{interaction}{tooltip} || $req->{interaction}{cursor})) {
   my $xa=$c->{x_axis}//'x';
   $series={id=>$object_id{$o},label=>$o->{label}//$o->{dataset},axis=>$xa,type=>$axes->{$xa}{type}//'linear',range=>$xr,box=>$padded_box->($xa,'x'),points=>[]};
   push @{$panel->{series}},$series;
  }
  # Keep X neighbours even when a missing shift or Y splits the visible series.
  my %bar_span;
  if ($type eq 'bars' && !is_num($o->{width}//$o->{bar_width}//'auto')) {
   %bar_span=_bar_spans($d->{rows},$ix,$sx,($axes->{$c->{x_axis}//'x'}{type}//'') eq 'log');
  }
  for my $r (@{$d->{rows}}) {
   if (ref($r) ne 'ARRAY' || !is_num($r->[$ix]) || !is_num($r->[$iy]) || (($axes->{$c->{x_axis}//'x'}{type}//'') eq 'log' && $r->[$ix]<=0) || (($axes->{$c->{y_axis}//'y'}{type}//'') eq 'log' && $r->[$iy]<=0)) {
    push @segments, [@segment] if @segment; @segment=(); next;
   }
   my $shift=0;
   if ($type eq 'bars' && $o->{_shifted}) { my $si=$idx{shift}; die 'Missing shift column' unless defined $si; if (!is_num($r->[$si])) {push @segments, [@segment] if @segment; @segment=();next;} $shift=0+$r->[$si]; }
   push @{$series->{points}},[0+$r->[$ix],0+$r->[$iy],0+$sx->($r->[$ix]),0+$sy->($r->[$iy]+$shift)] if $series;
   push @segment, [$sx->($r->[$ix]), $sy->($r->[$iy]+$shift),$o->{_shifted}?$sy->($shift):0,$r->[$ix]];
  }
  push @segments, [@segment] if @segment;
  my ($kind,$shape,$shape_size)=split /:/, $type;
  $kind='lines' if $kind eq 'line';
  my $align=$o->{align}//'center';
  die 'Invalid align' if ($kind eq 'bars' || $kind eq 'steps') && $align !~ /\A(?:left|center|right)\z/;
  for my $seg (@segments) {
   if ($kind eq 'points') {
    my $size=defined($shape_size)?$shape_size:($o->{size}//3);
    die 'Invalid point size' unless is_num($size) && $size>=0;
    $shape //= 'circle';
    for my $pt (@$seg) {
     push @out,point_symbol($pt,$shape,$size,$color,$a);
    }
    next;
   }
   if ($kind eq 'bars' || $kind eq 'needles') {
    my $baseline=$sy->(defined($o->{baseline})?$o->{baseline}:(($axes->{$c->{y_axis}//'y'}{type}//'') eq 'log'?$yr->[0]:0));
    my $mode=$o->{width}//$o->{bar_width}//'auto';
    die 'Invalid bar width' unless $mode eq 'auto' || $mode eq 'interval' || (is_num($mode) && $mode>0);
    my $bw=is_num($mode) ? abs($sx->($xr->[0]+$mode)-$sx->($xr->[0])) : undef;
    for my $i (0..$#$seg) {
     my ($x,$y,undef,$raw_x)=@{$seg->[$i]};
     my $base_here=$kind eq 'bars' && $o->{_shifted} ? $seg->[$i][2] : $baseline;
     my ($prev,$next)=$kind eq 'needles' ? (1,1) : defined($bw) ? ($bw,$bw) : @{$bar_span{0+$raw_x}};
     my ($left,$width)= $kind eq 'needles' ? ($x-.5,1)
       : $align eq 'right' ? ($x-$prev,$prev)
       : $align eq 'left' ? ($x,$next)
       : ($x-$prev/2,($prev+$next)/2);
     next if $width<=0;
     my $style=$o->{style}//{};
     my ($fill,$def)=gradient(bar_fill($o,$color),$clip_id); push @out,$def if $def;
     die 'Invalid fill color' unless $fill =~ /\A(?:#[0-9a-fA-F]{3}(?:[0-9a-fA-F]{3})?|[a-zA-Z]+|url\(#[\w-]+\))\z/;
     my $opacity=$style->{fill_opacity}//1;
     die 'Invalid fill opacity' unless is_num($opacity) && $opacity>=0 && $opacity<=1;
     push @out,'<rect x="'.fmt($left).'" y="'.fmt($y<$base_here?$y:$base_here).'" width="'.fmt($width).'" height="'.fmt(abs($base_here-$y)).'" fill="'.esc($fill).'" fill-opacity="'.fmt($opacity).'" '.$a.'/>';
    }
    next;
   }
   if ($kind eq 'horizontalLineFrom' || $kind eq 'horizontalLineTo') {
    for my $i (1..$#$seg) {
     my ($x1,$y1)=@{$seg->[$i-1]}; my ($x2,$y2)=@{$seg->[$i]}; my $y=$kind eq 'horizontalLineFrom'?$y1:$y2;
     push @out,'<line x1="'.fmt($x1).'" y1="'.fmt($y).'" x2="'.fmt($x2).'" y2="'.fmt($y).'" '.$a.'/>';
    } next;
   }
   my ($x0,$y0)=@{$seg->[0]}; my $path='M'.fmt($x0).' '.fmt($y0).' ';
   for my $i (1..$#$seg) {
    my ($x1,$y1)=@{$seg->[$i-1]}; my ($x2,$y2)=@{$seg->[$i]};
    if ($kind eq 'steps') { my $xm=interval_boundary($x1,$x2,$align); $path.='L'.fmt($xm).' '.fmt($y1).' L'.fmt($xm).' '.fmt($y2).' L'.fmt($x2).' '.fmt($y2).' '; }
    elsif ($kind eq 'quadratic' || $kind eq 'quadraticSmooth') { my $xm=($x1+$x2)/2; $path.='Q'.fmt($xm).' '.fmt($y1).' '.fmt($x2).' '.fmt($y2).' '; }
    elsif ($kind eq 'cubic') { my $dx=($x2-$x1)/3; $path.='C'.fmt($x1+$dx).' '.fmt($y1).' '.fmt($x2-$dx).' '.fmt($y2).' '.fmt($x2).' '.fmt($y2).' '; }
    else { $path.='L'.fmt($x2).' '.fmt($y2).' '; }
   }
   if (($o->{fill}//0) =~ /^(1|true)$/i && @$seg>1) {
    my ($paint,$def)=gradient(bar_fill($o,$color),$clip_id); push @out,$def if $def;
    my $base=$o->{baseline}//(($axes->{$c->{y_axis}//'y'}{type}//'') eq 'log'?$yr->[0]:0);
    my @base; my $bd=$o->{baseline_dataset};
    if ($bd) {require Xplot::Data; my $ds=$req->{datasets}{$bd}; my $series=Xplot::Data::_series($ds,@{$ds->{columns}}[0,1]); @base=map {my $v=Xplot::Data::value_at($series,$_->[3],$o->{x_values}//'same'); defined($v)?[$_->[0],$sy->($v)]:undef} @$seg;}
    else {@base=map {[$_->[0],$sy->($base)]} @$seg;}
    my $id=$clip_id.'-fill-'.++$GRAD_SEQUENCE;
    my ($l,$r)=map {$sx->($_)} ($o->{fill_from}//$xr->[0],$o->{fill_to}//$xr->[1]);
    push @out,'<defs><clipPath id="'.$id.'"><rect x="'.fmt($l).'" y="'.fmt($top).'" width="'.fmt($r-$l).'" height="'.fmt($ph).'"/></clipPath></defs>';
    my $fa=' fill="'.esc($paint).'" fill-opacity="'.fmt($o->{style}{fill_opacity}//1).'" stroke="none" clip-path="url(#'.$id.')"';
    if (!grep {!defined $_} @base) {my $fp=$path.join(' ',map {'L'.fmt($_->[0]).' '.fmt($_->[1])} reverse @base).' Z';push @out,'<path d="'.esc($fp).'"'.$fa.'/>';}
    else {for my $i (1..$#$seg) {next unless $base[$i-1] && $base[$i]; my $fp=join(' ',map {fmt($_->[0]).','.fmt($_->[1])} ($seg->[$i-1],$seg->[$i],$base[$i],$base[$i-1]));push @out,'<polygon points="'.$fp.'"'.$fa.'/>';}}
   }
   push @out,'<path d="'.esc($path).'" fill="none" '.$a.'/>' if length $path;
  }

 }
 push @out,'</g>';
 push @out,@inward;
 my $leg=$layout->{legend}//{};
 if (($leg->{position}//'none') ne 'none' && $leg->{height}) {
  my $ly=$leg->{y}+14;
  my ($dx,$dy)=@$leg{qw(shiftx shifty)};
  $ly+=$dy;
  my $bg=$req->{legend}{background};
  if (defined($bg) && $bg ne 'none' && $bg ne 'transparent') {
   die 'Invalid legend background' unless $bg =~ /\A(?:#[0-9a-fA-F]{3}(?:[0-9a-fA-F]{3})?|[a-zA-Z]+)\z/;
   my $inside=!$leg->{outside};
   my $by=$ly-14;
   my $id=$clip_id.'-legend';
   if ($inside) {
    push @out,'<defs><clipPath id="'.$id.'"><rect x="'.fmt($fb->{x}).'" y="'.fmt($fb->{y}-$radius).'" width="'.fmt($fb->{width}).'" height="'.fmt($fb->{height}+2*$radius).'"'.$corner.'/></clipPath></defs>';
   }
   push @out,'<rect x="'.fmt($fb->{x}+$dx).'" y="'.fmt($by).'" width="'.fmt($fb->{width}).'" height="'.fmt($leg->{height}).'" fill="'.esc($bg).'"'.($inside?' clip-path="url(#'.$id.')"':'').'/>';
  }
  for my $side (qw(left right)) {
   my $rows=$leg->{rows}{$side}//[];
   for my $ri (0..$#$rows) {
    my $row=$rows->[$ri]; my $total=0; $total+=$_->{width} for @$row;
    my $x=$dx+($side eq 'left' ? $fb->{x}+8 : $fb->{x}+$fb->{width}+4-$total);
    for my $entry (@$row) {
     my $o=$entry->{object}; my ($stroke,$color)=attr($o);
     push @out,'<g data-xplot-legend="'.$object_id{$o}.'">' if $panel;
     my $txtx=$x;
     if ($leg->{symbols}) {
      my $kind=$o->{type}//'lines';
      if ($kind eq 'bars' || $kind eq 'rect' || $kind eq 'spiderweb' || ($o->{fill}//0) =~ /^(1|true)$/i) {
       my ($paint,$def)=gradient(bar_fill($o,$color),$clip_id); push @out,$def if $def;
       push @out,'<rect x="'.fmt($x).'" y="'.fmt($ly+$ri*($leg->{row_height}//18)-9).'" width="16" height="9" fill="'.esc($paint).'" fill-opacity="'.fmt($o->{style}{fill_opacity}//1).'" '.$stroke.'/>';
      } elsif ($kind =~ /\Apoints/) {
       push @out,'<circle cx="'.fmt($x+8).'" cy="'.fmt($ly+$ri*($leg->{row_height}//18)-4).'" r="3" fill="'.esc($color).'"/>';
      } else {
       push @out,'<line x1="'.fmt($x).'" y1="'.fmt($ly+$ri*($leg->{row_height}//18)-4).'" x2="'.fmt($x+16).'" y2="'.fmt($ly+$ri*($leg->{row_height}//18)-4).'" '.$stroke.'/>';
      }
      $txtx+=24;
     }
     my $anchor=$side eq 'right' ? ' text-anchor="end"' : '';
     $txtx=$x+$entry->{width}-12 if $side eq 'right';
     push @out,'<text'.$anchor.' x="'.fmt($txtx).'" y="'.fmt($ly+$ri*($leg->{row_height}//18)).'" '.Xplot::Typography::attrs(Xplot::Typography::merge($cs,$req->{legend}{style},{text_fill=>$o->{style}{legend_text_fill}}),12,$color).'>'.esc($entry->{label}).'</text>';
     push @out,'</g>' if $panel;
     $x+=$entry->{width};
    }
   }
  }
 }
 push @out,'<text x="'.fmt($w/2).'" y="'.fmt($ty).'" '.Xplot::Typography::attrs($ts,17,$req->{canvas}{foreground}//'#444').' text-anchor="middle">'.esc($req->{canvas}{title}).'</text>' if length($req->{canvas}{title}//'');
 my $link_mode=$req->{canvas}{device_link}//'auto';$link_mode='auto' if $link_mode =~ /^(true|1)$/i;$link_mode='false' if $link_mode =~ /^(false|0)$/i;die 'Invalid canvas device_link' unless $link_mode =~ /^(auto|frame|canvas|false)$/;
 if ($link_mode ne 'false' && ref($req->{device_link}) eq 'HASH' && defined $req->{device_link}{href}) {
  my $link=$req->{device_link};
  my $r=15; my $on_canvas=$link_mode eq 'canvas' || ($link_mode eq 'auto' && ($frame eq 'none' || $frame_color eq 'none'));my $x=$on_canvas?0:fmt($fb->{x});my $y=$on_canvas?0:fmt($fb->{y}-$radius);my $link_color=esc($req->{canvas}{device_link_color}//($on_canvas||$frame_color eq 'none'?$grid:$frame_color));
  my $href=esc($link->{href});
  push @out,'<a class="xplot-device-link" href="'.$href.'" xlink:href="'.$href.'" target="_top" cursor="pointer" aria-label="'.esc($link->{title}).'"><title>'.esc($link->{title}).'</title><g transform="translate('.$x.' '.$y.')"><path d="M 0,0 H '.$r.' A '.$r.','.$r.' 0 0 0 0,'.$r.' Z" fill="'.$link_color.'"/><rect width="'.$r.'" height="'.$r.'" fill="transparent" pointer-events="all"/></g></a>';
  push @out,'<style>.xplot-device-link:hover path,.xplot-device-link:focus path { opacity:0.6; }</style>';
 }
 if ($panel) {push @out,'<g data-xplot-panel="'.esc($panel->{id}).'"/>'; }
 push @out,'</svg>'; return join("\n",@out)."\n";
}
sub Xplot::SVG::GroupGuard::DESTROY {push @{$_[0][0]},'</g>';}
1;

package Xplot::Typography;
use strict; use warnings;
use Xplot::Axis qw(is_num fmt);
sub merge {my %s; for my $h (@_) {next unless ref($h) eq 'HASH'; for my $k (qw(font_family font_size font_weight font_style text_fill text_opacity text_fill_outside)) {$s{$k}=$h->{$k} if defined $h->{$k}}} return \%s;}
sub size {my ($s,$d)=@_;my $v=$s->{font_size}//$d;die 'Invalid font size' unless is_num($v)&&$v>0;return $v;}
sub attrs {my ($s,$d,$color)=@_;my $op=$s->{text_opacity}//1;die 'Invalid text opacity' unless is_num($op)&&$op>=0&&$op<=1;return join ' ',map {$_->[0].'="'.Xplot::SVG::esc($_->[1]).'"'} ['font-size',size($s,$d)],['font-family',$s->{font_family}//'sans-serif'],['font-weight',$s->{font_weight}//'normal'],['font-style',$s->{font_style}//'normal'],['fill',$s->{text_fill}//$color],['fill-opacity',$op];}
sub width {my ($s,$txt,$d)=@_;return length($txt)*size($s,$d)*0.68;}
sub anchor {my ($o,$x,$y,$w,$h)=@_;my $a=$o->{anchor}//'middle-center';$a='middle-center' if $a eq 'center' && ($o->{type}//'') eq 'ring';die 'Invalid object anchor' unless $a =~ /\A(top|middle|bottom)-(left|center|right)\z/;return ($x+($2 eq 'left'?$w/2:$2 eq 'right'?-$w/2:0),$y+($1 eq 'top'?$h/2:$1 eq 'bottom'?-$h/2:0));}
1;

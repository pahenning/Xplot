package Xplot::Objects::Media;
use Xplot::Typography;
use strict;use warnings;use Xplot::Axis qw(fmt is_num);
sub e { Xplot::SVG::esc($_[0]) }
sub url {my $v=shift;die 'Invalid media URL' unless defined($v)&&!ref($v)&&$v !~ /[\x00-\x20]/ && ($v !~ /\A[a-z][a-z0-9+.-]*:/i || $v =~ /\Ahttps?:/i || $v =~ /\Adata:image\/(?:png|jpeg|gif|webp);base64,/i);return e($v)}
sub render {my ($o,$x,$y)=@_;my ($w,$h)=@$o{qw(width height)};die 'Invalid media dimensions' unless is_num($w)&&is_num($h)&&$w>0&&$h>0;($x,$y)=Xplot::Typography::anchor($o,$x,$y,$w,$h);my $src=url($o->{src}//$o->{url});my $fit=$o->{fit}//'contain';die 'Invalid media fit' unless $fit =~ /^(contain|cover|stretch)$/;my %aspect=(contain=>'xMidYMid meet',cover=>'xMidYMid slice',stretch=>'none');my $opacity=$o->{style}{opacity}//1;die 'Invalid media opacity' unless is_num($opacity)&&$opacity>=0&&$opacity<=1;my $box=' opacity="'.fmt($opacity).'" x="'.fmt($x-$w/2).'" y="'.fmt($y-$h/2).'" width="'.fmt($w).'" height="'.fmt($h).'"';
 if ($o->{type} eq 'image'){my $r=$o->{refresh}//0;die 'Invalid image refresh' unless is_num($r)&&$r>=0;return '<image'.$box.' href="'.$src.'" xlink:href="'.$src.'"'.($r?' data-xplot-refresh="'.fmt($r).'"':'').' preserveAspectRatio="'.$aspect{$fit}.'"/>';}
 my $poster=defined($o->{poster})?url($o->{poster}):undef;my @out;push @out,'<image'.$box.' href="'.$poster.'" xlink:href="'.$poster.'" preserveAspectRatio="'.$aspect{$fit}.'"/>' if defined $poster;
 my $path=$o->{src}//$o->{url};$path =~ s/[?#].*\z//s;
 if ($path =~ /\.html?\z/i){
  push @out,'<foreignObject'.$box.'><iframe xmlns="http://www.w3.org/1999/xhtml" data-xplot-iframe="'.$src.'" width="'.fmt($w).'" height="'.fmt($h).'" style="display:block;border:0;width:100%;height:100%" allow="autoplay; fullscreen" title="Xplot video"></iframe></foreignObject>';return @out;
 }
 push @out,'<foreignObject'.$box.'><video style="object-fit:'.($fit eq 'stretch'?'fill':$fit).'" xmlns="http://www.w3.org/1999/xhtml" data-xplot-video="'.$src.'" width="'.fmt($w).'" height="'.fmt($h).'" preload="none" playsinline="playsinline"'.(defined($poster)?' poster="'.$poster.'"':'').(($o->{controls}//'true') =~ /^(1|true)$/i?' controls="controls"':'').(($o->{muted}//'true') =~ /^(1|true)$/i?' muted="muted"':'').(($o->{autoplay}//'false') =~ /^(1|true)$/i?' data-autoplay="1"':'').(($o->{loop}//'false') =~ /^(1|true)$/i?' loop="loop"':'').'></video></foreignObject>';return @out;
}
1;

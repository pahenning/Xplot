########################################################################################
#
# Layout.pm
#
# FHEM module for Xplot
#
# Prof. Dr. Peter A. Henning and ChatGPT
#
# $Id: Layout.pm 2026-11-22 pahenning $
#
########################################################################################

package Xplot::Layout;
use Xplot::Typography;
use strict; use warnings;
use Xplot::Axis qw(is_num fmt calendar_period);
use Exporter 'import'; our @EXPORT_OK=qw(calculate);
#-----------------------------------------------
# Calculate plot layout and margins
sub calculate {
 my ($req,$tickvals,$used_x,$used_y,$ranges)=@_;
 my $c=$req->{canvas}//{}; my ($w,$h)=($c->{width}//800,$c->{height}//400);
 die 'Invalid canvas dimensions' unless is_num($w)&&is_num($h)&&$w>0&&$h>0;
 my $axes=$req->{axes}//{};
 my $spacing=$req->{layout}{axis_spacing}//{};
 my $tick_gap=$spacing->{tick_labels}//5; my $title_gap=$spacing->{titles}//12;
 die 'Invalid axis spacing' unless is_num($tick_gap)&&$tick_gap>=0&&is_num($title_gap)&&$title_gap>=0;
 my @xn=sort keys %$used_x; my @yn=sort keys %$used_y;
 my $primary_x=exists($used_x->{x})?'x':$xn[0]; my $primary_y=exists($used_y->{y})?'y':$yn[0];
 my (%side,%groups);
 for my $name (@yn) {
  my $pos=$axes->{$name}{position}//($name eq $primary_y?'left':'right');
  die "Invalid position for Y axis $name" unless $pos eq 'left'||$pos eq 'right'||$pos eq 'both';
  if($pos eq 'both') {$side{$name}='left';push @{$groups{left}},$name;push @{$groups{right}},$name;next;}
  $side{$name}=$pos; push @{$groups{$pos}},$name;
 }
 for my $name (@xn) {
  my $pos=$axes->{$name}{position}//($name eq $primary_x?'bottom':'top');
  die "Invalid position for X axis $name" unless $pos eq 'top'||$pos eq 'bottom'||$pos eq 'both';
  if($pos eq 'both') {$side{$name}='bottom';push @{$groups{bottom}},$name;push @{$groups{top}},$name;next;}
  $side{$name}=$pos; push @{$groups{$pos}},$name;
 }
 for my $pos (qw(left right top bottom)) {
  my @sorted=sort { ($a eq ($pos eq 'left'||$pos eq 'right'?$primary_y:$primary_x)?-1:0) <=> ($b eq ($pos eq 'left'||$pos eq 'right'?$primary_y:$primary_x)?-1:0) || $a cmp $b } @{$groups{$pos}//[]};
  $groups{$pos}=\@sorted;
 }
 my (%extent,%endlabel);
 for my $name (@xn,@yn) {
  my $pos=$side{$name}; my $max=0;
  for my $v (@{$tickvals->{$name}//[]}) { my $n=length(($axes->{$name}{type}//'linear') eq 'time' ? '00:00' : Xplot::Axis::tick_label($v,$axes->{$name})); $max=$n if $n>$max }
  my $title=$axes->{$name}{label}//$name;
  my $tf=Xplot::Typography::size(Xplot::Typography::merge($c->{style},$axes->{$name}{style},$axes->{$name}{tick_style}),11);my $af=Xplot::Typography::size(Xplot::Typography::merge($c->{style},$axes->{$name}{style},$axes->{$name}{title_style}),12);
  my $lp=$axes->{$name}{label_position}//'side';
  die "Invalid label_position" unless $lp =~ /\A(?:side|top|bottom)\z/;
  if ($used_y->{$name} && $lp ne 'side' && $title ne '') {$endlabel{$name}=$lp;}
  my $direction=$axes->{$name}{tick_direction}//'outside';
  die "Invalid tick_direction for axis $name (outside, inside or both)"
    unless $direction =~ /\A(?:outside|inside|both)\z/;
  # Conservative font metrics: 11px tick text, 12px title text.
  $extent{$name}=($pos eq 'left'||$pos eq 'right'?$max*$tf*.73+4:$tf+3)+$tick_gap+($title ne '' && !$endlabel{$name}?$af+$title_gap:0)+12;
  $extent{$name}-=4 if $direction eq 'inside';
 }
 for my $name (keys %endlabel) {my $tw=length($axes->{$name}{label}//$name)*7+8;$extent{$name}=$tw if $tw>$extent{$name};}
 my %date_rows;
 for my $name (@xn) {
  next unless ($axes->{$name}{type}//'linear') eq 'time';
  next unless Xplot::Axis::date_label($ranges->{$name},$axes->{$name});
  $date_rows{$name}=14; $extent{$name}+=14;
 }
 my %needed;
 for my $pos (qw(left right top bottom)) { $needed{$pos}=0; $needed{$pos}+=$extent{$_} for @{$groups{$pos}} }
 my $ts=Xplot::Typography::size(Xplot::Typography::merge($c->{style},$c->{title_style}),17);
 my $has_title=length($c->{title}//'');
 my %base=(left=>70,right=>25,top=>45,bottom=>55);
 for my $pos (keys %base) {$base{$pos}=0 unless @{$groups{$pos}};}
 $base{top}=$ts*1.5 if $has_title && $base{top}<$ts*1.5;

 # Preserve the normal margins, but release the title allowance for empty X labels.
 for my $pos (qw(top bottom)) {
  my @names=@{$groups{$pos}};
  $base{$pos}-=12+$title_gap if @names && !grep { ($axes->{$_}{label}//$_) ne '' } @names;
  $base{$pos}=35 if $pos eq 'top' && $has_title && @names && $base{$pos}<35; # canvas title
 }
 my %m=map { $_=>($needed{$_}>$base{$_}?$needed{$_}:$base{$_}) } keys %base;
 if ($has_title && (@xn || @yn)) {my $r=($c->{frame}//'rect') eq 'rounded'?8.4:0;my $min=$ts*1.9+$r+$needed{top};$m{top}=$min if $m{top}<$min;}
  $m{bottom}+=12+$title_gap+8 if grep {$_ eq 'bottom'} values %endlabel;
 my $custom=$req->{layout}{margins}//{};
 for my $pos (keys %$custom) { die "Invalid margin $pos" unless exists $m{$pos} && is_num($custom->{$pos}) && $custom->{$pos}>=0; $m{$pos}=$custom->{$pos} }
 my $legend=$req->{legend}//{};
 die 'Invalid legend' unless ref($legend) eq 'HASH';
 my $position=$legend->{position}//'none';
 my $outside=$legend->{outside}//0;
 die 'Invalid legend outside' if ref($outside) || $outside !~ /\A(?:0|1|true|false)\z/i;
 $outside=$outside =~ /\A(?:1|true)\z/i;
 my $side_mode=$legend->{side}//'auto';
 die 'Invalid legend position' unless $position =~ /\A(?:none|top|bottom|outside)\z/;
 die 'Invalid legend side' unless $side_mode =~ /\A(?:left|right|auto)\z/;
 if ($position eq 'outside') { $position='bottom'; $outside=1; }
 my ($shiftx,$shifty)=map {exists($legend->{$_}) ? $legend->{$_} : ($req->{layout}{"legend_$_"}//0)} qw(shiftx shifty);
 die 'Invalid legend shift' unless is_num($shiftx)&&is_num($shifty);
 my $arrangement=$legend->{layout}//'horizontal';
 die 'Invalid legend layout' unless $arrangement eq 'horizontal'||$arrangement eq 'vertical';
 my $symbols=$legend->{symbols}//0;
 die 'Invalid legend symbols' if ref($symbols) || $symbols !~ /\A(?:0|1|true|false)\z/i;
 my @entries;
 if ($position ne 'none') {
  for my $o (sort {($a->{order}{legend}//0)<=>($b->{order}{legend}//0)} @{$req->{objects}//[]}) {
   next unless defined($o->{label}) && !ref($o->{label}) && length($o->{label});
   my $co=$req->{coordinates}{$o->{coordinates}//'main'}//{};
   my $ys=$side{$co->{y_axis}//'y'}//'left';
   push @entries,{label=>$o->{label},object=>$o,side=>($side_mode eq 'auto'?$ys:$side_mode)};
  }
 }
 my $legend_style=Xplot::Typography::merge($c->{style},$legend->{style});
 my $lf=Xplot::Typography::size($legend_style,12);
 my $symbol_on=$symbols =~ /\A(?:1|true)\z/i;
 # Preserve automatic horizontal requirements before wrapping the legend
 # at the requested width. Vertical requirements follow that wrapping.
 my $layout=$req->{layout}//{};
 my %metadata;
 my %fixed;
 for my $key (qw(plot_padding override_padding sync)) {
  next unless exists $layout->{$key};
  my $values=$layout->{$key};
  die "Invalid layout.$key" unless ref($values) eq 'HASH';
  for my $side (keys %$values) {
   my $v=$values->{$side};
   if ($key eq 'sync') {
    die "Invalid sync $side" unless $side =~ /\A(horizontal|vertical)\z/ && defined($v) && !ref($v) && $v =~ /\S/;
    $metadata{"sync-$side"}=$v;
   } else {
    die "Invalid padding_$side" unless exists($m{$side}) && is_num($v) && $v>=0;
    $fixed{$side}=0+$v;
    $metadata{"configured-padding-$side"}=fmt($v) if $key eq 'plot_padding';
   }
  }
 }
 my $apply=sub {
  my ($side,$extra)=@_;
  my $auto=$m{$side}-$extra;
  $auto=0 if $auto<0;
  $metadata{"padding-$side"}=fmt($auto);
  return unless exists $fixed{$side};
  die "Insufficient space for $side padding (need ".fmt($auto).")"
    if $fixed{$side}+1e-6<$auto;
  $m{$side}=$fixed{$side}+$extra;
 };
 $apply->($_,0) for qw(left right);
 my $avail=$w-$m{left}-$m{right};
 my $wrap=exists $legend->{wrap} ? $legend->{wrap} : 1;
 die 'Invalid legend wrap' unless defined($wrap) && !ref($wrap) && $wrap =~ /\A(?:0|1|true|false)\z/i;
 $wrap=$wrap =~ /^(1|true)$/i;
 my (%demand,%widest);
 for my $entry (@entries) {
  my $side=$entry->{side};
  my $width=$entry->{width}=Xplot::Typography::width($legend_style,$entry->{label},12)+12+($symbol_on?25:0);
  $demand{$side}+=$width;
  $widest{$side}=$width if $width>($widest{$side}//0);
 }
 my %limit=(left=>$avail-16,right=>$avail-16);
 if ($demand{left} && $demand{right}) {
  my $space=$avail-24;
  my $left=$space*$demand{left}/($demand{left}+$demand{right});
  $left=$widest{left} if $left<$widest{left};
  $left=$space-$widest{right} if $space-$left<$widest{right};
  @limit{qw(left right)}=($left,$space-$left);
 }
 my %rows=(left=>[],right=>[]);
 for my $side (qw(left right)) {
  my ($row,$used)=([],0);
  for my $entry (grep { $_->{side} eq $side } @entries) {
   my $width=$entry->{width};
   if (@$row && ($arrangement eq 'vertical' || ($wrap && $used+$width>$limit{$side}))) {push @{$rows{$side}},$row;($row,$used)=([],0)}
   push @$row,$entry;$used+=$width;
  }
  push @{$rows{$side}},$row if @$row;
 }
 # Stagger rows if even the two widest individual entries cannot coexist.
 if ($wrap && $arrangement eq 'horizontal' && $demand{left} && $demand{right}
     && $widest{left}+$widest{right}>$avail-24) {
  unshift @{$rows{right}},map {[]} @{$rows{left}};
 }
 my $nrows=@{$rows{left}}>@{$rows{right}}?scalar(@{$rows{left}}):scalar(@{$rows{right}});
 my $legend_height=$nrows ? $nrows*($lf+6)+10 : 0;
 my $reserve=$legend->{reserve}//1; die 'Invalid legend reserve' unless is_num($reserve)&&$reserve>=0&&$reserve<=1;
 my $radius=($c->{frame}//'rect') eq 'rounded' ? 8.4 : 0;
 my $top_inset=15-$radius;
 # All legend positions use the final frame and data rectangles.
 my $gap=5;
 my $bottom_extent=$needed{bottom};
 my $top_extent=$needed{top};
 my $legend_y;
 if ($outside && $legend_height) {
  my $space=($legend_height+$gap)*$reserve;
  if ($position eq 'bottom') {
   $m{bottom}=$bottom_extent+$radius if $m{bottom}<$bottom_extent+$radius;
   $m{bottom}+=$space;
  } else {
   my $minimum=($has_title?$ts*1.9:0)+$top_extent+$radius;
   $m{top}=$minimum if $m{top}<$minimum;
   $m{top}+=$space;
  }
 }
 $apply->($_,$radius) for qw(top bottom);
 my $pw=$w-$m{left}-$m{right}; my $ph=$h-$m{top}-$m{bottom};
 die 'Margins exceed canvas' unless $pw>0 && $ph>0;
 my $frame_box={x=>$m{left}+0,y=>$m{top}+0,width=>$pw+0,height=>$ph+0};
 if ($legend_height) {
  my $ft=$frame_box->{y}-$radius;
  my $fb=$frame_box->{y}+$frame_box->{height}+$radius;
  if ($outside) {
   $legend_y=$position eq 'top' ? $ft-$top_extent-$gap-$legend_height : $fb+$bottom_extent+$gap;
  } elsif ($position eq 'top') {
   $legend_y=$ft+15;
   my $reserved=($legend_height+$top_inset+$top_extent+$gap)*$reserve;
   $ph-=$reserved; $m{top}+=$reserved;
  } else {
   $legend_y=$fb-$gap-$legend_height;
   my $reserved=($legend_height+$gap+$bottom_extent+$gap-$radius)*$reserve;
   $ph-=$reserved;
  }
  die 'Legend exceeds canvas' unless $ph>0;
 }
 my (%positions,%placements);
 for my $pos (qw(left right top bottom)) {
  my $offset=0;
  for my $name (@{$groups{$pos}}) {
   my $place={side=>$pos,offset=>$offset,extent=>$extent{$name},date_row=>$date_rows{$name}//0}; push @{$placements{$name}},$place; $positions{$name}=$place if $pos eq $side{$name};
   $offset+=$extent{$name};
  }
 }
 return {metadata=>\%metadata,axis_spacing=>{tick_labels=>$tick_gap+0,titles=>$title_gap+0},width=>$w+0,height=>$h+0,box=>{x=>$m{left}+0,y=>$m{top}+0,width=>$pw+0,height=>$ph+0},frame_box=>$frame_box,legend=>{position=>$position,symbols=>$symbol_on,rows=>\%rows,height=>$legend_height,row_height=>$lf+6,layout=>$arrangement,outside=>$outside, y=>$legend_y, top_inset=>$top_inset, shiftx=>$shiftx, shifty=>$shifty},placements=>\%placements,axes=>\%positions};
}
1;

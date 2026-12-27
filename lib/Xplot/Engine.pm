########################################################################################
#
# Engine.pm
#
# FHEM module for Xplot
#
# Prof. Dr. Peter A. Henning and ChatGPT
#
# $Id: Engine.pm 2026-11-22 pahenning $
#
########################################################################################

package Xplot::Engine;
use Xplot::Typography;
use strict; use warnings;
use Xplot::Axis qw(is_num range ticks time_ticks);
use Xplot::Layout qw(calculate);
use Xplot::SVG ();
use Xplot::Data ();
use Xplot::Variables ();
sub _ranges {
 my ($axes,$values,@names)=@_;
 # Collect contributions before resolving any bounds, independent of hash order.
 my %extra;
 for my $name (@names) {
  my $spec=$axes->{$name}{range};
  next unless ref($spec) eq 'HASH' && exists $spec->{shared};
  die 'Invalid shared range' unless exists $spec->{axis} && defined($spec->{shared})
    && !ref($spec->{shared}) && $spec->{shared} =~ /\A(?:0|1|true|false)\z/i;
  next unless $spec->{shared} =~ /^(1|true)$/i;
  my %seen;
  my $root=$name;
  while (ref($axes->{$root}{range}) eq 'HASH' && exists $axes->{$root}{range}{axis}) {
   die "Circular axis range reference: $root" if $seen{$root}++;
   $root=$axes->{$root}{range}{axis};
   die "Unknown range axis $root" unless exists $axes->{$root};
  }
  push @{$extra{$root}},@{$values->{$name}//[]};
 }
 my (%ranges,%busy);
 my $get;
 $get=sub {
  my $name=shift;
  return $ranges{$name} if exists $ranges{$name};
  die "Circular axis range reference: $name" if $busy{$name}++;
  my $axis=$axes->{$name}//{};
  die "Axis variable cannot influence axis padding" if ($axis->{padding}//"") =~ /\$axis(?:min|max)\{/;
  my $spec=$axis->{range};
  die "Axis variable cannot influence axis range" if ref($spec) eq "HASH"
    && grep {defined($_)&&!ref($_)&&/\$axis(?:min|max)\{/} values %$spec;
  if (ref($spec) eq "HASH" && exists $spec->{axis}) {
   my $src=$spec->{axis};
   die "Unknown range axis $src" unless exists $axes->{$src};
   die "Conflicting range axis parameters" if grep {exists $spec->{$_}} qw(min max offset);
   die "Incompatible linked axis types" unless ($axis->{type}//"linear") eq ($axes->{$src}{type}//"linear");
   $ranges{$name}=[@{$get->($src)}];
  } else {
   my $data=$values->{$name}//[];
   $data=[@$data,@{$extra{$name}}] if $extra{$name};
   $ranges{$name}=range($axis,$data);
  }
  delete $busy{$name};
  return $ranges{$name};
 };
 $get->($_) for @names;
 undef $get;
 return %ranges;
}
sub _unused_axes {my ($axes,$x,$y)=@_;for my $n (keys %$axes){next if $x->{$n}||$y->{$n};my $pos=$axes->{$n}{position}//"";if($pos =~ /^(left|right)$/){$y->{$n}=1}elsif($pos =~ /^(top|bottom)$/){$x->{$n}=1}}}

#-----------------------------------------------
# Identify dataset object types
sub _data_type {
 my ($t)=@_;
 return defined($t) && $t =~ /\A(?:line|lines|steps|bars|needles|points(?::(?:diamond|circle|square|triangleup|triangledown|plus|cross|minus)(?::[0-9.]+)?)?|horizontalLineFrom|horizontalLineTo|cubic|quadratic|quadraticSmooth)\z/;
}
#-----------------------------------------------
# Check supported object types
sub _supported_type { my ($t)=@_; return _data_type($t) || (defined($t) && $t =~ /\A(?:hline|vline|rect|spiderweb|image|video|cylinder|pie|ring|text|point(?::(?:diamond|circle|square|triangleup|triangledown|plus|cross|minus)(?::[0-9.]+)?)?)\z/); }
#-----------------------------------------------
# Render a request with error handling
sub render {
 my ($req)=@_;
 my @panels;
 my $svg=eval { my $prepared=Xplot::Data::prepare($req); $prepared->{_interaction_panels}=\@panels if $req->{interaction}; Xplot::SVG::inline_styles(_render_dispatch($prepared)) };
 if ($@) { my $e=$@; $e =~ s/\s+at\s+\S+\s+line\s+\d+.*//s; return {api_version=>1,success=>0,error=>{code=>'RENDER_ERROR',message=>$e}} }
 return {api_version=>1,success=>1,output=>{format=>'svg',content=>$svg},warnings=>[], ($req->{latest} ? (latest=>$req->{latest}) : ()), ($req->{interaction} ? (interaction=>{ %{$req->{interaction}}, panels=>\@panels }) : ())};
}

# Multi-viewport composition. Each panel is rendered by the existing single-
# viewport pipeline. Axis ranges are computed once across all panels.
#-----------------------------------------------
# Dispatch and validate a render request
sub _render_dispatch {
 my ($req)=@_;
 die 'Request must be a hash' unless ref($req) eq 'HASH';
 die 'Unsupported API version' unless ($req->{api_version}//0)==1;
 my $vps=$req->{viewports}//{main=>{layout=>'auto'}};
 die 'Viewports must be a nonempty hash' unless ref($vps) eq 'HASH' && %$vps;
 return _render($req) if keys(%$vps)==1 && exists($vps->{main}) && !exists($vps->{main}{row}) && !exists($vps->{main}{column});
 die 'Padding and sync require a single main viewport'
   if grep {exists $req->{layout}{$_}} qw(plot_padding override_padding sync);
 die 'Transforms not implemented yet' if @{$req->{transforms}//[]};
 my $coords=$req->{coordinates}//{main=>{type=>'cartesian',viewport=>'main',x_axis=>'x',y_axis=>'y'}};
 my $axes=$req->{axes}//{}; my $datasets=$req->{datasets}//{};
 die 'Invalid coordinates/axes/datasets' unless ref($coords) eq 'HASH' && ref($axes) eq 'HASH' && ref($datasets) eq 'HASH';
 my $objects=$req->{objects}//[]; die 'Objects must be an array' unless ref($objects) eq 'ARRAY';
 my (%used_x,%used_y,%values,%by_vp,%c_by_vp);
 for my $cn (keys %$coords) {
  my $c=$coords->{$cn}; die "Invalid coordinate system $cn" unless ref($c) eq 'HASH' && ($c->{type}//'cartesian') eq 'cartesian';
  my $vp=$c->{viewport}//'main'; die "Unknown viewport $vp" unless exists $vps->{$vp};
  my ($xa,$ya)=($c->{x_axis}//'x',$c->{y_axis}//'y'); die 'Same axis used twice' if $xa eq $ya;
  die "Axis $xa used as both X and Y" if $used_y{$xa};
  die "Axis $ya used as both X and Y" if $used_x{$ya};
  $used_x{$xa}=1; $used_y{$ya}=1;
  $c_by_vp{$vp}{$cn}={%$c,viewport=>'main'};
 }
 for my $o (@$objects) {
  die 'Invalid object' unless ref($o) eq 'HASH';
  if (($o->{type}//'') =~ /^(?:spiderweb|image|video|cylinder|pie|ring)$/ || (($o->{type}//'') =~ /^(?:point(?::.*)?|text)$/ && (defined($o->{n}) || ($o->{coordinates}//'') eq 'relative'))) {my $vp=$o->{viewport}//'main';die "Unknown viewport $vp" unless exists $vps->{$vp};push @{$by_vp{$vp}},$o;next;}
  my $cn=$o->{coordinates}//'main'; my $c=$coords->{$cn}; die "Unknown coordinates $cn" unless $c;
  my $vp=$c->{viewport}//'main'; push @{$by_vp{$vp}}, {%$o,coordinates=>$cn};
  my ($xa,$ya)=($c->{x_axis}//'x',$c->{y_axis}//'y');
  if (($o->{type}//'') =~ /^(?:point(?::.*)?|text)$/) {if (($o->{autoscale}//0) =~ /^(?:1|true)$/i) {push @{$values{$xa}},$o->{x};push @{$values{$ya}},$o->{y};} next;}
  next if exists($o->{autoscale}) && !$o->{autoscale};
  my $type=$o->{type}//'';
  die "Unsupported object type: $type" unless _supported_type($type);
  if (_data_type($type)) {
   if (($o->{fill}//0) =~ /^(1|true)$/i) { push @{$values{$ya}},$o->{baseline}//0 unless $o->{baseline_dataset} || (($axes->{$ya}{type}//'') eq 'log' && !defined $o->{baseline}); if (my $bd=$o->{baseline_dataset}) {my $ds=$req->{datasets}{$bd}; die 'Missing baseline dataset' unless $ds; push @{$values{$ya}},map {$_->[1]} grep {ref($_) eq 'ARRAY' && is_num($_->[1])} @{$ds->{rows}}; } }
   my $d=$datasets->{$o->{dataset}//''}; die 'Missing dataset' unless ref($d) eq 'HASH' && ref($d->{columns}) eq 'ARRAY' && ref($d->{rows}) eq 'ARRAY';
   my %idx=map { $d->{columns}[$_]=>$_ } 0..$#{$d->{columns}};
   my ($xc,$yc)=($o->{x}//'x',$o->{y}//'y'); die 'Missing dataset column' unless exists $idx{$xc} && exists $idx{$yc};
   for my $r (@{$d->{rows}}) { next unless ref($r) eq 'ARRAY' && is_num($r->[$idx{$xc}]) && is_num($r->[$idx{$yc}]); push @{$values{$xa}},$r->[$idx{$xc}]; if ($type eq 'bars' && $o->{_prepared} && defined $o->{_shifted}) { my $shift=$r->[$idx{shift}]; next unless defined($shift) && is_num($shift); push @{$values{$ya}},$shift,$shift+$r->[$idx{$yc}]; } else {push @{$values{$ya}},$r->[$idx{$yc}];} }
  } elsif ($type eq 'rect') { if ($o->{autoscale}) {push @{$values{$xa}},grep {is_num($_)} @$o{qw(x1 x2)};push @{$values{$ya}},grep {is_num($_)} @$o{qw(y1 y2)};} } elsif ($type eq 'hline') { push @{$values{$ya}},$o->{y} if is_num($o->{y}) }
  else { push @{$values{$xa}},$o->{x} if is_num($o->{x}) }
 }
 _unused_axes($axes,\%used_x,\%used_y);
 my %ranges=_ranges($axes,\%values,keys(%used_x),keys(%used_y));
 Xplot::Variables::axis_apply($req,\%ranges);
 my $canvas=$req->{canvas}//{}; my ($w,$h)=($canvas->{width}//800,$canvas->{height}//400);
 die 'Invalid canvas dimensions' unless is_num($w) && is_num($h) && $w>0 && $h>0;
 my $lm=$canvas->{device_link}//'auto';$lm='auto' if $lm =~ /^(true|1)$/i;$lm='false' if $lm =~ /^(false|0)$/i;die 'Invalid canvas device_link' unless $lm =~ /^(auto|frame|canvas|false)$/;my $outer_link=$lm eq 'canvas' || ($lm eq 'auto' && (($canvas->{frame}//'rect') eq 'none' || ($canvas->{frame_color}//'') eq 'none'));
 my (%cells,$maxrow,$maxcol); ($maxrow,$maxcol)=(0,0);
 for my $vp (sort keys %$vps) {
  my $cfg=$vps->{$vp}; die "Invalid viewport $vp" unless ref($cfg) eq 'HASH';
  my ($row,$col)=($cfg->{row}//0,$cfg->{column}//0);
  die "Invalid grid location for $vp" unless $row =~ /\A\d+\z/ && $col =~ /\A\d+\z/ && $row<20 && $col<20;
  die "Overlapping viewport grid cells $row,$col" if $cells{"$row,$col"}++;
  $maxrow=$row if $row>$maxrow; $maxcol=$col if $col>$maxcol;
 }
 my $gap=$req->{layout}{viewport_gap}//12;
 die 'Invalid viewport gap' unless is_num($gap) && $gap>=0;
 my $title=defined($canvas->{title})?$canvas->{title}:'';
 my $ts=Xplot::Typography::merge($canvas->{style},$canvas->{title_style});my $fs=Xplot::Typography::size($ts,17);my $top=$title ne ''?$fs*2:0;
 my $cellw=($w-$gap*$maxcol)/($maxcol+1);
 my $cellh=($h-$top-$gap*$maxrow)/($maxrow+1);
 die 'Viewport cells too small' unless $cellw>0 && $cellh>0;
 my @out=('<?xml version="1.0" encoding="UTF-8"?>',
  '<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="'.Xplot::Axis::fmt($w).'" height="'.Xplot::Axis::fmt($h).'" viewBox="0 0 '.Xplot::Axis::fmt($w).' '.Xplot::Axis::fmt($h).'">',
  '<rect width="100%" height="100%" fill="'.Xplot::SVG::esc($canvas->{background}//'none').'"/>');
 push @out,'<text x="'.Xplot::Axis::fmt($w/2).'" y="'.Xplot::Axis::fmt($fs*1.4).'" '.Xplot::Typography::attrs($ts,17,$canvas->{foreground}//'#444').' text-anchor="middle">'.Xplot::SVG::esc($title).'</text>' if $title ne '';
 for my $vp (sort { ($vps->{$a}{row}//0)<=>($vps->{$b}{row}//0) || ($vps->{$a}{column}//0)<=>($vps->{$b}{column}//0) || $a cmp $b } keys %$vps) {
  my $cfg=$vps->{$vp}; my ($row,$col)=($cfg->{row}//0,$cfg->{column}//0);
  my $px=$col*($cellw+$gap); my $py=$top+$row*($cellh+$gap);
  my $cs=$c_by_vp{$vp}//{};
  die "Viewport $vp has no coordinate system" unless %$cs || (@{$by_vp{$vp}//[]} && !grep {!(($_->{type}//'') =~ /^(?:spiderweb|image|video|cylinder|pie|ring)$/ || (($_->{type}//'') =~ /^(?:point(?::.*)?|text)$/ && (defined($_->{n}) || ($_->{coordinates}//'') eq 'relative')))} @{$by_vp{$vp}});
  my (%panelaxes,%seen);
  for my $c (values %$cs) { $seen{$c->{x_axis}//'x'}=1; $seen{$c->{y_axis}//'y'}=1 }
  for (1..scalar(keys %ranges)) {for my $n (keys %ranges) {next if $seen{$n};my $r=$axes->{$n}{range};next unless ref($r) eq "HASH" && exists $r->{axis};my $src=$r->{axis};$seen{$n}=1 if $seen{$src};}}
  for my $name (keys %seen) { $panelaxes{$name}={%{$axes->{$name}//{}},range=>{min=>$ranges{$name}[0],max=>$ranges{$name}[1]}} }
  my $show=$cfg->{show_axes};
  if (defined $show) {
   die "Invalid show_axes for $vp" unless ref($show) eq 'ARRAY';
   my %visible=map { $_=>1 } @$show;
   die "Unknown visible axis in $vp" if grep { !$seen{$_} } keys %visible;
   # Hiding an axis requires renderer support, not merely blanking the label.
   # v5 therefore accepts all axes only; avoid silently rendering misleading ticks.
   die "Hiding axes not yet supported in $vp" if grep { !$visible{$_} } keys %seen;
  }
  my $subreq={interaction=>$req->{interaction},_interaction_panels=>$req->{_interaction_panels},_panel_id=>$vp,api_version=>1,canvas=>{width=>$cellw,height=>$cellh,background=>'none',plot_background=>($canvas->{plot_background}//'none'),title=>($cfg->{title}//''),style=>Xplot::Typography::merge($canvas->{style},$cfg->{style}),title_style=>$cfg->{title_style},frame=>($canvas->{frame}//'rect'),device_link=>$canvas->{device_link},device_link_color=>$canvas->{device_link_color},foreground=>($canvas->{foreground}//'#444'),grid_color=>($canvas->{grid_color}//'#e5e5e5'),frame_color=>($canvas->{frame_color}//'#444')},
    datasets=>$datasets,axes=>\%panelaxes,coordinates=>$cs,viewports=>{main=>{layout=>'auto'}},
    styles=>$req->{styles},objects=>$by_vp{$vp}//[],(exists $req->{grid} ? (grid=>$req->{grid}) : ()),(exists $req->{legend} ? (legend=>$req->{legend}) : ()),layout=>{%{$req->{layout}//{}}}};
  if ($vp eq (sort { ($vps->{$a}{row}//0)<=>($vps->{$b}{row}//0) || ($vps->{$a}{column}//0)<=>($vps->{$b}{column}//0) || $a cmp $b } keys %$vps)[0]) { $subreq->{device_link}=$req->{device_link} unless $outer_link }
  my $svg=_render($subreq);
  $svg =~ s/\A<\?xml[^>]*>\s*//;
  $svg =~ s/\A<svg\s+[^>]*>// or die 'Invalid panel SVG';
  $svg =~ s!</svg>\s*\z!! or die 'Invalid panel SVG ending';
  my $clipid='plot-area-'.join('-',unpack('H*',$vp));
  $svg =~ s/plot-area/$clipid/g;
  push @out,'<svg x="'.Xplot::Axis::fmt($px).'" y="'.Xplot::Axis::fmt($py).'" width="'.Xplot::Axis::fmt($cellw).'" height="'.Xplot::Axis::fmt($cellh).'" viewBox="0 0 '.Xplot::Axis::fmt($cellw).' '.Xplot::Axis::fmt($cellh).'">'.$svg.'</svg>';
 }
 if ($outer_link && ref($req->{device_link}) eq 'HASH' && defined $req->{device_link}{href}) {my $l=$req->{device_link};my $href=Xplot::SVG::esc($l->{href});my $title=Xplot::SVG::esc($l->{title});my $color=Xplot::SVG::esc($canvas->{device_link_color}//$canvas->{grid_color}//'#e5e5e5');push @out,'<a class="xplot-device-link" href="'.$href.'" xlink:href="'.$href.'" target="_top" cursor="pointer" aria-label="'.$title.'"><title>'.$title.'</title><path d="M 0,0 H 15 A 15,15 0 0 0 0,15 Z" fill="'.$color.'"/><rect width="15" height="15" fill="transparent" pointer-events="all"/></a>';}
 push @out,'</svg>';
 return join("\n",@out)."\n";
}

#-----------------------------------------------
# Render the prepared plot
sub _render {
 my ($req)=@_; die 'Request must be a hash' unless ref($req) eq 'HASH';
 die 'Unsupported API version' unless ($req->{api_version}//0)==1;
 die 'Transforms not implemented yet' if @{$req->{transforms}//[]};
 my $objects=$req->{objects}//[]; die 'Objects must be an array' unless ref($objects) eq 'ARRAY';
 my $coords=$req->{coordinates}//{main=>{type=>'cartesian',viewport=>'main',x_axis=>'x',y_axis=>'y'}};
 my $radial=@$objects && !grep {!(($_->{type}//'') =~ /^(?:spiderweb|image|video|cylinder|pie|ring)$/ || (($_->{type}//'') =~ /^(?:point(?::.*)?|text)$/ && (defined($_->{n}) || ($_->{coordinates}//'') eq 'relative')))} @$objects;
 $coords={} if $radial && !grep { defined($_->{coordinates}) && $_->{coordinates} ne 'relative' && ($_->{type}//'') =~ /^(image|video|cylinder|pie|ring)$/ } @$objects;
 die 'Coordinates must be a hash' unless ref($coords) eq 'HASH' && (%$coords || $radial);
 my $vps=$req->{viewports}//{main=>{layout=>'auto'}};
 die 'Only one viewport supported' unless ref($vps) eq 'HASH' && keys(%$vps)==1 && exists $vps->{main};
 my $axes=$req->{axes}//{}; die 'Axes must be a hash' unless ref($axes) eq 'HASH';
 my (%values,%used_x,%used_y);
 for my $name (keys %$coords) {
  my $c=$coords->{$name}; die "Invalid coordinates $name" unless ref($c) eq 'HASH' && ($c->{type}//'cartesian') eq 'cartesian' && ($c->{viewport}//'main') eq 'main';
  my ($x,$y)=($c->{x_axis}//'x',$c->{y_axis}//'y');
  die "Coordinate system $name uses same axis twice" if $x eq $y;
  $used_x{$x}=1; $used_y{$y}=1;
 }
 for my $o (@$objects) {
  die 'Invalid object' unless ref($o) eq 'HASH';
  my $type=$o->{type}//''; die "Unsupported object type: $type" unless _supported_type($type);
  next if $type =~ /^(?:spiderweb|image|video|cylinder|pie|ring)$/ || ($type =~ /^(?:point(?::.*)?|text)$/ && (defined($o->{n}) || ($o->{coordinates}//'') eq 'relative'));
  my $cn=$o->{coordinates}//'main'; my $c=$coords->{$cn}; die "Unknown coordinates: $cn" unless $c;
  my ($xa,$ya)=($c->{x_axis}//'x',$c->{y_axis}//'y');
  my $d;
  if ($type =~ /^(?:point(?::.*)?|text)$/) {if (($o->{autoscale}//0) =~ /^(?:1|true)$/i) {push @{$values{$xa}},$o->{x};push @{$values{$ya}},$o->{y};} next;}
  if ($type eq 'rect') { if ($o->{autoscale}) {push @{$values{$xa}},grep {is_num($_)} @$o{qw(x1 x2)};push @{$values{$ya}},grep {is_num($_)} @$o{qw(y1 y2)};} next; }
  if ($type eq 'spiderweb') {next;}
  if (_data_type($type)) {
   if (($o->{fill}//0) =~ /^(1|true)$/i) { push @{$values{$ya}},$o->{baseline}//0 unless $o->{baseline_dataset} || (($axes->{$ya}{type}//'') eq 'log' && !defined $o->{baseline}); if (my $bd=$o->{baseline_dataset}) {my $ds=$req->{datasets}{$bd}; die 'Missing baseline dataset' unless $ds; push @{$values{$ya}},map {$_->[1]} grep {ref($_) eq 'ARRAY' && is_num($_->[1])} @{$ds->{rows}}; } }
   $d=$req->{datasets}{$o->{dataset}//''}; die 'Missing dataset' unless ref($d) eq 'HASH' && ref($d->{columns}) eq 'ARRAY' && ref($d->{rows}) eq 'ARRAY';
   my %idx=map { $d->{columns}[$_]=>$_ } 0..$#{$d->{columns}};
   my ($xc,$yc)=($o->{x}//'x',$o->{y}//'y'); die 'Missing dataset column' unless exists $idx{$xc} && exists $idx{$yc};
   next if exists $o->{autoscale} && !$o->{autoscale};
   for my $r (@{$d->{rows}}) {
    next unless ref($r) eq 'ARRAY' && is_num($r->[$idx{$xc}]) && is_num($r->[$idx{$yc}]);
    push @{$values{$xa}},$r->[$idx{$xc}]; if ($type eq 'bars' && $o->{_prepared} && defined $o->{_shifted}) { my $shift=$r->[$idx{shift}]; next unless defined($shift) && is_num($shift); push @{$values{$ya}},$shift,$shift+$r->[$idx{$yc}]; } else {push @{$values{$ya}},$r->[$idx{$yc}];}
   }
  } elsif (!exists $o->{autoscale} || $o->{autoscale}) {
   push @{$values{$ya}},$o->{y} if $type eq 'hline' && is_num($o->{y});
   push @{$values{$xa}},$o->{x} if $type eq 'vline' && is_num($o->{x});
  }
 }
 _unused_axes($axes,\%used_x,\%used_y);
 my %ranges=_ranges($axes,\%values,keys(%used_x),keys(%used_y)); my %tickvals;
 Xplot::Variables::axis_apply($req,\%ranges);
 for my $name (keys(%used_x),keys(%used_y)) {
  my $cfg=$axes->{$name}//{}; die "Invalid axis config $name" unless ref($cfg) eq 'HASH';
  $tickvals{$name}=($cfg->{type}//'linear') eq 'time'
    ? time_ticks($ranges{$name}, ($req->{canvas}{width}//800)-160, 12)
    : ticks($ranges{$name},$cfg);
 }
 my $vp=$vps->{main};my $cv=$req->{canvas}//{};my $st=Xplot::Typography::merge($cv->{style},$vp->{style});$req={%$req,canvas=>{%$cv,style=>$st},objects=>[map {my $o=$_;my $type=$o->{type}//"";$type=~s/:.*//;my $os={%{$req->{styles}{$type}//{}},%{$o->{style}//{}}};$os->{text_fill}=$os->{fill} if $type eq "text" && defined($os->{fill}) && !defined($os->{text_fill});my $t=Xplot::Typography::merge($st,$os);+{%$o,style=>{%$os,%$t}}} @$objects]};
 my $layout=calculate($req,\%tickvals,\%used_x,\%used_y,\%ranges);
 return Xplot::SVG::render($req,$layout,\%ranges,\%tickvals,$coords,\%used_x,\%used_y);
}
1;

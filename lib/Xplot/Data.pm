########################################################################################
#
# Data.pm
#
# FHEM module for Xplot
#
# Prof. Dr. Peter A. Henning and ChatGPT
#
# $Id: Data.pm 2026-11-22 pahenning $
#
########################################################################################
package Xplot::Data;
use strict; use warnings;
use Exporter 'import'; our @EXPORT_OK=qw(value_at prepare);
use Xplot::Axis qw(is_num);
use Xplot::Variables ();
use Xplot::Expression qw(compile_expression evaluate_expression);
#-----------------------------------------------
# Extract a dataset series
sub _series {
 my ($d,$xc,$yc)=@_;
 die 'Missing dataset' unless ref($d) eq 'HASH' && ref($d->{columns}) eq 'ARRAY' && ref($d->{rows}) eq 'ARRAY';
 my %idx=map { $d->{columns}[$_]=>$_ } 0..$#{$d->{columns}};
 die "Missing dataset column $xc or $yc" unless exists($idx{$xc}) && exists($idx{$yc});
 my @points;
 for my $r (@{$d->{rows}}) {next unless ref($r) eq 'ARRAY' && is_num($r->[$idx{$xc}]) && is_num($r->[$idx{$yc}]); push @points,[0+$r->[$idx{$xc}],0+$r->[$idx{$yc}]]}
 return \@points;
}
#-----------------------------------------------
# Find or interpolate a series value
sub value_at {
 my ($series,$x,$mode)=@_; $mode//= 'same';
 die 'Invalid x_values' unless $mode eq 'same'||$mode eq 'interpolate';
 return undef unless @$series;
 # sorted unique coordinates, last reading wins for duplicate timestamps
 my %at=map { $_->[0]=>$_->[1] } @$series;
 return $at{$x} if exists $at{$x};
 return undef if $mode eq 'same';
 my @xs=sort {$a<=>$b} keys %at;
 return undef if $x<$xs[0] || $x>$xs[-1];
 my ($lo,$hi)=(0,$#xs);
 while ($hi-$lo>1) {my $mid=int(($hi+$lo)/2); if ($xs[$mid]<$x) {$lo=$mid} else {$hi=$mid}}
 return undef if $xs[$hi]==$xs[$lo];
 return $at{$xs[$lo]}+($at{$xs[$hi]}-$at{$xs[$lo]})*($x-$xs[$lo])/($xs[$hi]-$xs[$lo]);
}
#-----------------------------------------------
# Resolve constant last-value references for direct engine requests too.
sub _last {
 my ($datasets,$id,$col,$precision)=@_;
 my $d=$datasets->{$id} or die "Unknown statistics dataset '$id'";
 $col //= (grep {$_ eq 'y'} @{$d->{columns}}) ? 'y' : $d->{columns}[1];
 my $v=Xplot::Variables::_stats($d,$col)->{currval};
 die "Missing statistics data for $id.$col" unless defined $v;
 die 'Precision out of range' if defined($precision) && $precision>12;
 return defined($precision)?sprintf("%.${precision}f",$v):$v;
}
# Prepare datasets for rendering
sub prepare {
 my ($req)=@_;
 my $datasets=$req->{datasets}//{}; my $coords=$req->{coordinates}//{main=>{x_axis=>'x',y_axis=>'y'}};
 my @objects;
 for my $orig (@{$req->{objects}//[]}) {
  my $o={%$orig}; push @objects,$o;
  if (exists $o->{order}) {die 'Invalid order' unless ref($o->{order}) eq 'HASH';for my $k (keys %{$o->{order}}) {die 'Invalid order value' unless $k =~ /\A(?:draw|legend)\z/ && defined($o->{order}{$k}) && $o->{order}{$k}=~/\A[+-]?\d+\z/}}
  my $type=$o->{type}//'';
  if ($type =~ /^(?:point(?::.*)?|text)$/) {
   if (defined $o->{coordinates}) {
    delete $o->{n}; # Explicit Cartesian or relative coordinates win.
   } elsif (!defined $o->{n}) {
    my $vp=$o->{viewport}//(exists($coords->{main}) ? $coords->{main}{viewport} : undef)//'main';
    my @names=sort grep { ($coords->{$_}{viewport}//'main') eq $vp } keys %$coords;
    if (!defined($req->{coordinates}) && !keys %{$req->{axes}//{}}) {
     @names=();
    }
    $o->{coordinates}=(grep {$_ eq 'main'} @names) ? 'main' : ($names[0]//'relative');
   }
  }
  my $co=$coords->{$o->{coordinates}//'main'}//{};
  for my $pair ([ $co->{x_axis}//'x', qw(x1 x2 fill_from fill_to), ($type =~ /^(?:point(?::.*)?|text)$/ ? ("x") : ()) ],[$co->{y_axis}//'y',qw(y1 y2), ($type =~ /^(?:point(?::.*)?|text)$/ ? ("y") : ())]) {
   my ($axis,@fields)=@$pair;
   for my $k (@fields) {next unless defined $o->{$k};next if is_num($o->{$k}) || $o->{$k}=~/\$axis(?:min|max)\{/;
    die "Invalid coordinate $k" unless ($req->{axes}{$axis}{type}//'linear') eq 'time' && $o->{$k}=~/\A(\d{4})-(\d\d)-(\d\d)(?:[ T_](\d\d):(\d\d)(?::(\d\d))?)?\z/;
    require Time::Local; $o->{$k}=Time::Local::timelocal($6//0,$5//0,$4//0,$3,$2-1,$1);
   }
  }
  next if $type =~ /^(?:point(?::.*)?|text)$/ || $type eq 'hline' ||$type eq 'vline'||$type eq 'rect'||$type =~ /^(?:spiderweb|image|video|cylinder|pie|ring)$/;
  my $cn=$o->{coordinates}//'main';die "Unknown coordinates $cn" unless exists $coords->{$cn};
  my $mode=$o->{x_values}//'same';die 'Invalid x_values' unless $mode eq 'same'||$mode eq 'interpolate';
  my $main=$o->{dataset}//'';my $d=$datasets->{$main};die 'Missing dataset' unless ref($d) eq 'HASH';
  my %idx=map {$d->{columns}[$_]=>$_} 0..$#{$d->{columns}};
  my $xc=$o->{x}//'x';my $yc=$o->{y}//'y';
  next if exists($idx{$xc}) && exists($idx{$yc}) && !defined($o->{function}) && !defined($o->{x_dataset}) && !defined($o->{shift_dataset});
  my $compile=sub {my ($key,$expr,$cols)=@_;my @r=eval {
    $expr =~ s/\$(?:lastval|currval)\{([A-Za-z_][A-Za-z0-9_]*)(?:\.([A-Za-z_][A-Za-z0-9_]*))?(?::(\d+))?\}/_last($datasets,$1,$2,$3)/ge;
    compile_expression($expr,$cols)
   };if($@){my $err=$@;die "objects[".scalar(@objects)."] ($type, dataset $main): invalid expression for $key: $expr: $err";}return @r;};
  my ($xt,$xr)=$compile->("x",$xc,\%idx);my ($yt,$yr)=$compile->("y",$yc,\%idx);
  my ($tree,$refs);if (defined $o->{function}) {($tree,$refs)=$compile->("function",$o->{function},undef);}
  my %needed=map {$_=>1} (@$xr,@$yr,($refs?@$refs:()),(defined $o->{x_dataset}?$o->{x_dataset}:()),(defined $o->{shift_dataset}?$o->{shift_dataset}:()));
  my $keyx=exists($idx{$xc})?$xc:exists($idx{x})?'x':$d->{columns}[0];
  my $keyy=exists($idx{$yc})?$yc:exists($idx{y})?'y':$d->{columns}[1];
  my %series;
  for my $id (keys %needed) {
   my $other=$datasets->{$id};die "Unknown referenced dataset $id" unless $other;
   my %ci=map {$_=>1} @{$other->{columns}};
   $series{$id}=_series($other,$ci{$keyx}?$keyx:$other->{columns}[0],$ci{$keyy}?$keyy:$other->{columns}[1]);
  }
  die 'x_dataset is supported only for lines and points' if defined($o->{x_dataset}) && $type !~ /\A(?:lines|points(?::.*)?)\z/;
  die 'shift_dataset is only valid for bars' if $type ne 'bars' && defined $o->{shift_dataset};
  die 'x_dataset requires a linear X axis' if defined($o->{x_dataset}) && ($req->{axes}{$coords->{$cn}{x_axis}//'x'}{type}//'linear') ne 'linear';
  my @rows;
  for my $pt (@{$d->{rows}}) {
   my %cols=map {$_=> (is_num($pt->[$idx{$_}])?0+$pt->[$idx{$_}]:undef)} keys %idx;
   my $x=$cols{$keyx};my %vars;my $missing=0;
   for my $id (keys %needed) {my $v=$id eq $main?$cols{$keyy}:defined($x)?value_at($series{$id},$x,$mode):undef;if (!defined $v) {$missing=1;last} $vars{$id}=$v}
   if ($missing) {push @rows,[undef,undef,undef];next}
   my $yy=defined($tree)?evaluate_expression($tree,\%vars,\%cols):evaluate_expression($yt,\%vars,\%cols);
   my $xx=defined($o->{x_dataset})?$vars{$o->{x_dataset}}:evaluate_expression($xt,\%vars,\%cols);
   if (!is_num($xx)||!is_num($yy)) {push @rows,[undef,undef,undef];next}
   my $shift=defined($o->{shift_dataset})?$vars{$o->{shift_dataset}}:0;
   push @rows,[$xx,$yy,$shift];
  }
  my $id='__xplot_prepared_'.scalar(@objects);
  $datasets={%$datasets,$id=>{columns=>['x','y','shift'],rows=>\@rows}};
  $o->{_shifted}=1 if $type eq 'bars' && defined $o->{shift_dataset};
  $o->{dataset}=$id;delete @$o{qw(function x_dataset shift_dataset x y)};
  $o->{_prepared}=1;
 }
 return {%$req,datasets=>$datasets,objects=>\@objects};
}
1;

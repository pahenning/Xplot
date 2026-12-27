########################################################################################
#
# Axis.pm
#
# FHEM module for Xplot
#
# Prof. Dr. Peter A. Henning and ChatGPT
#
# $Id: Axis.pm 2026-11-21 pahenning $
#
########################################################################################

package Xplot::Axis;
use strict; use warnings;
use Exporter 'import'; our @EXPORT_OK=qw(is_num range range_spec ticks time_ticks fmt subticks calendar_period);
#-----------------------------------------------
# Check whether a value is numeric
sub is_num { defined($_[0]) && !ref($_[0]) && $_[0] =~ /\A[+-]?(?:\d+(?:\.\d*)?|\.\d+)(?:[eE][+-]?\d+)?\z/ && abs($_[0]) < 1e300 }
#-----------------------------------------------
# Format a numeric value
sub fmt { sprintf('%.9g', abs($_[0]) < 1e-12 ? 0 : $_[0]) }
# Numeric ranges accept the legacy mapping or a compact scalar.
#-----------------------------------------------
# Parse an axis range specification
sub range_spec {
 my ($r)=@_; return {} unless defined $r;
 return $r if ref($r) eq 'HASH';
 die 'Invalid numeric range' if ref($r);
 my $n=qr/[+-]?(?:\d+(?:\.\d*)?|\.\d+)(?:[eE][+-]?\d+)?/;
 my $u=qr/(?:\d+(?:\.\d*)?|\.\d+)(?:[eE][+-]?\d+)?/;
 if ($r =~ /\A\s*($n|auto)\s+($n|auto)(?:\s+([+-])\s*($u))?\s*\z/) {
  return {min=>$1 eq "auto"?undef:$1,max=>$2 eq "auto"?undef:$2,offset=>defined($3)?($3 eq '-'?-1:1)*$4:0};
 }
 if ($r =~ /\A\s*auto(?:\s+([+-])\s*($u))?\s*\z/) {
  return {offset=>defined($1)?($1 eq '-'?-1:1)*$2:0};
 }
 die "Invalid numeric range: $r";
}
#-----------------------------------------------
# Determine axis limits
sub range {
 my ($cfg,$vals)=@_; die 'Only linear/time/log axes supported' unless ($cfg->{type}//'linear') =~ /\A(?:linear|time|log)\z/;
 my $log=($cfg->{type}//'linear') eq 'log'; my @v=grep { is_num($_) && (!$log || $_>0) } @$vals; my ($lo,$hi)=$log?(1,10):(0,1);
 if (@v) { ($lo,$hi)=($v[0],$v[0]); for (@v) { $lo=$_ if $_<$lo; $hi=$_ if $_>$hi } }
 my $r=($cfg->{type}//'linear') eq 'time' ? ($cfg->{range}//{}) : range_spec($cfg->{range}); $lo=$r->{min} if defined $r->{min}; $hi=$r->{max} if defined $r->{max};
 die 'Invalid axis range' unless is_num($lo) && is_num($hi);
 die 'Log range must be positive' if $log && ($lo<=0 || $hi<=0);
 if ($lo >= $hi) {
  my $numeric=($cfg->{type}//'linear') ne 'time';
  my $fixed_min=$numeric && defined $r->{min};
  my $fixed_max=$numeric && defined $r->{max};
  die 'Invalid axis range' if $fixed_min && $fixed_max;
  if ($fixed_min) { $hi=$log ? $lo*10 : $lo+.5 }
  elsif ($fixed_max) { $lo=$log ? $hi/10 : $hi-.5 }
  elsif ($lo==$hi) {
   if ($log) {$lo/=10;$hi*=10} else {$lo-=.5;$hi+=.5}
  }
 }
 die 'Invalid axis range' unless $lo<$hi;
 my $offset=$r->{offset}//0;
 die 'Invalid axis offset' unless is_num($offset);
 ($lo,$hi)=($lo+$offset,$hi+$offset);
 die 'Invalid shifted axis range' unless is_num($lo) && is_num($hi) && $lo<$hi;
 die 'Log range must be positive' if $log && $lo<=0; return [$lo+0,$hi+0];
}
# Calendar-aligned time ticks.  The number of labels is bounded both by
# the configured maximum and by the available horizontal space.
# Recognize complete local calendar periods, including DST transitions.
#-----------------------------------------------
# Identify a calendar-aligned period
sub calendar_period {
 my ($r)=@_; return '' unless ref($r) eq 'ARRAY';
 my @a=localtime($r->[0]); my @b=localtime($r->[1]);
 return '' if grep {$_ != 0} (@a[0..2],@b[0..2]);
 require Time::Local;
 return 'day' if Time::Local::timelocal_nocheck(0,0,0,$a[3]+1,$a[4],$a[5])==$r->[1];
 return '' unless $a[3]==1 && $b[3]==1;
 my $months=12*($b[5]-$a[5])+$b[4]-$a[4];
 return 'year' if $months==12;
 return 'months' if $months>=2 && $months<12;
 return 'month' if $months==1;
 return '';
}
#-----------------------------------------------
# Generate time-axis ticks
sub time_ticks {
 my ($r,$pixel_width,$max_ticks)=@_;
 my ($lo,$hi)=@$r;
 $max_ticks=12 unless defined $max_ticks;
 $pixel_width=800 unless defined $pixel_width;
 my $capacity=int($pixel_width/65);
 $capacity=2 if $capacity<2;
 $capacity=$max_ticks if $capacity>$max_ticks;
 my $period=calendar_period($r);
 my @d=localtime($lo);
 my @end=localtime($hi);
 my $count=12*($end[5]-$d[5])+$end[4]-$d[4];
 if ($count>=2 && $d[3]==1 && $end[3]==1 && !grep {$_!=0} (@d[0..2],@end[0..2])) {
  require Time::Local;
  my $stride=1;
  if ($count>12) {
   my $needed=int(($count-1)/($capacity || 1))+1;
   ($stride)=grep {$_>=$needed} (1,2,3,6,12,24,36,60,120,12*int(($needed+11)/12));
  }
  my @ticks;
  for (my $i=0;$i<$count;$i+=$stride) {
   my $m=$d[4]+$i;
   push @ticks,Time::Local::timelocal_nocheck(0,0,0,1,$m%12,1900+$d[5]+int($m/12));
  }
  return \@ticks;
 }
 my @steps=(900,1800,3600,7200,10800,21600,43200,86400,
            172800,604800,1209600,2592000,7776000,31536000);
 for my $step (@steps) {
  my @t;
  if ($step < 86400) {
   # Align to a local wall-clock quarter-hour/hour boundary.
   my @lt=localtime($lo);
   my $minute_of_day=$lt[2]*60+$lt[1];
   my $step_minutes=int($step/60);
   my $aligned=int($minute_of_day/$step_minutes)*$step_minutes;
   my $hour=int($aligned/60); my $minute=$aligned%60;
   require Time::Local;
   my $start=Time::Local::timelocal(0,$minute,$hour,$lt[3],$lt[4],$lt[5]);
   for (my $t=$start; $t<=$hi+$step && @t<=200; $t+=$step) {
    push @t,$t if $t>=$lo-0.01 && $t<=$hi+0.01;
   }
  } elsif ($step >= 2592000) {
   require Time::Local;
   my @lt=localtime($lo);
   my $months=$step>=31536000 ? 12 : $step>=7776000 ? 3 : 1;
   my $start=Time::Local::timelocal(0,0,0,1,$lt[4],$lt[5]);
   for my $i (0..200) {
    my @d=localtime($start);
    my $t=Time::Local::timelocal_nocheck(0,0,0,1,$d[4]+$i*$months,$d[5]);
    last if $t>$hi;
    push @t,$t if $t>=$lo;
   }
  } else {
   require Time::Local;
   my @lt=localtime($lo);
   my $start=Time::Local::timelocal(0,0,0,$lt[3],$lt[4],$lt[5]);
   # Calendar days: advance using local midnight (DST-safe).
   my $days=int($step/86400);
   for my $i (0..200) {
    my @d=localtime($start);
    my $t=Time::Local::timelocal_nocheck(0,0,0,$d[3]+$i*$days,$d[4],$d[5]);
    last if $t>$hi;
    push @t,$t if $t>=$lo;
   }
  }
  @t=grep {$_<$hi} @t if $period eq 'month';
  return \@t if @t>=2 && @t<=$capacity;
 }
 return [($lo+$hi)/2];
}
#-----------------------------------------------
# Find a manual tick label
sub tick_label {
 my ($v,$cfg)=@_;
 if (exists $cfg->{ticks}) { for my $pair (@{$cfg->{ticks}}) { return $pair->[1] if ref($pair) eq "ARRAY" && $pair->[0]==$v } }
 return fmt($v);
}
#-----------------------------------------------
# Determine the additional date label
sub date_label {
 my ($r,$cfg)=@_;
 my $flag=$cfg->{date_label}//1;
 die 'Invalid date_label flag' if ref($flag) || $flag !~ /\A(?:0|1|true|false)\z/i;
 return '' if $flag =~ /\A(?:0|false)\z/i;
 return calendar_period($r);
}
#-----------------------------------------------
# Generate numeric major ticks
sub ticks {
 my ($r,$cfg)=@_; $cfg//={};
 if (exists $cfg->{ticks}) {
  die 'Invalid manual ticks' unless ref($cfg->{ticks}) eq 'ARRAY';
  my %seen;
  my @manual=map {ref($_)?$_:[$_,$_]} @{$cfg->{ticks}};
  for my $p (@manual) { die 'Invalid or duplicate manual tick' unless ref($p) eq 'ARRAY' && @$p==2 && is_num($p->[0]) && defined($p->[1]) && !ref($p->[1]) && !$seen{0+$p->[0]}++; }
  return [sort {$a<=>$b} map {0+$_->[0]} grep {$_->[0]>=$r->[0] && $_->[0]<=$r->[1]} @manual];
 }
 if (($cfg->{type}//'') eq 'log') { my ($l,$h)=map {log($_)/log(10)} @$r; my $step=int(($h-$l)/10)+1; my @t=grep {$_ >= $r->[0] && $_ <= $r->[1]} map {10**$_} grep {$_ % $step == 0} (int($l)-1..int($h)+1); return @t>=2?\@t:[$r->[0],$r->[1]]; }
 my ($lo,$hi)=@$r; my $raw=($hi-$lo)/6;
 my $pow=10**int(log($raw)/log(10)); $pow/=10 if $pow>$raw;
 my $step; for my $m (1,2,2.5,5,10) { if ($m*$pow >= $raw) { $step=$m*$pow; last } }
 my $start=int($lo/$step)*$step; $start-=$step if $start>$lo;
 my @out; for my $i (0..100) { my $v=$start+$i*$step; next if $v<$lo-1e-9*$step; last if $v>$hi+1e-9*$step; push @out, $v+0 }
 return \@out;
}
# Minor ticks are calendar aligned for time axes and subdivisions of major ticks otherwise.
#-----------------------------------------------
# Generate minor ticks
sub subticks {
 my ($r,$major,$cfg,$pixels)=@_;
 if (($cfg->{type}//'') eq 'log') {
  my $flag=$cfg->{subticks}//'auto'; return [] if !ref($flag) && $flag =~ /^(?:0|false)$/i;
  my ($lo,$hi)=@$r; my $span=(log($hi)-log($lo))/log(10); my $pp=$pixels/$span;
  my @m=ref($flag) eq 'ARRAY' ? @$flag : !ref($flag) && $flag =~ /^(?:auto|true|1)$/i ? ($pp>=150?(2..9):$pp>=80?(2,3,5,7):$pp>=40?(2,5):()) : die 'Invalid logarithmic subticks';
  die 'Invalid logarithmic subtick multiplier (expected 1 < m < 10)' if grep {!is_num($_)||$_<=1||$_>=10} @m;
  my %seen; my @out; for my $n (int(log($lo)/log(10))-1..int(log($hi)/log(10))+1) {for my $m (sort {$a<=>$b} @m) {my $v=$m*10**$n; next if $v<$lo || $v>$hi || $seen{$v}++ || grep {abs(log($_)-log($v))<1e-10} @$major; push @out,$v;}}
  return \@out;
 }
 return [] if exists $cfg->{ticks};
 my $flag=$cfg->{subticks}//1;
 die 'Invalid subticks flag' if ref($flag) || $flag !~ /\A(?:0|1|true|false)\z/i;
 return [] if $flag =~ /\A(?:0|false)\z/i;
 my ($lo,$hi)=@$r; my $span=$hi-$lo; my @c;
 if (($cfg->{type}//'linear') eq 'time') {
  require Time::Local;
  my @lt=localtime($lo);
  if ($span<=3*86400) {
   my $step=$span<=3700?300:$span<=6*3600?900:$span<=26*3600?3600:21600;
   my $start=$lo-$lt[0]-60*($lt[1]%($step<3600?$step/60:60));
   $start-=3600*($lt[2]%($step/3600)) if $step>3600;
   for(my $t=$start;$t<=$hi;$t+=$step){push @c,$t if $t>=$lo;}
  } elsif ($span<=93*86400) {
   for my $i (0..100) {my $t=Time::Local::timelocal_nocheck(0,0,0,$lt[3]+$i,$lt[4],$lt[5]);last if $t>$hi;push @c,$t if $t>=$lo;}
  } else {
   my $step=$span<=370*86400?1:$span<=3*366*86400?3:12;
   for my $i (0..200) {my $t=Time::Local::timelocal_nocheck(0,0,0,1,$lt[4]+$i*$step,$lt[5]);last if $t>$hi;push @c,$t if $t>=$lo;}
  }
 } else {
  return [] unless @$major>=2;
  my $step=$major->[1]-$major->[0];
  my $mant=$step/10**int(log($step)/log(10)); $mant*=10 if $mant<1-1e-8;
  my $minor=$step/(abs($mant-2)<1e-7?4:5);
  my $start=$major->[0]+int(($lo-$major->[0])/$minor)*$minor;
  for my $i (0..200) {my $v=$start+$i*$minor;last if $v>$hi+$minor*1e-8;push @c,$v if $v>=$lo-$minor*1e-8;}
 }
 my @out; my $gap=3*$span/($pixels||1);
 for my $v (@c) {next if grep {abs($_-$v)<$gap} @$major;next if @out && $v-$out[-1]<$gap;push @out,$v;}
 return \@out;
}
1;

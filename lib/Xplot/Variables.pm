########################################################################################
#
# Variables.pm
#
# FHEM module for Xplot
#
# Prof. Dr. Peter A. Henning and ChatGPT
#
# $Id: Variables.pm 2026-11-22 pahenning $
#
########################################################################################
package Xplot::Variables;
use strict;
use warnings;
use POSIX qw(strftime);
use Xplot::Axis qw(is_num);
use Xplot::Expression qw(compile_expression evaluate_expression);

#-----------------------------------------------
# Calculate dataset statistics
sub _stats {
  my ($data,$column) = @_;
  my %ix=map { $data->{columns}[$_] => $_ } 0..$#{$data->{columns}};
  die "Unknown statistics column '$column'" unless exists $ix{$column};
  my $i=$ix{$column};
  my $xi=exists $ix{x} ? $ix{x} : 0;
  my @valid;
  for my $row (@{$data->{rows}}) {
    next unless ref($row) eq 'ARRAY' && is_num($row->[$i]);
    push @valid, [$row->[$xi],0+$row->[$i]];
  }
  return {cnt=>0} unless @valid;
  my @sorted=sort { (is_num($a->[0]) && is_num($b->[0])) ? $a->[0]<=>$b->[0] : 0 } @valid;
  my ($min,$max)=($valid[0],$valid[0]); my $sum=0;
  for my $v (@valid) { $sum+=$v->[1]; $min=$v if $v->[1]<$min->[1]; $max=$v if $v->[1]>$max->[1] }
  return {min=>$min->[1],max=>$max->[1],mindate=>$min->[0],maxdate=>$max->[0],
    currval=>$sorted[-1][1],currdate=>$sorted[-1][0],firstval=>$sorted[0][1],firstdate=>$sorted[0][0],
    avg=>$sum/@valid,cnt=>scalar(@valid),sum=>$sum};
}
#-----------------------------------------------
# Format an epoch as a date
sub _date {
  my ($fmt,$epoch)=@_;
  return strftime($fmt,localtime($epoch));
}
#-----------------------------------------------
# Evaluate a text arithmetic function
sub _arithmetic {
  my ($fn,$args)=@_;
  my @a=split /,/, $args, -1;
  s/\A\s+|\s+\z//g for @a;
  return 'n/a' if @a<2 || grep { !is_num($_) } @a;
  return 'n/a' if $fn ne 'add' && $fn ne 'mul' && @a!=2;
  if ($fn eq 'round') {
    return 'n/a' unless $a[1]=~/\A\d+\z/ && $a[1]<=12;
    return sprintf('%.*f',$a[1],$a[0]);
  }
  my $v=shift @a;
  for my $a (@a) {
    return 'n/a' if $fn eq 'div' && $a==0;
    $v=$fn eq 'add' ? $v+$a : $fn eq 'sub' ? $v-$a : $fn eq 'mul' ? $v*$a : $v/$a;
    return 'n/a' unless is_num($v);
  }
  return $v;
}
#-----------------------------------------------
# Substitute date and statistic variables
# A resolver belongs to one evaluation only. Never enumerate client keys
# to select datasets. A missing pair in a frozen view stays missing.
sub resolver {
  my ($req,$context)=@_;
  my %cache;
  return sub {
    my ($fn,$id,$col)=@_;
    my $ds=$req->{datasets}{$id} or die "Unknown statistics dataset '$id'";
    $col //= (grep {$_ eq 'y'} @{$ds->{columns}}) ? 'y' : $ds->{columns}[1];
    die "No statistics column for '$id'" unless defined $col;
    my $key="$id.$col";
    my $latest=$fn eq 'latestval' || $fn eq 'latestdate';
    if ($latest) {
      my $snapshot=$req->{latest} //= {
        identity=>($context && $context->{identity} ? $context->{identity}->() : ''),
        pairs=>{}
      };
      if ($context && $context->{frozen}) {
        die "Unknown statistics column '$col'" unless grep {$_ eq $col} @{$ds->{columns}};
        my $input=$context->{snapshot};
        my $pair=$input && $input->{identity} eq $snapshot->{identity} ? $input->{pairs}{$key} : undef;
        return undef unless $pair;
        $snapshot->{pairs}{$key}=$pair;
        return $pair->[$fn eq 'latestval'?0:1];
      }
      $fn=$fn eq 'latestval'?'currval':'currdate';
    }
    my $stats=$cache{$key} //= _stats($ds,$col);
    if ($latest && is_num($stats->{currval}) && is_num($stats->{currdate})) {
      $req->{latest}{pairs}{$key}=[0+$stats->{currval},0+$stats->{currdate}];
    }
    return $stats->{$fn};
  };
}

sub apply {
  my ($req,$now,$ranges)=@_;
  my %dates=(date=>'%d.%m.%Y',day=>'%d',month=>'%m',year=>'%Y',month_name=>'%B',weekday=>'%A',time=>'%H:%M',datetime=>'%d.%m.%Y %H:%M',date_iso=>'%Y-%m-%d');
  my @range_candidates;
  for my $ax (values %{$req->{axes}}) {
    push @range_candidates,$ax->{range} if ($ax->{type}//'') eq 'time' && ref($ax->{range}) eq 'HASH' && defined($ax->{range}{min}) && defined($ax->{range}{max});
  }
  my $range;
  if (@range_candidates) {
    $range=$range_candidates[0];
    for my $r (@range_candidates[1..$#range_candidates]) {
      die 'Ambiguous time ranges for range_start/range_end' if $r->{min}!=$range->{min} || $r->{max}!=$range->{max};
    }
  }
  my $resolve=resolver($req,$_[3]); my $strict_numeric=0;
  my $replace=sub {
    my ($value,$pointwise)=@_;
    my @deferred;
    if ($pointwise && defined($value) && !ref($value)) { $value =~ s/(\$(?:current|curr)\{[^}]+\})/do {my $ref=$1; (index($ref, '$curr{') == 0 && $pointwise ne "function") ? $ref : do {push(@deferred,$ref); "__XP_CURRENT_".($#deferred)."__"}}/ge; }
    return $value unless defined($value) && !ref($value);
    $value =~ s/\$\{(date|day|month|year|month_name|weekday|time|datetime|date_iso)\}/_date($dates{$1},$now)/ge;
    $value =~ s/\$\{(range_start|range_end)(?::([^}]+))?\}/
      defined($range) ? _date(defined($2)?$2:'%d.%m.%Y', $range->{$1 eq 'range_start'?'min':'max'}) : die('No time range for '.$1)
    /gex;
    $value =~ s/\$(minAll|maxAll)\b/
      do { my ($which,$best)=($1,undef); for my $id (keys %{$req->{datasets}}) {
        my $ds=$req->{datasets}{$id};
        my $column=(grep { $_ eq 'y' } @{$ds->{columns}}) ? 'y' : $ds->{columns}[1];
        next unless defined $column;
        my $v=$resolve->($which eq 'minAll'?'min':'max',$id,$column);
        next unless defined $v;
        $best=$v if !defined($best) || ($which eq 'minAll'?$v<$best:$v>$best);
      } defined($best)?$best:($strict_numeric?die('Missing statistics data'):'-'); }
    /gex;
    $value =~ s/\$(min|max|mindate|maxdate|latestval|latestdate|lastval|currval|currdate|firstval|firstdate|avg|cnt|lastraw|sum|curr|current)\{([A-Za-z_][A-Za-z0-9_]*)(?:\.([A-Za-z_][A-Za-z0-9_]*))?(?::(\d+))?\}/
      do { my ($fn,$id,$col,$precision)=($1,$2,$3,$4);
        $fn='currval' if $fn eq 'curr' || $fn eq 'current' || $fn eq 'lastval';
        my $ds=$req->{datasets}{$id}; die "Unknown statistics dataset '$id'" unless $ds;
        $col = (grep { $_ eq 'y' } @{$ds->{columns}}) ? 'y' : $ds->{columns}[1] unless defined $col;
        die "No statistics column for '$id'" unless defined $col;
        my $v=$resolve->($fn,$id,$col);
        if (!defined $v) { die "Missing statistics data for $id.$col" if $strict_numeric; '-' }
        elsif (defined $precision) { die 'Precision out of range' if $precision>12; sprintf("%.${precision}f",$v) }
        else { $v }
      }
    /gex;
    1 while $value =~ s/\$(add|sub|mul|div|round)\{([^{}]*)\}/_arithmetic($1,$2)/ge;
    my $check=$value;$check =~ s/\$axis(?:min|max)\{[^}]+\}//g; die "Unknown Xplot variable in '$value'" if $check =~ /\$\{[^}]+\}|\$[A-Za-z_][A-Za-z_0-9]*\{/;
    $value =~ s/__XP_CURRENT_(\d+)__/$deferred[$1]/ge if @deferred;
    return $value;
  };
  my $numeric=sub {my ($h,$where,@keys)=@_;return unless ref($h) eq 'HASH';for my $k (@keys){next unless defined($h->{$k}) && !ref($h->{$k}) && $h->{$k}=~/\$/;if($h->{$k}=~/\$axis(?:min|max)\{/){$strict_numeric=1;$h->{$k}=$replace->($h->{$k});$strict_numeric=0;next;}my $v; { $strict_numeric=1; $v=$replace->($h->{$k}); $strict_numeric=0; }die "Missing numeric data at $where.$k" if $v =~ /n\/a|(?:^|[+*\/ (])-($|[+*\/ )])/;my ($tree,$refs)=compile_expression($v,{});my $n=evaluate_expression($tree,{},{});die "Invalid dynamic numeric result at $where.$k" unless is_num($n);$h->{$k}=$n;}};
  for my $id (keys %{$req->{axes}}){my $a=$req->{axes}{$id};$numeric->($a,"axes.$id",qw(padding offset));$numeric->($a->{range},"axes.$id.range",qw(min max offset));}
  my $object_index=0;
  for my $o (@{$req->{objects}//[]}){++$object_index;my $where="objects[$object_index] (".($o->{type}//'').", dataset ".($o->{dataset}//'-').")";my $data=defined($o->{dataset}) && ($o->{type}//'') !~ /^(?:point(?::.*)?|text|hline|vline|rect|spiderweb|image|video|cylinder|pie|ring)$/;if($data){for my $k (qw(x y function)){next unless defined($o->{$k}) && !ref($o->{$k});my $original=$o->{$k};my $v=eval {local $@; $strict_numeric=1;die 'Axis variable cannot influence autoscale' if $original =~ /\$axis(?:min|max)\{/; $replace->($original,$k)};my $err=$@;$strict_numeric=0;die "$where: invalid expression for $k: $original: $err" if $err;$o->{$k}=$v;}}$numeric->($o,$where,($data?():qw(x y)),qw(n width height z zmax inner_radius outer_radius start_angle sweep_angle refresh baseline axes radius min intervals bar_width x1 x2 y1 y2 fill_from fill_to rotate from to));$numeric->($o,'object','size') unless ($o->{type}//'') =~ /^(image|video|cylinder|pie|ring)$/;$numeric->($o->{style},'style',qw(width fill_opacity font_size opacity));for my $s (@{$o->{segments}//[]}){$numeric->($s,'segment','z');$numeric->($s->{style},'segment.style',qw(font_size width fill_opacity));$s->{text}=$replace->($s->{text}) if exists $s->{text};}}
  $req->{canvas}{title}=$replace->($req->{canvas}{title}) if exists $req->{canvas}{title};
  for my $ax (values %{$req->{axes}}) { $ax->{label}=$replace->($ax->{label}) if exists $ax->{label}; }
  for my $o (@{$req->{objects}//[]}) { $o->{title}=$replace->($o->{title}) if exists $o->{title}; $o->{label}=$replace->($o->{label}) if exists $o->{label}; $o->{unit}=$replace->($o->{unit}) if exists $o->{unit}; $o->{text}=$replace->($o->{text}) if exists $o->{text}; }
  return $req;
}
sub axis_apply {
 my ($req,$ranges)=@_;my $has=sub {defined($_[0])&&!ref($_[0])&&$_[0]=~/\$axis(?:min|max)\{/};
 my $replace=sub {my $v=shift;$v=~s/\$axis(min|max)\{([^}]+)\}/do {my ($k,$id)=($1,$2);die "Unknown axis $id" unless exists $ranges->{$id};$ranges->{$id}[$k eq 'min'?0:1]}/ge;1 while $v=~s/\$(add|sub|mul|div|round)\{([^{}]*)\}/_arithmetic($1,$2)/ge;return $v;};
 my $num=sub {my ($h,@keys)=@_;return unless ref($h) eq 'HASH';for my $k (@keys){next unless $has->($h->{$k});my ($t)=compile_expression($replace->($h->{$k}),{});$h->{$k}=evaluate_expression($t,{},{});}};
 my $txt=sub {my ($h,@keys)=@_;for my $k (@keys){$h->{$k}=$replace->($h->{$k}) if $has->($h->{$k});}};
 $txt->($req->{canvas},'title');for my $v (values %{$req->{viewports}//{}}){$txt->($v,'title');}for my $a (values %{$req->{axes}//{}}){$txt->($a,'label');}
 for my $o (@{$req->{objects}//[]}){my $t=$o->{type}//'';my @scale=$t eq 'rect'?qw(x1 x2 y1 y2):$t eq 'hline'?qw(y):$t eq 'vline'?qw(x):$t=~/^(text|point)/?qw(x y):qw(baseline);my $auto=exists($o->{autoscale})?($o->{autoscale}=~/^(1|true)$/i):($t=~/^(hline|vline)$/ || $o->{fill});die 'Axis variable cannot influence autoscale' if $auto && grep {$has->($o->{$_})} @scale;$num->($o,qw(x y n width height z zmax inner_radius outer_radius start_angle sweep_angle refresh baseline axes radius min intervals bar_width x1 x2 y1 y2 fill_from fill_to rotate from to));$num->($o->{style},qw(width fill_opacity font_size opacity));$txt->($o,qw(label text unit title));for my $s (@{$o->{segments}//[]}){$num->($s,'z');$num->($s->{style},qw(font_size width fill_opacity));$txt->($s,'text');}}
 return $req;
}
1;

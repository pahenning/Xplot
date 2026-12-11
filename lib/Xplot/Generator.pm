package Xplot::Generator;
use strict;
use warnings;
use Storable qw(dclone);
use Xplot::Range ();
use Xplot::Axis ();

# Generate a configuration without accessing FHEM or the filesystem.
sub generate {
  my ($d)=@_;
  die 'Invalid generator description' unless ref($d) eq 'HASH' && ref($d->{series}) eq 'ARRAY';
  my $range=$d->{range}//'day';
  Xplot::Range::bounds($range);
  my $c={api_version=>1,canvas=>{width=>800,height=>400,title=>$d->{title}//''},
    sources=>{},axes=>{time=>{type=>'time',position=>'bottom',range=>$range}},
    coordinates=>{},objects=>[],legend=>{position=>'top',outside=>'false'},navigation=>{enabled=>1}};
  my @colors=qw(red blue green purple orange brown olive magenta);
  my $i=0;
  my $axis_count=0;
  my %unit_axes;
  for my $s (@{$d->{series}}) {
    die 'Invalid series' unless ref($s) eq 'HASH';
    next unless ($s->{type}//'') =~ /\A(?:numeric|binary)\z/;
    die 'Invalid source' unless ref($s->{source}) eq 'HASH';
    last if $i>=8;
    my $id='s'.(++$i); my $label=$s->{name}//$id;
    my $src=dclone($s->{source});
    $src->{range}//=$range if ($src->{type}//'') =~ /\A(?:filelog|dblog)\z/;
    my $binary=$s->{type} eq 'binary';
    if ($binary) {
      $src->{map}//=dclone($s->{map}) if ref($s->{map}) eq 'HASH';
      die 'Missing binary map' unless ref($src->{map}) eq 'HASH' && keys %{$src->{map}};
      die 'Invalid binary map' if grep {!Xplot::Axis::is_num($_) || ($_!=0 && $_!=1)} values %{$src->{map}};
    }
    $c->{sources}{$id}=$src;
    my $unit=$s->{unit}//'';
    my $axis=(!$binary && length($unit)) ? $unit_axes{$unit} : undef;
    if (!defined $axis) {
      $axis='y'.(++$axis_count);
      $c->{axes}{$axis}={type=>'linear',position=>$axis_count%2?'left':'right',
        label=>length($unit) ? $unit : $label};
      $c->{axes}{$axis}{range}={min=>-0.1,max=>1.1} if $binary;
      $unit_axes{$unit}=$axis if !$binary && length($unit);
    }
    $c->{coordinates}{$id}={type=>'cartesian',viewport=>'main',x_axis=>'time',y_axis=>$axis};
    push @{$c->{objects}},{type=>$binary?'steps':'lines',dataset=>$id,coordinates=>$id,label=>$label,
      style=>{stroke=>$colors[$i-1],width=>1.5}};
  }
  die 'No plottable data series found' unless $i;
  return $c;
}
1;

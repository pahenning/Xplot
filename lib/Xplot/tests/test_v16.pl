use strict;
use warnings;
use Test::More;
use FindBin;
use lib "$FindBin::Bin/../..";
use Xplot::Config ();
use Xplot::Engine ();
use File::Temp qw(tempdir);
my $dir=tempdir(CLEANUP=>1);
local $Xplot::Config::DIRECTORY=$dir;
open my $fh,'>:encoding(UTF-8)',"$dir/example.xplot" or die $!;
print $fh <<'YAML';
api_version: 1
canvas:
  width: 600
  height: 350
  frame: rounded
  background: '#ffffff'
  plot_background: '#eeeeee'
  title: 'Datum ${date}: $max{messung.strom:2} $sum{messung.strom:1}'
sources:
  messung:
    type: array
    columns: [spannung, strom]
    rows:
      - [0, 1.5]
      - [2, 3.5]
      - [4, 2.5]
axes:
  x:
    type: linear
    position: bottom
    label: Spannung
  y:
    type: linear
    position: left
    label: 'Maximum $max{messung.strom}'
coordinates:
  main:
    type: cartesian
    x_axis: x
    y_axis: y
objects:
  - type: lines
    dataset: messung
    coordinates: main
    x: spannung
    y: strom
    style:
      stroke: blue
YAML
close $fh;
my $req=Xplot::Config::request('example',1795327200);
is_deeply($req->{datasets}{messung}{rows},[[0,1.5],[2,3.5],[4,2.5]],'inline numeric array');
like($req->{canvas}{title},qr/3\.50 7\.5/,'stats substitution');
is($req->{axes}{y}{label},'Maximum 3.5','axis stats');
is($req->{canvas}{plot_background},'#eeeeee','plot background resolved');
my $result=Xplot::Engine::render($req);
ok($result->{success},'X/Y plot renders: '.($result->{error}{message}//''));
like($result->{output}{content},qr/fill="#eeeeee"/,'interior background in SVG') if $result->{success};
like($result->{output}{content},qr/clipPath id="xplot-clip-/,'clipping exists') if $result->{success};
done_testing;

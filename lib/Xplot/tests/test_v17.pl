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
for my $position (qw(none top bottom outside)) {
 for my $symbols (qw(false true)) {
  my $yaml=<<'YAML';
api_version: 1
canvas:
  width: 600
  height: 350
  frame: rounded
sources:
  series1:
    type: array
    columns: [x, y]
    rows:
      - [0, 0]
      - [1, 2]
axes:
  x:
    type: linear
    position: bottom
  y:
    type: linear
    position: left
coordinates:
  main:
    type: cartesian
    x_axis: x
    y_axis: y
objects:
  - type: bars
    dataset: series1
    coordinates: main
    label: 'Maximum $max{series1:1}'
    style:
      stroke: blue
      fill: red
      fill_opacity: 0.2
YAML
  $yaml.="legend:\n  position: $position\n  side: auto\n  symbols: $symbols\n";
  open my $fh,'>:encoding(UTF-8)',"$dir/test.xplot" or die $!;
  print $fh $yaml;close $fh;
  my $req=Xplot::Config::request('test');
  is($req->{objects}[0]{label},'Maximum 2.0',"variables: $position/$symbols");
  my $result=Xplot::Engine::render($req);
  ok($result->{success},"render: $position/$symbols") or diag($result->{error}{message});
  like($result->{output}{content},qr/fill-opacity="0.2"/,"bar opacity: $position/$symbols") if $result->{success};
  like($result->{output}{content},qr/Maximum 2.0/,"legend: $position/$symbols") if $position ne 'none' && $result->{success};
 }
}
done_testing();

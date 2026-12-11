########################################################################################
#
# test_constants_v15.pl
#
# FHEM module for Xplot
#
# Prof. Dr. Peter A. Henning and ChatGPT
#
# $Id: test_constants_v15.pl 2026-11-21 pahenning $
#
########################################################################################
use strict; use warnings;
use Test::More;
use FindBin;
use lib "$FindBin::Bin/../..";
use Xplot::Source::Constant ();
use Xplot::Config ();
use Xplot::Engine ();
use File::Temp qw(tempdir);
my $a=Xplot::Source::Constant::get_data('consty',{value=>2.5},100,200);
is_deeply($a->{rows},[[100,2.5],[200,2.5]],'consty full interval');
$a=Xplot::Source::Constant::get_data('consty',{value=>0,from=>120,to=>180},100,200);
is_deeply($a->{rows},[[120,0],[180,0]],'consty clipped interval');
$a=Xplot::Source::Constant::get_data('constx',{time=>150,y=>1,y2=>4},100,200);
is_deeply($a->{rows},[[150,1],[150,4]],'constx segment');
$a=Xplot::Source::Constant::get_data('constx',{time=>150,y=>1},100,200);
is_deeply($a->{rows},[[150,1],[150,1]],'constx point');
$a=Xplot::Source::Constant::get_data('constx',{time=>'2026-11-21_12:30:00',y=>1},100,200);
ok($a->{rows}[0][0]>1_700_000_000,'timestamp conversion');
for my $bad ([consty=>{value=>'x'}],[constx=>{time=>'bad',y=>1}],[consty=>{value=>1,from=>4,to=>3}]) {
 eval { Xplot::Source::Constant::get_data($bad->[0],$bad->[1],100,200) };
 ok($@,'invalid input rejected');
}
my $dir=tempdir(CLEANUP=>1);
local $Xplot::Config::DIRECTORY=$dir;
open my $fh,'>:encoding(UTF-8)',"$dir/constant.xplot" or die $!;
print $fh <<'YAML';
api_version: 1
canvas:
  width: 600
  height: 300
sources:
  threshold:
    type: consty
    value: 2.5
  marker:
    type: constx
    time: '2026-11-21_12:00:00'
    y: 0
    y2: 3
axes:
  time:
    type: time
    position: bottom
    range: day
  power:
    type: linear
    position: left
    range:
      min: 0
      max: 4
coordinates:
  power:
    type: cartesian
    x_axis: time
    y_axis: power
objects:
  - type: line
    dataset: threshold
    coordinates: power
  - type: line
    dataset: marker
    coordinates: power
YAML
close $fh;
my $req=Xplot::Config::request('constant',1795262400);
is(scalar keys %{$req->{datasets}},2,'constant datasets assembled');
my $res=Xplot::Engine::render($req);
ok($res->{success},'constant plot rendered') or diag($res->{error}{message});
like($res->{output}{content}//'',qr/<svg/,'SVG produced');
done_testing;

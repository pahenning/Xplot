use strict; use warnings; use Test::More; use FindBin; use lib "$FindBin::Bin/../..";
use Xplot::Config; use Xplot::Engine; use Xplot::Range; use File::Temp qw(tempdir); use Time::Local qw(timelocal);
local $Xplot::Config::DIRECTORY=tempdir(CLEANUP=>1);
sub write_cfg { my ($name,$text)=@_; open my $f,'>',"$Xplot::Config::DIRECTORY/$name.xplot" or die $!; print $f $text; close $f; }
my $yaml=<<'YAML';
api_version: 1
canvas:
  width: 400*2
  title: 2026-12-01
sources:
  a:
    type: array
    columns: [x, y]
    rows:
      - [0, 2*3]
      - [10, 10]
axes:
  x:
    range:
      min: 0
      max: 2*5
    ticks:
      - [0, "A, B"]
      - [2*5, "X & Y"]
  y:
    range:
      min: 0
      max: $fhem{max}
    ticks:
      - [0, "Low"]
      - [0.8*$fhem{max}, "High < max"]
coordinates:
  main:
    x_axis: x
    y_axis: y
objects:
  - type: line
    dataset: a
    style:
      width: 1+1
YAML
write_cfg('good',$yaml); my $c=Xplot::Config::load('good',{max=>10});
is($c->{canvas}{width},800,'arithmetic'); is($c->{canvas}{title},'2026-12-01','text unchanged');
is($c->{axes}{y}{ticks}[1][0],8,'substitution and arithmetic');
my $r=Xplot::Engine::render(Xplot::Config::request_config($c)); ok($r->{success},'render') or diag explain $r;
my $svg=$r->{output}{content}//''; like($svg,qr/>A, B<\/text>/,'comma label'); like($svg,qr/>High &lt; max<\/text>/,'escaped y label'); like($svg,qr/>X &amp; Y<\/text>/,'escaped x label'); unlike($svg,qr/class="subtick"/,'no automatic minor ticks');
write_cfg('dup',$yaml."canvas:\n  width: 900\n"); ok(!eval { Xplot::Config::load_template('dup');1 },'duplicate rejected'); like($@,qr/duplicate key.*canvas/i,'duplicate diagnostic');
my $now=timelocal(0,0,12,1,11,2026); my ($lo,$hi)=Xplot::Range::bounds('day',$now);
my $req={api_version=>1,canvas=>{},axes=>{x=>{type=>'time',range=>{min=>$lo,max=>$hi}},y=>{range=>{min=>0,max=>10}}},coordinates=>{main=>{x_axis=>'x',y_axis=>'y'}},objects=>[]};
$r=Xplot::Engine::render($req); ok($r->{success},'day render'); like($r->{output}{content},qr/class="xplot-period"[^>]*>1\. Dez 2026</,'day date');
$req->{axes}{x}{date_label}='false'; $r=Xplot::Engine::render($req); ok($r->{success},'date disabled render'); unlike($r->{output}{content},qr/xplot-period/,'no date');
done_testing;

use strict;use warnings;use FindBin;use lib "$FindBin::Bin/../..";use Test::More;
use Xplot::Config;use Xplot::Data;use Xplot::Engine;
my $c={api_version=>1,canvas=>{width=>400,height=>200,title=>'$current{b} / $lastval{b} / $currval{b}'},sources=>{a=>{type=>'array',columns=>['x','y'],rows=>[[1,0],[2,0],[3,0]]},b=>{type=>'array',columns=>['x','y'],rows=>[[3,90],[1,120],[2,180]]},s=>{type=>'array',columns=>['x','y'],rows=>[[1,10],[3,30]]}},axes=>{x=>{type=>'linear'},y=>{type=>'linear'}},coordinates=>{main=>{x_axis=>'x',y_axis=>'y'}},objects=>[{type=>'bars',dataset=>'a',y=>'y+$current{b}',label=>'$lastval{b:1}'},{type=>'line',dataset=>'a',y=>'y+$lastval{b}'},{type=>'line',dataset=>'a',y=>'y+$currval{b}'},{type=>'line',dataset=>'a',y=>'y+$current{s}',x_values=>'interpolate'},{type=>'line',dataset=>'a',y=>'y+$current{s}'},{type=>'line',dataset=>'a',function=>'$current{a}+$current{b}'},{type=>'line',dataset=>'a',x=>'x+0.5',y=>'y+$current{b}'}]};
my $r=Xplot::Config::request_config($c);my $p=Xplot::Data::prepare($r);
sub ys {my ($p,$i)=@_;[map {$_->[1]} @{$p->{datasets}{$p->{objects}[$i]{dataset}}{rows}}]}
is_deeply(ys($p,0),[120,180,90],'zero series plus matching values, unsorted reference');
is_deeply(ys($p,1),[90,90,90],'last chronological value');is_deeply(ys($p,2),[90,90,90],'deprecated alias');
is_deeply(ys($p,3),[10,20,30],'interpolation');is_deeply(ys($p,4),[10,undef,30],'missing exact match');is_deeply(ys($p,5),[120,180,90],'function');is_deeply(ys($p,6),[120,180,90],'original x');
is($r->{canvas}{title},'90 / 90 / 90');is($r->{objects}[0]{label},'90.0');ok(Xplot::Engine::render($r)->{success},'render and autoscale');
$r->{objects}[0]{y}='y+$lastval{b}';is_deeply(ys(Xplot::Data::prepare($r),0),[90,90,90],'direct request lastval');
$r->{objects}[0]{y}='y+$currval{b}';is_deeply(ys(Xplot::Data::prepare($r),0),[90,90,90],'direct request alias');
done_testing;

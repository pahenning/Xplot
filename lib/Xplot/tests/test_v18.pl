use strict;use warnings;use Test::More;
use FindBin;use lib "$FindBin::Bin/../..";
use Xplot::Engine ();use Xplot::Data qw(prepare);
sub request {
 my (%opt)=@_;
 return {api_version=>1,canvas=>{width=>640,height=>400},
  axes=>{x=>{type=>'linear',position=>'bottom',%{$opt{xaxis}//{}}},y=>{type=>'linear',position=>'left',%{$opt{yaxis}//{}}}},
  coordinates=>{main=>{type=>'cartesian',x_axis=>'x',y_axis=>'y'}},
  datasets=>{a=>{columns=>['x','y'],rows=>[[0,0],[5,2],[10,4]]},b=>{columns=>['x','y'],rows=>[[0,3],[10,7]]}},
  objects=>$opt{objects}//[{type=>'points',dataset=>'a',coordinates=>'main',size=>5}]};
}
my $r=request();
my $out=Xplot::Engine::render($r);ok($out->{success},'auto point padding renders');
my $svg=$out->{output}{content};
like($svg,qr/<circle cx="77" cy="338" r="5"/,'auto padding offsets first point');
my $r2=request(xaxis=>{range=>{min=>0,max=>10}},yaxis=>{range=>{min=>0,max=>4}});
$out=Xplot::Engine::render($r2);ok($out->{success},'explicit ranges render');
like($out->{output}{content},qr/<circle cx="70" cy="345" r="5"/,'explicit range does not auto pad');
my $r3=request(xaxis=>{range=>{min=>0,max=>10},padding=>7},yaxis=>{range=>{min=>0,max=>4},padding=>7});
$out=Xplot::Engine::render($r3);ok($out->{success},'explicit padding renders');
like($out->{output}{content},qr/<circle cx="77" cy="338" r="5"/,'explicit pixel padding applied');
my $r4=request(objects=>[{type=>'bars',dataset=>'a',shift_dataset=>'b',coordinates=>'main',x_values=>'interpolate',style=>{stroke=>'blue',fill=>'blue',fill_opacity=>0.3}}]);
my $prep=prepare($r4);
is_deeply($prep->{datasets}{$prep->{objects}[0]{dataset}}{rows}[1],[5,2,5],'bars shift interpolated');
$out=Xplot::Engine::render($r4);ok($out->{success},'shifted bars render');
like($out->{output}{content},qr/fill-opacity="0.3"/,'shifted bars opacity');
my $r5=request(objects=>[{type=>'sbars',dataset=>'a',coordinates=>'main'}]);
$out=Xplot::Engine::render($r5);ok(!$out->{success},'sbars no longer accepted');
my $r6=request(xaxis=>{padding=>400});
$out=Xplot::Engine::render($r6);ok(!$out->{success},'oversized padding rejected');
my $a=Xplot::Engine::render(request())->{output}{content};
my $b=Xplot::Engine::render(request())->{output}{content};
my ($ida)=$a=~/clipPath id="([^"]+)"/;
my ($idb)=$b=~/clipPath id="([^"]+)"/;
isnt($ida,$idb,'unique SVG clip IDs');
done_testing();

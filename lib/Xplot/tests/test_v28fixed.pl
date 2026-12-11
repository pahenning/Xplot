use strict; use warnings;
use FindBin; use lib "$FindBin::Bin/../..";
use Test::More; use Xplot::SVG; use Xplot::Config; use Xplot::Engine;
my $o={dataset=>'ist',axes=>3,min=>18,radius=>25,style=>{stroke=>'red'}};
my $box={x=>0,y=>0,width=>100,height=>100};
my $d={columns=>[qw(x n)],rows=>[[17,1],[26,2],[21.5,3]]};
my @actual=Xplot::SVG::spiderweb($o,$box,'test',$d,0);
my @expected=Xplot::SVG::spiderweb($o,$box,'test',{%$d,rows=>[[18,1],[25,2],[21.5,3]]},0);
is_deeply(\@actual,\@expected,'out-of-range values clamped geometrically');
is_deeply($d->{rows},[[17,1],[26,2],[21.5,3]],'original data unchanged');
for my $case ([ [[17,1],[26,1],[21,3]],qr/Duplicate spiderweb axis 1.*ist/ ], [ [[17,1],[26,4],[21,3]],qr/Invalid spiderweb axis.*4.*ist/ ], [ [[17,1],['bad',2],[21,3]],qr/Invalid spiderweb value.*bad.*ist.*axis 2/ ], [ [[17,1],[21,3]],qr/Missing spiderweb sample.*ist.*axes 2/ ]) {
 eval { Xplot::SVG::spiderweb($o,$box,'test',{%$d,rows=>$case->[0]},0) }; like($@,$case->[1],'specific diagnostic');
}
local $Xplot::Config::DIRECTORY="$FindBin::Bin/../../../www/xplot";
my $req=Xplot::Config::request('example_spiderweb');
push @{$req->{objects}}, {type=>'text',x=>6,n=>1.5,text=>'Outside'}, {type=>'point:diamond:4',x=>6,n=>2};
my $r=Xplot::Engine::render($req);ok($r->{success},'radial text and point beyond radius');like($r->{output}{content}//'',qr/>Outside<\/text>/,'outside text rendered');
$req->{objects}[-1]{x}=-1;ok(!Xplot::Engine::render($req)->{success},'below minimum annotation rejected');
done_testing;

use strict; use warnings; use Test::More; use FindBin;
use lib "$FindBin::Bin/../../..";
use Xplot::Engine; use Xplot::Range; use Xplot::Navigation; use Xplot::Axis; use Time::Local qw(timelocal);
my $now=timelocal(0,0,12,30,10,2026);
for my $pair (['6 hours','6hours'],['3 days','3days'],['5 years','5years']) {is_deeply([Xplot::Range::bounds($pair->[0],$now)],[Xplot::Range::bounds($pair->[1],$now)],$pair->[0]);}
ok(Xplot::Navigation::settings({navigation=>{enabled=>1},axes=>{x=>{type=>'time',range=>'month'}}}),'default navigation settings');
for my $period ('month','year') {
 my ($lo,$hi)=Xplot::Range::bounds($period,$now);
 my $req={api_version=>1,canvas=>{width=>800,height=>400,frame=>'rounded'},axes=>{x=>{type=>'time',range=>{min=>$lo,max=>$hi},label=>'Zeit'},y=>{range=>{min=>0,max=>10}}},objects=>[],coordinates=>{main=>{x_axis=>'x',y_axis=>'y'}},device_link=>{href=>'/fhem?detail=A%26B',title=>'A&B'}};
 for my $frame ('rounded','rect') {
 $req->{canvas}{frame}=$frame;
 my $res=Xplot::Engine::render($req); ok($res->{success},"$period $frame render") or diag explain $res;
 my $svg=$res->{output}{content}//'';
 SKIP: { skip "XML::LibXML not installed",1 unless eval { require XML::LibXML; 1 }; ok(eval { XML::LibXML->load_xml(string=>$svg); 1 },"valid SVG XML"); }
 my $label=$period eq 'month'?'Nov 2026':'2026';
 like($svg,qr/class="xplot-period"[^>]*text-anchor="start"[^>]*>\Q$label\E<\/text>/,'separate period row');
 like($svg,qr/>\Q@{[$period eq 'month'?'1.':'Jan']}\E<\/text>/,'first tick');
 like($svg,qr/class="xplot-device-link" href="\/fhem\?detail=A%26B"/,'link');
 like($svg,qr/<title>A&amp;B<\/title>/,'escaped title');
 }
 delete $req->{device_link}; unlike(Xplot::Engine::render($req)->{output}{content},qr/xplot-device-link/,'standalone no link');
}
done_testing;

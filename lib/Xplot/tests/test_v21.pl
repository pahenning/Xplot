use strict; use warnings; use Test::More; use FindBin; use lib "$FindBin::Bin/../..";
use Xplot::Engine (); use Xplot::SVG ();
for my $a (qw(left center right)) {
 is(Xplot::SVG::interval_boundary(2,8,$a),{left=>8,center=>5,right=>2}->{$a},"boundary $a");
 for my $t (qw(bars steps)) {
  for my $w ('auto','interval',2) {
   my $r=Xplot::Engine::render({api_version=>1,datasets=>{d=>{columns=>[qw(x y)],rows=>[[0,1],[2,3],[5,2]]}},axes=>{x=>{},y=>{}},objects=>[{type=>$t,dataset=>'d',align=>$a,($t eq 'bars'?(width=>$w,fill=>'false'):())}]});
   ok($r->{success},"$t $a $w") or diag($r->{error}{message});
   like($r->{output}{content}//'',qr/<rect [^>]*fill="none"/, 'outline') if $t eq 'bars';
  }
 }
}
for my $t (qw(ibars fsteps histeps)) {ok(!Xplot::Engine::render({api_version=>1,objects=>[{type=>$t}]})->{success},"removed $t");}
my $r=Xplot::Engine::render({api_version=>1,datasets=>{d=>{columns=>[qw(x y)],rows=>[[0,1],[2,3]]}},axes=>{x=>{},y=>{}},legend=>{position=>'top',side=>'right',layout=>'vertical'},objects=>[map {{type=>'lines',dataset=>'d',label=>$_}} ('Wallbox 12.3 kWh','SOC 80%')]});
ok($r->{success},'legend render'); my $s=$r->{output}{content}; my @x=$s=~/<text text-anchor="end" x="([^"]+)"[^>]*>(?:Wallbox 12\.3 kWh|SOC 80%)<\/text>/g; is(scalar @x,2,'two anchored labels');is($x[0],$x[1],'same right edge');
done_testing;

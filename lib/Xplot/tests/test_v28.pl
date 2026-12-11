use strict; use warnings;
use FindBin; use lib "$FindBin::Bin/../..";
use Test::More; use Xplot::Config; use Xplot::Engine; use JSON::PP;
local $Xplot::Config::DIRECTORY="$FindBin::Bin/../../../www/xplot";
my $req=Xplot::Config::request('example_spiderweb');
for my $o (@{$req->{objects}}) { $o->{min}=-5 if $o->{type} eq 'spiderweb'; }
$req->{datasets}{id7}{rows}[0][0]=-5;
my $r=Xplot::Engine::render($req);ok($r->{success},'negative radial minimum');like($r->{output}{content},qr/>-5<\/text>/,'minimum label');
$req->{objects}[1]{min}=-4;ok(!Xplot::Engine::render($req)->{success},'inconsistent minima rejected');
require "$FindBin::Bin/../../../FHEM/98_Xplot.pm";
{ no warnings 'once'; $main::defs{test}={TYPE=>'Xplot',SOURCE_TYPE=>'config','.SOURCE_CONFIG'=>'example_spiderweb'}; }
sub main::AttrVal {return $_[2]} sub main::Log3 {} sub main::Authorized {1}
sub request {local %main::FW_webArgs=@_;return main::Xplot_HTTP('');}
my ($mime,$body)=request(dev=>'test',format=>'json',width=>325);is($mime,'application/json; charset=UTF-8');my $j=decode_json($body);ok($j->{success},'HTTP JSON');is($j->{canvas_size}{height},300,'aspect ratio');
($mime,$body)=request(dev=>'test');is($mime,'image/svg+xml');like($body,qr/<svg /);
($mime,$body)=request(dev=>'test',range=>'day');ok(!decode_json($body)->{success},'disabled navigation');
($mime,$body)=request(dev=>'test',from=>123);ok(!decode_json($body)->{success},'unknown parameter');
done_testing;

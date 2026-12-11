use strict;use warnings;use FindBin;use lib "$FindBin::Bin/../..";use Test::More;use Xplot::Config;use Xplot::Engine;use JSON::PP;
local $Xplot::Config::DIRECTORY="$FindBin::Bin/../../../www/xplot";
my $req=Xplot::Config::request('example_states');
$req->{interaction}={tooltip=>1,legend=>1,cursor=>1,cursor_group=>'energy'};
my $r=Xplot::Engine::render($req);ok($r->{success},'interactive render') or diag explain $r;
my $p=$r->{interaction}{panels}[0];ok(@{$p->{series}},'series');ok(@{$p->{series}[0]{points}},'points');like($r->{output}{content},qr/data-xplot-object/);like($r->{output}{content},qr/data-xplot-panel="main"/);ok(encode_json($r),'JSON');
my $svg=$r->{output}{content};my $open=()=$svg=~/<g(?:\s[^>]*?)?(?<!\/)>/g;my $close=()=$svg=~/<\/g>/g;is($open,$close,'balanced groups');
delete $req->{interaction};ok(!exists Xplot::Engine::render($req)->{interaction},'opt-in');
require "$FindBin::Bin/../../../FHEM/98_Xplot.pm";my $h={};main::Xplot_Initialize($h);ok($main::data{FWEXT}{'/Xplot_render'}{FORKABLE},'public forkable');done_testing;

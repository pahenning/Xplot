use strict; use warnings;
use FindBin; use lib "$FindBin::Bin/../..";
use Test::More;
use Xplot::Config; use Xplot::Engine; use Xplot::Axis qw(subticks);
local $Xplot::Config::DIRECTORY="$FindBin::Bin/../../../www/xplot";
is_deeply(Xplot::Config::parse_flow('[[0, blue], [1, red]]','test'),[['0','blue'],['1','red']], 'nested flow');
is_deeply(subticks([1,100],[1,10,100],{type=>'log',subticks=>[2,5]},300),[2,5,20,50],'log minor ticks');
for my $name (qw(example_annotations example_spiderweb example_envelope_gradients example_logarithmic)) {
 my $r=Xplot::Engine::render(Xplot::Config::request($name)); ok($r->{success},$name) or diag($r->{error}{message});
 my $svg=$r->{output}{content}//'';
 if($name eq 'example_spiderweb'){is(scalar(()=$svg=~/>Range<\/text>/g),1,'one radial grid');}
 if($name eq 'example_annotations'){like($svg,qr/rotate\(-20 /,'rotation');like($svg,qr/>Maximum<\/text>/,'text');}
 if($name eq 'example_envelope_gradients'){like($svg,qr/linearGradient/,'gradient');}
}
done_testing;

use strict;
use warnings;
use Test::More;
use FindBin;
use Xplot::Config;
use Xplot::Engine;
local $Xplot::Config::DIRECTORY="$FindBin::Bin/../../../www/xplot";
for my $name ('A'..'F') {
 my $req=Xplot::Config::request("example_sync_$name");
 my $r=Xplot::Engine::render($req);
 ok($r->{success},"render $name") or diag explain $r;
 like($r->{output}{content},qr/data-xplot-sync-horizontal="column[12]"/,"column $name");
}
SKIP: {
 skip 'Node.js not installed',2 unless grep {-x "$_/node"} split /:/,$ENV{PATH};
 is(system('node',"$FindBin::Bin/layout_sync.js"),0,'layout groups, lifecycle, request and convergence');
 is(system('node',"$FindBin::Bin/sync_frames.js"),0,'FHEMWEB rendered frame edges and dynamic groups');
}
done_testing;

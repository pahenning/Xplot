use strict;use warnings;use FindBin;use lib "$FindBin::Bin/../..";use Test::More;use Xplot::Config;use Xplot::Engine;
local $Xplot::Config::DIRECTORY="$FindBin::Bin/../../../www/xplot";
my $req=Xplot::Config::request('example_media');
my $r=Xplot::Engine::render($req);
ok($r->{success},'example_media') or diag explain $r;
my $svg=$r->{output}{content}//'';
like($svg,qr/data-xplot-refresh="10"/);
like($svg,qr/data-xplot-video/);
done_testing;

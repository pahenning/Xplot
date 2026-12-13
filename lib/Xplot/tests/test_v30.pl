use strict;use warnings;use FindBin;use lib "$FindBin::Bin/../..";use Test::More;use Xplot::Config;use Xplot::Engine;
local $Xplot::Config::DIRECTORY="$FindBin::Bin/../../../www/xplot";
for my $name (qw(example_v30 example_media)){local $Xplot::Config::DIRECTORY = "$FindBin::Bin/fixtures" if $name eq 'example_v30';my $req=Xplot::Config::request($name);my $r=Xplot::Engine::render($req);ok($r->{success},$name) or diag explain $r;my $svg=$r->{output}{content}//'';if($name eq 'example_v30'){like($svg,qr/ellipse/);like($svg,qr/linearGradient/);}else{like($svg,qr/data-xplot-refresh="10"/);like($svg,qr/data-xplot-video/);}}
done_testing;

use strict;
use warnings;
use Test::More;
use FindBin;
use File::Temp qw(tempdir);
use Xplot::Engine;
use Xplot::Config;
use Xplot::PNG;
local $Xplot::Config::DIRECTORY="$FindBin::Bin/../../../www/xplot";
my $dir=tempdir(CLEANUP=>1);
sub svg {
 my $r=Xplot::Engine::render(shift);
 die explain $r unless $r->{success};
 return $r->{output}{content};
}
sub png {
 my $s=shift;
 Xplot::PNG::convert($s,"$dir/test.png");
 ok(-s "$dir/test.png",'PNG rendered');
}
my $u=Xplot::Config::request('example_units');
png(svg($u));
my $o=$u->{objects}[0];
pop @{$u->{objects}};
for my $v (qw(top middle bottom)) {
 for my $h (qw(left center right)) {
  $o->{anchor}="$v-$h";
  like(svg($u),qr/23<tspan dx="4.8" font-size="16"/,$o->{anchor});
 }
}
$o->{unit}='';
my $empty=svg($u);
delete $o->{unit};
is(svg($u)=~s/xplot-clip-\d+-\d+/xplot/gr,$empty=~s/xplot-clip-\d+-\d+/xplot/gr,'empty unit');
my $rings=Xplot::Config::request('example_rings');
my $plot=svg($rings);
png($plot);
like($plot,qr/>Solar<.*>Battery<.*>Grid</s,'labels');
is(scalar(()=$plot=~/shape-rendering="crispEdges"/g),4,'polar fans');
like($plot,qr/fill-opacity="0\.3\d+/,'opacity');
my $ring=$rings->{objects}[0];
$rings->{objects}=[$ring];
for (0,30,100) {
 $ring->{z}=$_;
 my $s=svg($rings);
 is(scalar(()=$s=~/shape-rendering=/g),$_?1:0,"fill $_");
 ok(scalar(()=$s=~/<path /g)<=259,'bounded');
}
for my $bad ({inner_radius=>-1},{outer_radius=>101},{inner_radius=>100},{segments=>[{z=>1}]},{sweep_angle=>0}) {
 ok(!Xplot::Engine::render({%$rings,objects=>[{%$ring,%$bad}]})->{success},'invalid ring');
}
my $legend=Xplot::Config::request('example_legend_colors');
my $l=svg($legend);
png($l);
like($l,qr/<text [^>]*fill="#000080"[^>]*>Switch</,'named legend color');
like($l,qr/<text [^>]*fill="#502030"[^>]*>Samples</,'hex legend color');
like($l,qr/data-xplot-legend="[^"]+">\s*<line [^>]*stroke="#FFD700"/,'symbol independent');
done_testing;

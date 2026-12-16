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
my $req=Xplot::Config::request('example_states');
my $auto=svg($req);
my %fixed=(left=>100,right=>60,top=>40,bottom=>80);
for my $side (keys %fixed) {
 $req->{layout}={plot_padding=>{$side=>$fixed{$side}}};
 my $s=svg($req);
 my ($value)=$auto=~/data-xplot-padding-$side="([^"]+)"/;
 like($s,qr/data-xplot-padding-$side="$value"/,"intrinsic $side");
 like($s,qr/data-xplot-configured-padding-$side="$fixed{$side}"/,"reservation $side");
}
$req->{layout}={plot_padding=>\%fixed,sync=>{horizontal=>'c',vertical=>'r'},override_padding=>{left=>110}};
my $fixed=svg($req);
like($fixed,qr/<rect x="110" y="40" width="480" height="120"/,'absolute boundaries');
like($fixed,qr/data-xplot-sync-horizontal="c" data-xplot-sync-vertical="r"/,'groups');
png($fixed);
for (-1,'NaN','1e400',600,1) {
 $req->{layout}{override_padding}{left}=$_;
 ok(!Xplot::Engine::render($req)->{success},"reject $_");
}
require "$FindBin::Bin/../../../FHEM/98_Xplot.pm";
{
 no warnings qw(once redefine);
 local $main::defs{P}={TYPE=>'Xplot',SOURCE_TYPE=>'config',SOURCE_CONFIG=>'example_states'};
 local *main::AttrVal=sub {$_[2]};
 local *main::Log3=sub {};
 local %main::FW_webArgs=(dev=>'P',padding_left=>110);
 like((Xplot_HTTP())[1],qr/<rect x="110"/,'HTTP override');
 $main::FW_webArgs{format}='png';
 is((Xplot_HTTP())[0],'image/png','HTTP PNG');
 $main::FW_webArgs{padding_left}=-10;
 like((Xplot_HTTP())[1],qr/Invalid padding_left/,'HTTP validation');
}
my $cart=Xplot::Config::load('example_states');
push @{$cart->{objects}},{type=>'text',x=>4,y=>0.5,text=>'Value',unit=>'$lastval{state} / $axismax{y}',rotate=>30,anchor=>'center'};
my $annotation=svg(Xplot::Config::request_config($cart));
like($annotation,qr/rotate\(30 [^>]+dominant-baseline="alphabetic"[^>]+>Value<tspan [^>]+>1 \/ 1\.1</,'Cartesian variables and shared baseline');
my $web=Xplot::Config::load('example_spiderweb');
push @{$web->{objects}},{type=>'text',n=>1,x=>2,text=>'Power',unit=>'W'};
like(svg(Xplot::Config::request_config($web)),qr/Power<tspan [^>]+>W</,'radial unit');
my $shape={type=>'ring',width=>100,height=>80,x=>.5,y=>.5,z=>1,zmax=>1,style=>{fill=>'#fff'}};
for my $anchor (qw(top-left middle-right bottom-center center)) {
 my $pair=svg({%$rings,objects=>[map {+{%$shape,anchor=>$anchor,inner_radius=>$_-20,outer_radius=>$_}} (100,70)]});
 my @centers=$pair=~/<path d="M ([\d.]+) [\d.]+ A [^"]+" fill="#fff"/g;
 is(scalar @centers,2,"two rings $anchor");
 is($centers[0],$centers[1],"nominal anchor $anchor");
}
my $disk=svg({%$rings,objects=>[{%$shape,inner_radius=>0,start_angle=>90,sweep_angle=>-90}]});
like($disk,qr/M 410 240 A 50 40 0 0 0 360 200 L 360 240 Z/,'reverse quarter ellipse');
for my $scope (qw(element object)) {
 my $fill={type=>'polar',scope=>$scope,stops=>[[0,'#000'],[1,'#fff']]};
 my $s=svg({%$rings,objects=>[{%$shape,zmax=>4,style=>{fill=>$fill}}]});
 my @colors=$s=~/<path [^>]+fill="#([0-9a-f]{2})[0-9a-f]{4}"/g;
 cmp_ok(hex($colors[-1]),$scope eq 'element'?'>':'<',100,"gradient extent $scope");
}
my $wrap=Xplot::Config::request('example_legend_colors');
$wrap->{legend}{outside}=1;
my ($before)=svg($wrap)=~/data-xplot-padding-top="([\d.]+)"/;
$wrap->{layout}{override_padding}{left}=460;
my ($after)=svg($wrap)=~/data-xplot-padding-top="([\d.]+)"/;
cmp_ok($after,'>',$before,'wrapped legend needs more space');
done_testing;

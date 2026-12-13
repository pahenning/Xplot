use utf8;
use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/../..";
use Test::More;
use File::Temp qw(tempdir);
use XML::LibXML;
use Time::Local qw(timelocal);
use POSIX qw(tzset);
use Xplot::Range qw(bounds);
use Xplot::Config;
use Xplot::Engine;
use Xplot::PNG;
require "$FindBin::Bin/../../../FHEM/98_Xplot.pm";

local $Xplot::Config::DIRECTORY="$FindBin::Bin/../../../www/xplot";
my $dir=tempdir(CLEANUP=>1);
sub svg {
 my $r=Xplot::Engine::render(shift);
 die $r->{error}{message} unless $r->{success};
 return $r->{output}{content};
}
sub fails {
 my ($code,$match,$why)=@_;
 eval { $code->() };
 like($@,$match,$why);
}

# #22
my $shapes=svg(Xplot::Config::request('example_hatching'));
my $doc=XML::LibXML->load_xml(string=>$shapes);
my @patterns=$doc->findnodes('//*[local-name()="pattern"]');
is(scalar @patterns,3,'cylinder and both pie segments');
my %ids;
for my $pattern (@patterns) {
 my $id=$pattern->getAttribute('id');
 ok(!$ids{$id}++ && index($shapes,"url(#$id)")>=0,'unique referenced pattern');
 is($pattern->getAttribute('patternUnits'),'userSpaceOnUse','absolute spacing');
}
like($shapes,qr/width="6" height="6" patternTransform="rotate\(-30\)"/,'positive slope');
like($shapes,qr/fill="#F0F8FF".*M0 4 H8 M4 0 V8.*stroke="#000080"/s,'named cross hatch');
unlike($shapes,qr/<path transform="translate[^>]*fill="url\(#[^"]*hatch/,'pie layers retain hatch origin');
Xplot::PNG::convert($shapes,"$dir/shapes.png",320);
open my $png,'<:raw',"$dir/shapes.png" or die $!;
read($png,my $header,24);
is_deeply([unpack('a8 x8 N N',$header)],["\x89PNG\r\n\x1a\n",320,150],'actual PNG export');
sub hatch {
 my $r=Xplot::Theme::apply({canvas=>{foreground=>'#123'},objects=>[{style=>{fill=>{type=>'hatch',@_}}}]});
 return $r->{objects}[0]{style}{fill};
}
is_deeply(hatch(),{type=>'hatch',angle=>45,width=>1,spacing=>8,background=>'none',color=>'#123',cross=>0},'hatch defaults');
my $colors=Xplot::Theme::load()->{default}{colors};
my $alias=hatch(color=>'primary',background=>'secondary',angle=>-45);
is($alias->{color},$colors->{l0},'foreground alias');
is($alias->{background},$colors->{l1},'background alias');
like((Xplot::SVG::gradient($alias,'demo'))[1],qr/rotate\(45\)/,'negative angle');
for my $bad ([width=>0],[spacing=>-1],[angle=>'NaN'],[cross=>'yes'],[color=>'missing']) {
 fails(sub {hatch(@$bad)},qr/Invalid hatch|Unknown color/,"invalid $bad->[0]");
}
for my $name (qw(example_spiderweb example_envelope_gradients)) {
 my $cfg=Xplot::Config::load($name);
 for my $o (@{$cfg->{objects}}) {
  $o->{style}{fill}='diagonal' if $o->{baseline_dataset} || $o->{type} eq 'spiderweb';
 }
 like(svg(Xplot::Config::request_config($cfg)),qr/<(?:polygon|path)[^>]+fill="url\(#[^"]*hatch/,$name);
}
for my $type (qw(rect bars lines)) {
 my $req={api_version=>1,canvas=>{},axes=>{x=>{},y=>{}},coordinates=>{main=>{x_axis=>'x',y_axis=>'y'}},
   datasets=>{d=>{columns=>[qw(x y)],rows=>[[0,1],[1,2]]}},
   objects=>[{type=>$type,dataset=>'d',fill=>1,style=>{fill=>'diagonal',fill_opacity=>0.7}}]};
 like(svg(Xplot::Theme::apply($req)),qr/fill="url\(#[^"]*hatch[^"]*" fill-opacity="0.7"/,"$type opacity");
}

# #23
sub date {timelocal(0,0,0,$_[2]//1,$_[1]-1,$_[0])}
my $jan=date(2027,1,15);
for my $case (['12 months',2026,2,2027,2],['6 months',2026,8,2027,2],
 ['3 months -1',2026,8,2026,11],['3 months +1',2027,2,2027,5],['year',2027,1,2028,1]) {
 my ($spec,$y,$m,$ey,$em)=@$case;
 is_deeply([bounds($spec,$jan)],[date($y,$m),date($ey,$em)],$spec);
}
{
 local $ENV{TZ}='Europe/Berlin';
 tzset();
 is_deeply([bounds('3 months',date(2024,4,30))],[date(2024,2),date(2024,5)],'leap day and DST');
 is_deeply([bounds('6 months',date(2024,12,31))],[date(2024,7),date(2025,1)],'DST and December');
}
tzset();
for my $n (3,6,12) {
 my @r=bounds("$n months",$jan);
 my $ticks=Xplot::Axis::time_ticks(\@r,400,12);
 is(scalar @$ticks,$n,"$n labels");
 is($ticks->[-1],date(2027,1),'January tick');
}
my @long=bounds('18 months',$jan);
my $quarterly=Xplot::Axis::time_ticks(\@long,400,12);
is(scalar @$quarterly,6,'18 months at quarterly intervals');
is($quarterly->[-1],date(2026,11),'quarter crosses calendar year');
my $cfg=Xplot::Config::load('example_months');
is_deeply(Xplot::Navigation::settings($cfg)->{levels},['3 months','6 months','12 months'],'custom zoom');
for my $now ($jan,date(2026,12)) {
 my $plot=svg(Xplot::Config::request_config($cfg,$now));
 my @years=$plot =~ /class="xplot-period"[^>]*>(\d+)</g;
 is_deeply(\@years,$now==$jan ? [2026,2027] : [2026],'no duplicate January year');
 my $text=XML::LibXML->load_xml(string=>$plot)->documentElement->textContent;
 is(scalar(()=$text=~/Jan|Feb|Mär|Apr|Mai|Jun|Jul|Aug|Sep|Okt|Nov|Dez/g),12,'monthly SVG labels');
}
{
 no warnings qw(once redefine);
 local $main::defs{P}={TYPE=>'Xplot',SOURCE_TYPE=>'config',SOURCE_CONFIG=>'example_months'};
 local *main::AttrVal=sub {$_[2]};
 local *main::Log3=sub {};
 local %main::FW_webArgs=(dev=>'P',range=>'6 months',now=>date(2024,5),offset=>-1);
 my ($mime,$body)=Xplot_HTTP();
 is($mime,'image/svg+xml','FHEM HTTP months') or diag $body;
 like($body,qr/>Nov</,'offset propagated');
 $main::FW_webArgs{range}='7 months';
 like((Xplot_HTTP())[1],qr/level not allowed/,'HTTP checks levels');
 local $main::defs{F}={TYPE=>'FileLog'};
 local $main::defs{D}={TYPE=>'DbLog'};
 local *main::FileLog_Get=sub {
  is_deeply([@_[4,5]],['2026-11-01_00:00:00','2027-01-31_23:59:59'],'inclusive FileLog');
  my $data="$_[4] 1\n#$_[6]\n"; $main::internal_data=\$data; return undef;
 };
 local *main::DbLog_Get=sub {
  is_deeply([@_[4,5]],['2026-11-01_00:00:00','2027-02-01_00:00:00'],'exclusive DbLog');
  my $data="$_[4] 1\n"; $main::internal_data=\$data; return undef;
 };
 $cfg->{sources}{f}={type=>'filelog',range=>'12 months',device=>'F',spec=>'4:x:0:'};
 $cfg->{sources}{d}={type=>'dblog',range=>'12 months',device=>'D',source=>'S',reading=>'R'};
 my $request=Xplot::Config::request_config($cfg,$jan,'3 months',1);
 is($request->{axes}{x}{range}{min},date(2026,11),'axis follows scoped override');
}

# #24
{
 local $Xplot::Config::DIRECTORY=$dir;
 sub parse_yaml {
  my ($input)=@_;
  open my $fh,'>:encoding(UTF-8)',"$dir/bad.xplot" or die $!;
  print $fh $input;
  close $fh or die $!;
  return Xplot::Config::load_template('bad');
 }
 my $bad="canvas:\n  width: 1\n      min: 0\n";
 fails(sub {parse_yaml($bad)},qr/bad\.xplot \(line 3\).*bad indenting/,'real YAML::Tiny exception');
 fails(sub {parse_yaml($bad."      min: 0\n")},qr/possible lines 3, 4/,'all candidate lines');
 fails(sub {parse_yaml("canvas:\n  width: 1\n  width: 2\n")},qr/bad\.xplot.*2, 3.*duplicate key/i,'duplicate warning');
 for my $char ("\t","\x{a0}","\x{2003}") {
  my $desc=$char eq "\t" ? 'tab' : sprintf("U+%04X",ord $char);
  fails(sub {parse_yaml("canvas:\n $char  width: 3\n")},qr/bad\.xplot line 2: \Q$desc\E/,'indentation');
  is(parse_yaml("canvas:\n  title: '${char}ok'\n")->{canvas}{title},"${char}ok",'quoted scalar');
 }
 no warnings 'redefine';
 for my $case (["warning in line 'missing'",'location unknown'],["bad at line 2",'line 2'],["in line '  width: 1'",'line 2']) {
  local *YAML::Tiny::read_string=sub {warn "$case->[0] at /opt/fhem/lib/Xplot/Config.pm line 52.\n"};
  eval {parse_yaml($bad)};
  like($@,qr/bad\.xplot \(\Q$case->[1]\E\)/,'parser warning location');
  unlike($@,qr/Config\.pm|line 52/,'no Perl source');
 }
}

# #25
sub layout {
 my ($labels,%options)=@_;
 my $req={canvas=>{width=>600,height=>500},axes=>{y=>{},y2=>{position=>'right'}},
  coordinates=>{main=>{y_axis=>'y'},other=>{y_axis=>'y2'}},
  legend=>{position=>'outside',%options},
  objects=>[map {{label=>'a'x abs($_),coordinates=>$_<0?'other':'main'}} @$labels]};
 return Xplot::Layout::calculate($req,{y=>[],y2=>[]},{},{y=>1,y2=>1},{});
}
for my $side (qw(left right)) {
 my $l=layout([15,15,15],side=>$side);
 is(scalar @{$l->{legend}{rows}{$side}},1,"$side uses full width");
}
my $asym=layout([18,18,-6],position=>'top')->{legend};
is(scalar @{$asym->{rows}{left}[0]},2,'asymmetric allocation');
is(scalar @{$asym->{rows}{right}[0]},1,'right group retained');
my $wide=layout([32,-32],symbols=>1,style=>{font_size=>14})->{legend};
is(scalar @{$wide->{rows}{right}[0]},0,'stagger oversized pair');
my $wrap=layout([20,20,20],wrap=>'true',symbols=>1);
my $one=layout([20,20,20],wrap=>'false',symbols=>1);
is($one->{legend}{height},28,'one row with wrap off');
cmp_ok($one->{box}{height},'>',$wrap->{box}{height},'outside reserve reflects actual rows');
is(layout([2,2,2],layout=>'vertical',wrap=>0)->{legend}{height},64,'vertical unchanged');
fails(sub {layout([2],wrap=>'bad')},qr/Invalid legend wrap/,'invalid wrap');
sub limits {
 my ($axes)=@_;
 my %r=Xplot::Engine::_ranges($axes,{y=>[1,2],b=>[5,90],c=>[-8,10]},sort keys %$axes);
 return \%r;
}
my $axes={y=>{position=>'both'},b=>{range=>{axis=>'y'}}};
is_deeply(limits($axes)->{b},[1,2],'default one-way');
$axes->{b}{range}{shared}='true';
is_deeply(limits($axes)->{y},[1,90],'shared source');
$axes->{c}={range=>{axis=>'b',shared=>1}};
is_deeply(limits($axes)->{b},[-8,90],'transitive sharing');
$axes->{y}{range}={min=>0,max=>60};
is_deeply(limits($axes)->{c},[0,60],'source bounds');
$axes->{y}{type}='log';
fails(sub {limits($axes)},qr/Incompatible/,'type mismatch');
$_->{type}='log' for values %$axes;
delete $axes->{y}{range};
is_deeply(limits($axes)->{c},[1,90],'log excludes nonpositive');
$axes->{y}{range}={axis=>'c'};
fails(sub {limits($axes)},qr/Circular/,'cycle');
fails(sub {limits({y=>{range=>{shared=>1}}})},qr/Invalid shared/,'link required');

# #26
sub title_svg {
 my ($obj)=@_;
 return join '',Xplot::Objects::Shapes::render($obj,10,100,'test','#456');
}
my %coords=(top=>[50,46,'middle'],bottom=>[50,114,'middle'],left=>[2,80,'end'],
 right=>[98,80,'start'],center=>[50,80,'middle']);
for my $type (qw(cylinder pie)) {
 for my $three (0,1) {
  my $obj={type=>$type,width=>80,height=>40,z=>1,zmax=>4,anchor=>'bottom-left',
   title=>'T',title_gap=>8,three_d=>$three,orientation=>$three?'horizontal':'vertical'};
  for my $pos (sort keys %coords) {
   $obj->{title_position}=$pos;
   my ($x,$y,$anchor)=@{$coords{$pos}};
   like(title_svg($obj),qr/<text x="$x" y="$y" text-anchor="$anchor"/,"$type 3D=$three $pos");
  }
 }
}
for my $type (qw(cylinder pie)) {
for my $pos (qw(left right top bottom)) {
 my $s=title_svg({type=>$type,width=>80,height=>40,title=>'T',title_position=>$pos,
  segments=>[{z=>1,text=>'Label',text_position=>$pos},{z=>2}]});
 my ($x,$y)=$s=~/<text x="([^"]+)" y="([^"]+)" [^>]+>T</;
 ok($pos eq 'left' ? $x<-70 : $pos eq 'right' ? $x>90 : $pos eq 'top' ? $y<60 : $y>140,"$type clears $pos label");
}
}
for my $bad ([title_position=>'middle'],[title_gap=>-1]) {
 fails(sub {title_svg({type=>'pie',z=>1,zmax=>2,@$bad})},qr/Invalid title_/,"invalid $bad->[0]");
}
done_testing;

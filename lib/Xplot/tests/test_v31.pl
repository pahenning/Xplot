use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/../..";
use Test::More;
use File::Temp qw(tempdir);
use XML::LibXML;
use Xplot::Config;
use Xplot::Engine;

sub plot {
 my $r=Xplot::Engine::render({api_version=>1,
  datasets=>{d=>{columns=>[qw(x y)],rows=>[[-1,0],[0,10],[10,10],[11,0]]}},
  axes=>{map {$_=>{range=>'0 10'}} qw(x y)},
  objects=>[map {{type=>$_,dataset=>'d'}} qw(lines bars points)],@_});
 die $r->{error}{message} unless $r->{success};
 return XML::LibXML->load_xml(string=>$r->{output}{content});
}
for my $frame (qw(rounded rect none)) {
 my $doc=plot(canvas=>{frame=>$frame});
 my ($clip)=$doc->findnodes('//*[local-name()="clipPath"]/*');
 ok($clip && !$clip->hasAttribute('rx') && !$clip->hasAttribute('ry'),"$frame rectangular clip");
 ok($doc->findnodes('//*[@clip-path]')->size,"$frame clips objects");
 is(!!$doc->findnodes('//*[@rx and @stroke]')->size,!!($frame eq 'rounded'),"$frame visible frame");
}
for my $case (
 ['0 auto',[-2,-1],[0,.5]], [{min=>0},[0],[0,.5]],
 ['auto 0',[1,3],[-.5,0]], [{max=>0},[],[-.5,0]],
 ['0 auto - 2',[0,4],[-2,2]], ['auto 10 +2',[12],[3,12],'log'],
 ['100 auto',[],[100,1000],'log'], ['auto',[2],[.2,20],'log']
) {
 my ($range,$data,$expected,$type)=@$case;
 is_deeply(Xplot::Axis::range({type=>$type//'linear',range=>$range},$data),$expected,"range $range");
}
for my $range ('1 1','2 1','0 auto','1 auto -1') {
 eval { Xplot::Axis::range({type=>'log',range=>$range},[]) };
 like($@,qr/Invalid axis range|positive/,"invalid $range");
}
my $dir=tempdir(CLEANUP=>1);
local $Xplot::Config::DIRECTORY=$dir;
mkdir "$dir/sub";
sub put {
 my ($name,$content)=@_;
 open my $fh,'>',"$dir/$name" or die $!;
 print $fh $content;
 close $fh or die $!;
}
put('demo.xplot','$include{sub/template}');
put('sub/template.xplot',<<'YAML');
api_version: 1
canvas:
  $include{style.yaml}
axes:
  $include{axis}
objects:
  $include{items}
  $include{items}
# $include{ignore}
YAML
put('sub/axis.xplot',"x:\n  type: linear");
put('sub/items.xplot',q{- type: text
  text: '$include{literal}'
  x: 0
  y: 0});
for my $width (400,500) {
 put('sub/style.yaml',"width: $width\n".'title: $fhem{test}');
 my $cfg=Xplot::Config::load('demo',{test=>'Example'});
 is($cfg->{canvas}{width},$width,'nested edits visible');
 is($cfg->{canvas}{title},'Example','parameter');
 is($cfg->{axes}{x}{type},'linear','mapping');
 is($cfg->{objects}[1]{text},'$include{literal}','repeated sequence');
}
for my $name ('template','../demo','missing','../../escape','/etc/passwd') {
 put('sub/template.xplot','$include{'.$name.'}');
 eval {Xplot::Config::load_template('demo')};
 like($@,qr/include.*demo.*template.*line 1/i,"chain $name");
}
for my $mode (qw(outside inside both)) {
 my $doc=plot(axes=>{map {$_=>{range=>'0 10',position=>'both',tick_direction=>$mode}} qw(x y)});
 my ($clip)=$doc->findnodes('//*[local-name()="clipPath"]/*');
 for my $dim (qw(x y)) {
  for my $sign (-1,1) {
   my $a=$clip->getAttribute($dim)+($sign==1?$clip->getAttribute($dim eq 'x'?'width':'height'):0);
   for my $len (2,4) {
    my $from=$a-($mode eq 'both'?$sign*$len:0);
    my $to=$a+($mode eq 'inside'?-1:1)*$sign*$len;
    my ($k,$j)=($dim.'1',$dim.'2');
    ok($doc->findnodes(qq{//*[local-name()="line" and \@$k="$from" and \@$j="$to"]})->size,"$dim $sign $mode $len");
   }
  }
 }
}
eval {plot(axes=>{x=>{tick_direction=>'bad'},y=>{}})};
like($@,qr/tick_direction/,'invalid direction');
use JSON::PP;
require "$FindBin::Bin/../../../FHEM/98_Xplot.pm";
our (%defs,%FW_webArgs,$FW_chash);
sub Log3 {}
sub AttrVal {$_[2]}
sub Authorized {1}
$defs{P}={TYPE=>'Xplot',SOURCE_TYPE=>'config','.SOURCE_CONFIG'=>'live'};
put('live.xplot',<<'YAML');
api_version: 1
navigation:
  enabled: true
canvas:
  $include{title}
sources:
  d:
    type: dblog
    device: DB
    source: sensor
    reading: value
    range: day
axes:
  x:
    type: time
    range: day
  y:
    type: linear
    range: 0 auto
    tick_direction: both
coordinates:
  main:
    x_axis: x
    y_axis: y
objects:
  - type: lines
    dataset: d
YAML
my $title='title: "$lastval{d}/$latestval{d:1}/$latestdate{d}/$latestval{d.z}/$currdate{d}"';
put('title.xplot',$title);
my ($calls,$passes,$value)=(0,0,1);
my $stats=\&Xplot::Variables::_stats;
no warnings qw(redefine once);
local *Xplot::Variables::_stats=sub {++$passes; $stats->(@_)};
local *Xplot::Source::DbLog::get_data=sub {
 ++$calls;
 return {columns=>[qw(x y z)],rows=>$value?[[$value+100,$value,2*$value]]:[]};
};
sub http {
 my ($public,%args)=@_;
 local %FW_webArgs=(dev=>'P',format=>'json',%args);
 my (undef,$body)=$public?Xplot_HTTP(''):Xplot_showLog('');
 return decode_json($body);
}
for my $public (0,1) {
 for my $fork (0,1) {
  local $FW_chash={isChild=>$fork};
  $calls=$passes=0;
  $value=1;
  my $r=http($public);
  ok($r->{success},"initial public=$public fork=$fork") or die explain $r;
  is($passes,2,'one statistics pass per pair');
  is_deeply($r->{latest}{pairs},{'d.y'=>[1,101],'d.z'=>[2,101]},'referenced pairs');
  my $raw=encode_json($r->{latest});
  $value=3;
  my %nav=(now=>time-86400,range=>$public?'day':'day_0');
  like(http($public,%nav,latest=>$raw)->{output}{content},qr{3/1\.0/101/2/103},'historical anchor, offset zero');
  like(http($public,%nav)->{output}{content},qr{3/-/-/-/103},'missing snapshot');
  like(http($public,latest=>$raw,padding_left=>120)->{output}{content},qr{3/1\.0/101/2/103},'layout only');
  like(http($public,%nav,now=>time,latest=>$raw,live=>1)->{output}{content},qr{3/3\.0/103/6/103},'return live');
  is($calls,5,'one query per request');
  $value=0;
  is_deeply(http($public)->{latest}{pairs},{},'empty refresh');
  for my $bad ('x'x8193,'{}','[]',map {encode_json({identity=>'a'x64,pairs=>{'d.y'=>$_}})} ([1],['NaN',1],['1e999',2],[{},1])) {
   ok(!http($public,latest=>$bad)->{success},'reject bad snapshot');
  }
  $value=2;
  put('title.xplot',$title."\nwidth: 650");
  like(http($public,%nav,latest=>$raw)->{output}{content},qr{2/-/-/-/102},'discard after edit');
  put('title.xplot',$title);
 }
}
SKIP: {
 skip 'Node.js not installed',1 unless grep {-x "$_/node"} split /:/,$ENV{PATH};
 is(system('node',"$FindBin::Bin/latest.js"),0,'component and FHEMWEB snapshots, retry, stale responses and 100 refreshes');
}
my $multi=plot(canvas=>{width=>600,height=>520,frame=>'rounded'},
 viewports=>{a=>{row=>0,column=>0},b=>{row=>1,column=>0}},
 coordinates=>{map {$_=>{viewport=>$_,x_axis=>'x',y_axis=>'y'}} qw(a b)},
 objects=>[map {{type=>'lines',dataset=>'d',coordinates=>$_,fill=>1,style=>{fill=>'skyblue'},label=>'Water'}} qw(a b)],
 legend=>{background=>'white',position=>'top'});
is($multi->findnodes('//*[local-name()="clipPath" and not(contains(@id,"-legend")) and not(contains(@id,"-fill-"))]/*[not(@rx)]')->size,2,'two rectangular viewport clips');
is($multi->findnodes('//*[contains(@id,"-legend")]/*[@rx]')->size,2,'separate rounded legends');
for my $type (qw(log time)) {
 my $doc=plot(axes=>{x=>{type=>$type,range=>{min=>1,max=>10000},tick_direction=>'both'},
   y=>{tick_direction=>'inside',ticks=>[[0,'Dry'],[10,'Wet']]}},
   layout=>{sync=>{horizontal=>'column',vertical=>'row'}});
 like($doc->toString,qr/>Wet</,"explicit label $type");
 like($doc->toString,qr/data-xplot-sync-vertical="row"/,"vertical sync $type");
 like($doc->toString,qr/data-xplot-sync-horizontal="column"/,"horizontal sync $type");
}
my $derived={api_version=>1,axes=>{x=>{},y=>{}},
 datasets=>{d=>{columns=>[qw(x y)],rows=>[[1,4],[2,5]]}},
 objects=>[{type=>'lines',dataset=>'d',y=>'y+$latestval{d}+$latestdate{d}'}]};
$passes=0;
my $result=Xplot::Engine::render($derived);
is_deeply($result->{latest}{pairs},{'d.y'=>[5,2]},'derived expression snapshot') or diag explain $result;
is($passes,1,'derived statistics shared');
put('map.xplot',"axes:\n  y:\n    range: {min: 0, offset: -2}\n");
is_deeply(Xplot::Config::load_template('map')->{axes}{y}{range},{min=>0,offset=>-2},'inline numeric mapping');
put('sub/template.xplot',"canvas:\n  title: A\n  title: B\n");
eval {Xplot::Config::load_template('demo')};
like($@,qr/Invalid YAML.*demo.*line/,'malformed expanded YAML');
{
 local $Xplot::Config::DIRECTORY="$FindBin::Bin/../../../www/xplot";
 my $example=Xplot::Engine::render(Xplot::Config::request('example_v31'));
 ok($example->{success},'V31 example renders') or die explain $example;
 my $svg=$example->{output}{content};
 like($svg,qr/<path [^>]*fill="#87CEEB".*class="subtick"/s,'inward marks follow opaque fill');
 require Xplot::PNG;
 Xplot::PNG::convert($svg,"$dir/example.png");
 ok(-s "$dir/example.png",'PNG export');
}
my $snapshot=encode_json(http(1)->{latest});
my $pid=open my $child,'-|';
die $! unless defined $pid;
if (!$pid) {
 require POSIX;
 local $FW_chash={isChild=>1};
 $value=8;
 my $r=http(1,range=>'day',now=>time-86400,latest=>$snapshot);
 POSIX::_exit(($r->{output}{content}//'') =~ m{8/2\.0/102/4/108} ? 0 : 1);
}
close $child;
is($?,0,'fresh child uses only request snapshot');
like(http(1,range=>'day',now=>time-172800,live=>1)->{output}{content},qr{2/-/-/-/102},'stale anchor cannot be marked live');
my $filelog_calls=0;
local *Xplot::Source::FileLog::get_batch=sub {
 ++$filelog_calls;
 return [{columns=>[qw(x y)],rows=>[[10,3],[20,5]]}];
};
my $cfg=Xplot::Config::load('live');
$cfg->{sources}{d}={type=>'filelog',range=>'day',device=>'Log',spec=>'4:sensor:0:'};
$cfg->{canvas}{title}='$latestval{d} / $latestdate{d}';
my $file=Xplot::Config::request_config($cfg);
is($file->{canvas}{title},'5 / 20','FileLog pair');
is($filelog_calls,1,'no extra FileLog batch');
done_testing;

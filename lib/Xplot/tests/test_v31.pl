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
done_testing;

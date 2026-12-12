use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/../..";
use Test::More;
use File::Temp qw(tempdir);
use Xplot::Config;
use Xplot::Engine;
use Xplot::Theme;

sub svg {
 my $r=Xplot::Engine::render({api_version=>1,@_});
 die $r->{error}{message} unless $r->{success};
 return $r->{output}{content};
}

# #1 Fixed ranges make the width of one day exactly 182.5 px.
my $day=86400;
my $ds={columns=>[qw(x y)],rows=>[map {[$day*$_,$_+1]} 1..3]};
for my $align (qw(left center right)) {
 for my $width ('auto','interval',$day) {
  for my $shift (0,1) {
   my $s=svg(axes=>{x=>{range=>{min=>0,max=>4*$day}},y=>{range=>{min=>0,max=>8}}},
    datasets=>{d=>$ds,base=>$ds},objects=>[{type=>'bars',dataset=>'d',align=>$align,
    width=>$width,style=>{fill=>'#abc'},($shift?(shift_dataset=>'base'):())}]);
   my @rect=$s=~/<rect x="([^"]+)" y="([^"]+)" width="([^"]+)" height="[^"]+" fill="#abc"/g;
   my $offset={left=>0,center=>.5,right=>1}->{$align};
   is_deeply(\@rect,[map {(70+($_-$offset)*182.5,345-($_+1)*(1+$shift)*345/8,182.5)} 1..3],
     "bars $align $width shift=$shift including both edges");
  }
 }
}
my %span=Xplot::SVG::_bar_spans([[5],[1],[2],[2]],0,sub {$_[0]},0);
is_deeply(\%span,{1=>[1,1],2=>[1,3],5=>[3,3]},'irregular, duplicate and unsorted X');
is_deeply({Xplot::SVG::_bar_spans([[4]],0,sub {$_[0]},0)},{4=>[5,5]},'singleton');

my $dir=tempdir(CLEANUP=>1);
sub put {
 my ($name,$content)=@_;
 open my $fh,'>',"$dir/$name" or die $!;
 print $fh $content;
 close $fh or die $!;
}
local $Xplot::Config::DIRECTORY=$dir;
put('bad.xplot',"canvas:\n  interacion: ok\n# comment\n'interacion': true\n");
eval {Xplot::Config::load_template('bad')};
like($@,qr/interacion.*line 4/,'#2 top-level error location');
put('ok.xplot',"api_version: 1\ncanvas:\n  width: 400\nnavigation:\n  enabled: false\nobjects:\n  - type: text\n    text: Hello\n    x: 0.5\n    y: 0.5\n  - type: point:circle\n    x: 0.2\n    y: 0.2\n");
my $req=Xplot::Config::request_config(Xplot::Config::load('ok'));
like(svg(%$req),qr/>Hello<.*<circle/s,'#3 axisless YAML');
my $prepared=Xplot::Data::prepare({coordinates=>{c=>{viewport=>'a'}},objects=>[
 {type=>'point',viewport=>'a'},{type=>'text',viewport=>'b'},
 {type=>'point',n=>1},{type=>'text',coordinates=>'c',n=>1}]});
is_deeply([map {$_->{coordinates}} @{$prepared->{objects}}],['c','relative',undef,'c'],'viewport, radial and explicit choice');
ok(!exists $prepared->{objects}[3]{n},'explicit coordinates override n');
for my $type (qw(pie cylinder)) {
 my $o={type=>$type,width=>80,height=>40,z=>1,zmax=>2,anchor=>'bottom-left',
  label=>'legend only',style=>{font_size=>16,text_fill=>'#123'}};
 my $render=sub {join '',Xplot::Objects::Shapes::render($o,10,100,'test','#456')};
 unlike($render->(),qr/<text/,"#4 $type no title");
 $o->{title}='A&B';
 like($render->(),qr/<text x="50" y="48" text-anchor="middle"[^>]*font-size="16"[^>]*fill="#123"[^>]*>A&amp;B</,"$type anchored title");
}

my $mixed=svg(viewports=>{plot=>{column=>0},info=>{column=>1}},
 axes=>{x=>{range=>{min=>0,max=>10}},y=>{range=>{min=>0,max=>10}}},
 coordinates=>{main=>{viewport=>'plot'}},objects=>[
 {type=>'text',x=>5,y=>5,text=>'Cartesian'},
 {type=>'point',n=>1,x=>5,y=>5,coordinates=>'main'},
 {type=>'text',viewport=>'info',x=>.5,y=>.5,text=>'Relative'}]);
like($mixed,qr/>Cartesian<.*<circle.*>Relative</s,'mixed Cartesian and axisless panels');
my $shape=svg(objects=>[{type=>'cylinder',orientation=>'horizontal',x=>.5,y=>.5,
 width=>120,height=>50,title=>'Title',segments=>[{z=>1,text=>'Top',text_position=>'top'}]}]);
my ($ly,$ty)=$shape=~/<text x="[^"]+" y="([^"]+)"[^>]*>Top<.*?<text x="[^"]+" y="([^"]+)"[^>]*>Title</s;
ok(defined($ty) && $ly-$ty>=16,'title clears external text');

use Digest::SHA qw(sha256_hex);
use File::Compare qw(compare);
is(compare($Xplot::Theme::FILE,"$FindBin::Bin/../../../www/xplot/themes.yaml"),0,'identical distributions');
my $themes=Xplot::Theme::load();
sub luminance {
 my @rgb=map {my $v=hex($_)/255; $v<=.04045?$v/12.92:(($v+.055)/1.055)**2.4} $_[0]=~/(..)/g;
 return .2126*$rgb[0]+.7152*$rgb[1]+.0722*$rgb[2];
}
for my $name (qw(default light dark harmony-light harmony-dark)) {
 my $t=$themes->{$name};
 my $p=$t->{colors};
 my @css=sort grep {!/^(?:legacy_.*|.*fill|l\d|solar|grid|battery|gas|water|primary|secondary|accent)$/} keys %$p;
 # Independent digest of sorted CSS4 names + uppercase sRGB hex.
 is(sha256_hex(join '',map {$_.$p->{$_}} @css),'0403cc186ba25224148ed577f5ec1ab774391d0f7c566f33bc01a1e2a41eae77',"$name CSS4");
 my %series=map {$p->{"l$_"}=>1} 0..8;
 is(scalar keys %series,9,"$name distinct series");
 my $bg=luminance(substr($t->{plot_background}//$t->{background}//'#FFFFFF',1));
 for my $hex (sort keys %series) {
  my $lum=luminance(substr($hex,1));
  my $ratio=($lum+.05)/($bg+.05);
  ok($ratio>=3 || $ratio<=1/3,"$name $hex graphical contrast");
 }
 is(Xplot::Theme::resolve($name,'primary',$p),$p->{l0},"$name functional alias");
}
local $Xplot::Theme::FILE="$dir/local";
local $Xplot::Theme::PREFERRED="$dir/preferred";
my $yaml=<<'YAML';
themes:
  default:
    foreground: a
    grid: blank
    frame: clear
    gradients:
      fade:
        stops: '[[0, a], [1, b, 0.5]]'
    colors:
      a: b
      b: c
      c: '#123'
      blank: none
      clear: transparent
YAML
put('local',$yaml);
my $reads=0;
my $calls=0;
my $parse=\&YAML::Tiny::read_string;
my $apply=\&Xplot::Theme::apply;
{
 no warnings 'redefine';
 local *YAML::Tiny::read_string=sub {++$reads; $parse->(@_)};
 local *Xplot::Theme::apply=sub {++$calls; $apply->(@_)};
 my $request={canvas=>{},objects=>[map {{type=>$_,segments=>[
  {color=>'a'},{fill=>'fade',style=>{text_fill=>'b'}},{style=>{fill=>{stops=>[[0,'a'],[1,'blank']]}}}
 ]}} qw(pie cylinder)]};
 my $r=Xplot::Theme::apply($request);
 is($calls,1,'#15 no recursive apply');
 is_deeply([@{$r->{canvas}}{qw(foreground grid_color frame_color)}],['#123','none','transparent'],'#12 forward aliases and special values');
 for my $o (@{$r->{objects}}) {
  my ($a,$b,$c)=@{$o->{segments}};
  is($a->{style}{fill},'#123','segment alias');
  is($b->{style}{text_fill},'#123','segment text');
  is_deeply($b->{style}{fill}{stops},[[0,'#123'],[1,'#123',.5]],'named gradient');
  is_deeply($c->{style}{fill}{stops},[[0,'#123'],[1,'none']],'inline gradient');
 }
 is($request->{objects}[0]{segments}[1]{style}{text_fill},'b','input unchanged');
 Xplot::Theme::load()->{default}{colors}{c}='#fff';
 is(Xplot::Theme::apply($request)->{canvas}{foreground},'#123','cache isolated');
 is($reads,1,'#14 parsed once');
 put('preferred',$yaml=~s/#123/#456/r);
 is(Xplot::Theme::apply($request)->{canvas}{foreground},'#456','preferred appears');
 put('preferred',$yaml=~s/#123/#abcdef/r);
 is(Xplot::Theme::apply($request)->{canvas}{foreground},'#abcdef','live edit');
 put('new',$yaml=~s/#123/#fedcba/r);
 rename "$dir/new","$dir/preferred" or die $!;
 is(Xplot::Theme::apply($request)->{canvas}{foreground},'#fedcba','atomic replacement');
 unlink "$dir/preferred" or die $!;
 is(Xplot::Theme::apply($request)->{canvas}{foreground},'#123','fallback restored');
 for my $bad ('a','missing') {
  put('local',$yaml=~s/b: c/b: $bad/r);
  eval {Xplot::Theme::apply($request)};
  like($@,$bad eq 'a'?qr/Circular.*a -> b -> a/:qr/Unknown color 'missing'.*a -> b -> missing/,'alias diagnostic');
 }
}
done_testing;

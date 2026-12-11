use strict;use warnings;use FindBin;use lib "$FindBin::Bin/../..";use Test::More;use Xplot::Engine;
sub render {my ($o,$c)=@_;my $r=Xplot::Engine::render({api_version=>1,canvas=>{width=>400,height=>150,frame=>'none',%{$c//{}}},objects=>[$o]});ok($r->{success},'render') or diag explain $r;return $r->{output}{content}//'';}
my $base={type=>'cylinder',orientation=>'horizontal',x=>.5,y=>.5,width=>300,height=>50,style=>{fill=>'blue',text_fill=>'white'}};
for my $ori (qw(horizontal vertical)){for my $z (0,25,50,75,100){my $s=render({%$base,orientation=>$ori,z=>$z,zmax=>100,text=>'Level'});like($s,qr/fill="@{[$z>50?'white':'blue']}"[^>]*>Level/,'adaptive color');like($s,qr/<path d="M [^"]+" fill="none" stroke=/,'outer contour');}}
my $s=render({%$base,segments=>[{z=>1,text=>'Tiny A',style=>{fill=>'red'}},{z=>1,text=>'Tiny B',style=>{fill=>'green'}},{z=>20,text=>'Large',style=>{text_fill=>'yellow'}}]});like($s,qr/fill="red"[^>]*>Tiny A/);like($s,qr/fill="green"[^>]*>Tiny B/);like($s,qr/fill="yellow"[^>]*>Large/);
$s=render({%$base,x=>0,y=>0,anchor=>'bottom-left',width=>80,height=>50,z=>1,zmax=>2},{width=>90,height=>60});like($s,qr/translate\(40 35\)/);unlike($s,qr/stroke="#444"/);
done_testing;

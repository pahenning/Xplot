use strict;use warnings;use FindBin;use lib "$FindBin::Bin/../..";use Test::More;use Xplot::Engine;use Xplot::Config;
sub render {my ($o,$c,$link)=@_;my $r=Xplot::Engine::render({api_version=>1,canvas=>{width=>400,height=>200,frame=>'none',%{$c//{}}},objects=>[$o],device_link=>$link});ok($r->{success},'render') or diag explain $r;return $r->{output}{content}//'';}
my $g={type=>'radial',scope=>'object',stops=>[[0,'white'],[1,'blue']]};
for my $z (0,25,50,75,100){my $s=render({type=>'pie',x=>.5,y=>.5,width=>100,height=>100,z=>$z,zmax=>100,style=>{fill=>$g}});like($s,qr/class="xplot-pie-bottom"/);like($s,qr/gradientUnits="userSpaceOnUse"/) if $z;}
my $s=render({type=>'image',x=>.5,y=>.5,size=>'relative',width=>.3,height=>.25,src=>'/test.jpg',fit=>'cover',style=>{opacity=>.8}},{device_link=>'canvas',device_link_color=>'red'},{href=>'/fhem?detail=test',title=>'test'});like($s,qr/<image opacity="0.8"[^>]*width="120" height="50"/);like($s,qr/xMidYMid slice/);like($s,qr/xplot-device-link.*translate\(0 0\).*fill="red"/);
my $cfg={api_version=>1,canvas=>{width=>400,height=>200},sources=>{a=>{type=>'array',columns=>['x','y'],rows=>[[1,2],[2,5]]}},axes=>{y=>{type=>'linear',range=>{min=>0,max=>'1.2*$max{a}'}}},objects=>[{type=>'cylinder',x=>.5,y=>.5,z=>'$currval{a}',zmax=>10}]};
Xplot::Config::normalize_numeric($cfg);my $r=Xplot::Config::request_config($cfg);is($r->{axes}{y}{range}{max},6);is($r->{objects}[0]{z},5);is($cfg->{objects}[0]{z},'$currval{a}');
done_testing;

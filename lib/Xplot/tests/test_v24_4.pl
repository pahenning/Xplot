use strict; use warnings; use Test::More; use FindBin;
use lib "$FindBin::Bin/../../..";
our (%defs,%data,%FW_webArgs,$FW_chash,$FW_ME);
sub AttrVal { $_[2] } sub Log3 {} sub Authorized { 1 }
require "$FindBin::Bin/../../../FHEM/98_Xplot.pm";
my %module; Xplot_Initialize(\%module);
is($data{FWEXT}{'/Xplot_showLog'}{FORKABLE},1,'forkable endpoint');
ok(!$data{FWEXT}{'/Xplot_renderSync'}{FORKABLE},'sync fallback');
$defs{P}={TYPE=>'Xplot',SOURCE_TYPE=>'config'}; $FW_ME='/custom';
{
 no warnings 'redefine';
 my @calls;
 local *Xplot_Render=sub {push @calls,[@_];return {success=>1,output=>{content=>'<svg/>'}}};
 like(Xplot_FW_detail('WEB','P','room'),qr/data-xplot-base="\/custom"/,'custom web base');
 is(scalar @calls,0,'no render in page construction');
 local %FW_webArgs=(dev=>'P'); local $FW_chash={isChild=>1};
 my ($type,$json)=Xplot_showLog('');
 like($type,qr/application\/json/,'JSON response');
 ok(JSON::PP::decode_json($json)->{success},'successful render');
 is($calls[0][4],1,'child status passed');
 %FW_webArgs=(dev=>'P',range=>'month_-1',now=>time-1);
 Xplot_showLog(''); is($calls[-1][1],'month -1','navigation decoded');
 %FW_webArgs=(dev=>'P',range=>'invalid',now=>time-1);
 (undef,$json)=Xplot_showLog('');ok(!JSON::PP::decode_json($json)->{success},'invalid range rejected');
 %FW_webArgs=(dev=>'unknown');(undef,$json)=Xplot_showLog('');ok(!JSON::PP::decode_json($json)->{success},'unknown device rejected');
}
{
 no warnings 'redefine';
 local *Xplot_LoadConfig=sub {{sources=>{a=>{type=>'dblog'}}}};
 my $queried=0; local *Xplot_Request=sub {$queried++; die 'mock query'};
 Xplot_Render('P',undef,undef,1,1); is($queried,1,'DbLog queried in child (V29)');
}
done_testing;

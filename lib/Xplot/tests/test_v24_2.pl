use strict; use warnings; use Test::More; use FindBin;
use lib "$FindBin::Bin/../../..";
use Xplot::Config;
our (%defs,%attrs);
sub AttrVal { $attrs{$_[0]}{$_[1]} // $_[2] }
sub Log3 {}
require "$FindBin::Bin/../../../FHEM/98_Xplot.pm";
local $Xplot::Config::DIRECTORY="$FindBin::Bin/../../../www/xplot";
my %module; Xplot_Initialize(\%module);
is($module{AttrList},'plotReplace:textField-long','obsolete attributes removed');
$defs{P}={};
is(Xplot_Define($defs{P},'P Xplot example_template'),undef,'define');
is($defs{P}{SOURCE_CONFIG},'<html><a href="?cmd=style%20edit%20example_template.xplot">example_template</a></html>','native FHEMWEB HTML internal');
is($defs{P}{'.SOURCE_CONFIG'},'example_template','raw config separate');
$attrs{P}{plotReplace}='device="A" logdevice="L" room="Test"';
is(Xplot_LoadConfig('P')->{canvas}{title},'Test','load raw config');
like(Xplot_ErrorHtml('A&B','<bad>'),qr/href="\?detail=A%26B">A&amp;B<\/a>: Xplot error: &lt;bad&gt;/,'escaped error link');
$attrs{P}{plotReplace}='';
like(Xplot_FW_detail('WEB','P','room'),qr/data-xplot-device="P"/,'deferred plot placeholder');
$defs{P}{SOURCE_CONFIG}='example_template'; delete $defs{P}{'.SOURCE_CONFIG'};
Xplot_FW_detail('WEB','P','room');
is($defs{P}{'.SOURCE_CONFIG'},'example_template','reload migration');
{
 no warnings qw(redefine once);
 local *Xplot_Request=sub { return {canvas=>{width=>800,height=>400}} };
 local *Xplot::Bridge::render=sub { return {success=>1,output=>{content=>'svg'}} };
 my @args;
 local *Xplot::PNG::convert=sub { @args=@_; };
 is(Xplot2Png('P','/tmp/p.png',1200),undef,'width option');
 is($args[2],1200,'width forwarded');
 is(Xplot2Png('P','/tmp/p.png'),undef,'legacy two args');
 is($args[2],undef,'default size');
 is(Xplot2Png('P','/tmp/p.png',{width=>600}),undef,'legacy hash options');
 is($args[2],600,'hash width');
}
SKIP: {
 skip 'XML::LibXML not installed',5 unless eval {require XML::LibXML;1};
 my $doc=XML::LibXML->load_xml(string=>'<svg width="800" height="400" viewBox="0 0 800 400"/>');
 Xplot::PNG::resize_document($doc,1200);
 is($doc->documentElement->getAttribute('width'),1200,'new width');
 is($doc->documentElement->getAttribute('height'),600,'proportional height');
 is($doc->documentElement->getAttribute('viewBox'),'0 0 800 400','viewBox unchanged');
 ok(!eval { Xplot::PNG::resize_document($doc,0);1 },'zero rejected');
 ok(!eval { Xplot::PNG::resize_document($doc,'abc');1 },'invalid width rejected');
}
done_testing;

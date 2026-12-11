use strict; use warnings; use Test::More; use FindBin;
use lib "$FindBin::Bin/../../..";
use MIME::Base64 qw(decode_base64);
require "$FindBin::Bin/../../../FHEM/98_Xplot.pm";
my $hash={}; my $bytes="\x89PNG\r\n\x1a\n\x00\xff";
my ($path,$width);
{
 no warnings 'redefine';
 local *Xplot2Png=sub { (undef,$path,$width)=@_; open my $fh,'>:raw',$path or die $!; print $fh $bytes; close $fh; return undef; };
 is(decode_base64(Xplot_Get($hash,'P','png')),$bytes,'PNG binary round trip');
 ok(!-e $path,'temporary output removed');
 is($width,undef,'default width');
 is(decode_base64(Xplot_Get($hash,'P','png',1200)),$bytes,'PNG with width');
 is($width,1200,'width forwarded');
 like(Xplot_Get($hash,'P','png',0),qr/Invalid PNG width/,'invalid width');
 like(Xplot_Get($hash,'P','png',100,200),qr/Usage/,'extra argument rejected');
}
{
 no warnings 'redefine'; local *Xplot2Png=sub { 'conversion failed' };
 like(Xplot_Get($hash,'P','png'),qr/conversion failed/,'export error returned');
 local *Xplot_Render=sub {{success=>1,output=>{content=>'<svg/>'}}};
 is(Xplot_Get($hash,'P','svg'),'<svg/>','SVG unchanged');
}
like(Xplot_Get($hash,'P','unknown'),qr/png/,'get help includes png');
done_testing;

# Deterministic FileLog substitute for the FHEMWEB/component integration test.
use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/../..";
use JSON::PP;
use Xplot::Config;
require "$FindBin::Bin/../../../FHEM/98_Xplot.pm";
our (%defs,%FW_webArgs);
sub Log3 {}
sub AttrVal { $_[2] }
local $Xplot::Config::DIRECTORY="$FindBin::Bin/../../../www/xplot";
my ($args,$scale,$width)=@ARGV;
%FW_webArgs=%{decode_json($args)};
my $name=$FW_webArgs{dev};
$defs{$name}={TYPE=>'Xplot'};
no warnings qw(redefine once);
local *Xplot_Request=sub {
 my $req=Xplot::Config::request('example_sync_A');
 my $days=$name=~/m$/ ? 30 : 1;
 my $max=$name eq 'wasserm' ? $scale : $name eq 'gasd' ? 100000 : 10;
 my $start=1735689600;
 my $end=$start+86400*$days;
 $req->{canvas}={width=>0+$width,height=>300,title=>$name};
 $req->{datasets}{state}{rows}=[[$start,0],[$end,$max]];
 $req->{axes}={
   x=>{type=>'time',position=>$days==1?'top':'bottom',range=>{min=>$start,max=>$end}},
   y=>{type=>'linear',position=>$name=~/^wasser/?'right':'left',
       label=>$name,range=>{min=>0,max=>0+$max}}
 };
 $req->{legend}={position=>$days==1?'bottom':'top',outside=>1,side=>'auto',reserve=>1};
 $req->{layout}=$name eq 'solo'?{}:{sync=>{horizontal=>'consumable',vertical=>'row'}};
 return $req;
};
my (undef,$json)=Xplot_showLog('');
print $json;

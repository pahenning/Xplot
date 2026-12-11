########################################################################################
#
# demo_viewports.pl
#
# FHEM module for Xplot
#
# Prof. Dr. Peter A. Henning and ChatGPT
#
# $Id: demo_viewports.pl 2026-11-21 pahenning $
#
########################################################################################

use strict; use warnings;
use FindBin; use lib "$FindBin::Bin/../../..";
use Xplot::Engine;
my $req={
 api_version=>1,
 canvas=>{width=>850,height=>740,title=>'Zwei Viewports mit gemeinsamer X-Achse'},
 datasets=>{
  temp=>{columns=>['x','y'],rows=>[[0,12],[1,14],[2,13],[3,16],[4,15]]},
  humid=>{columns=>['x','y'],rows=>[[0,55],[1,62],[2,68],[3,58],[4,72]]},
 },
 axes=>{
  time=>{type=>'linear',label=>'Stunden'},
  temperature=>{type=>'linear',label=>'Temperatur (C)'},
  humidity=>{type=>'linear',label=>'Luftfeuchte (%)'},
 },
 viewports=>{upper=>{row=>0,column=>0},lower=>{row=>1,column=>0}},
 coordinates=>{
  temp=>{type=>'cartesian',viewport=>'upper',x_axis=>'time',y_axis=>'temperature'},
  humid=>{type=>'cartesian',viewport=>'lower',x_axis=>'time',y_axis=>'humidity'},
 },
 objects=>[
  {type=>'line',dataset=>'temp',coordinates=>'temp',style=>{stroke=>'red'}},
  {type=>'line',dataset=>'humid',coordinates=>'humid',style=>{stroke=>'blue'}},
 ],
 layout=>{viewport_gap=>12},
};
my $res=Xplot::Engine::render($req);
die $res->{error}{message} unless $res->{success};
print $res->{output}{content};

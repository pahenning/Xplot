########################################################################################
#
# demo_multi_axis.pl
#
# FHEM module for Xplot
#
# Prof. Dr. Peter A. Henning and ChatGPT
#
# $Id: demo_multi_axis.pl 2026-11-21 pahenning $
#
########################################################################################

use strict; use warnings;
use FindBin; use lib "$FindBin::Bin/../../..";
use Xplot::Engine;
my $req={
 api_version=>1,
 canvas=>{width=>850,height=>430,title=>'Zwei Y-Achsen: Temperatur und Luftfeuchte'},
 datasets=>{
  temp=>{columns=>['x','y'],rows=>[[0,12],[1,14],[2,13],[3,16],[4,15]]},
  humid=>{columns=>['x','y'],rows=>[[0,55],[1,62],[2,68],[3,58],[4,72]]},
 },
 axes=>{
  x=>{type=>'linear',label=>'Stunden',range=>{min=>0,max=>4}},
  y=>{type=>'linear',label=>'Temperatur (C)',range=>{min=>10,max=>20}},
  humidity=>{type=>'linear',label=>'Luftfeuchte (%)',range=>{min=>0,max=>100}},
 },
 coordinates=>{
  main=>{type=>'cartesian',viewport=>'main',x_axis=>'x',y_axis=>'y'},
  humidity=>{type=>'cartesian',viewport=>'main',x_axis=>'x',y_axis=>'humidity'},
 },
 viewports=>{main=>{layout=>'auto'}},
 objects=>[
  {type=>'line',dataset=>'temp',coordinates=>'main',style=>{stroke=>'red',width=>2}},
  {type=>'line',dataset=>'humid',coordinates=>'humidity',style=>{stroke=>'blue',width=>2}},
 ],
};
my $res=Xplot::Engine::render($req);
die $res->{error}{message} unless $res->{success};
print $res->{output}{content};

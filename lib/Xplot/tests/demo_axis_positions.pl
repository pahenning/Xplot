########################################################################################
#
# demo_axis_positions.pl
#
# FHEM module for Xplot
#
# Prof. Dr. Peter A. Henning and ChatGPT
#
# $Id: demo_axis_positions.pl 2026-11-21 pahenning $
#
########################################################################################

use strict; use warnings;
use FindBin; use lib "$FindBin::Bin/../../..";
use Xplot::Engine;
my $req={
 api_version=>1,
 canvas=>{width=>950,height=>480,title=>'Zwei linke Y-Achsen, eine rechte Y-Achse'},
 datasets=>{
  temp=>{columns=>['x','y'],rows=>[[0,12],[1,14],[2,13],[3,16],[4,15]]},
  pressure=>{columns=>['x','y'],rows=>[[0,1005],[1,1007],[2,1009],[3,1006],[4,1012]]},
  humidity=>{columns=>['x','y'],rows=>[[0,55],[1,62],[2,68],[3,58],[4,72]]},
 },
 axes=>{
  x=>{type=>'linear',label=>'Stunden',position=>'bottom',range=>{min=>0,max=>4}},
  y=>{type=>'linear',label=>'Temperatur (C)',position=>'left',range=>{min=>10,max=>20}},
  pressure=>{type=>'linear',label=>'Luftdruck (hPa)',position=>'left',range=>{min=>1000,max=>1020}},
  humidity=>{type=>'linear',label=>'Feuchte (%)',position=>'right',range=>{min=>0,max=>100}},
 },
 coordinates=>{
  main=>{type=>'cartesian',viewport=>'main',x_axis=>'x',y_axis=>'y'},
  pressure=>{type=>'cartesian',viewport=>'main',x_axis=>'x',y_axis=>'pressure'},
  humidity=>{type=>'cartesian',viewport=>'main',x_axis=>'x',y_axis=>'humidity'},
 },
 viewports=>{main=>{layout=>'auto'}},
 objects=>[
  {type=>'line',dataset=>'temp',coordinates=>'main',style=>{stroke=>'red',width=>2}},
  {type=>'line',dataset=>'pressure',coordinates=>'pressure',style=>{stroke=>'green',width=>2}},
  {type=>'line',dataset=>'humidity',coordinates=>'humidity',style=>{stroke=>'blue',width=>2}},
 ],
};
my $res=Xplot::Engine::render($req);
die $res->{error}{message} unless $res->{success};
print $res->{output}{content};

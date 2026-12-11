########################################################################################
#
# demo.pl
#
# FHEM module for Xplot
#
# Prof. Dr. Peter A. Henning and ChatGPT
#
# $Id: demo.pl 2026-11-21 pahenning $
#
########################################################################################

use strict; use warnings;
use FindBin; use lib "$FindBin::Bin/../../..";
use Xplot::Engine;
my $req={api_version=>1,canvas=>{width=>800,height=>400,title=>'Test <notitle> & Perl',background=>'white'},datasets=>{temp=>{columns=>['x','y'],rows=>[[0,12.4],[1,12.6],[2,undef],[3,12.8],[4,13.5]]}},axes=>{x=>{type=>'linear',label=>'Zeit',range=>{min=>0,max=>4}},y=>{type=>'linear',label=>'Temperatur',range=>{min=>10,max=>15}}},coordinates=>{main=>{type=>'cartesian',viewport=>'main',x_axis=>'x',y_axis=>'y'}},viewports=>{main=>{layout=>'auto'}},objects=>[{type=>'line',dataset=>'temp',x=>'x',y=>'y',coordinates=>'main',style=>{stroke=>'#0088cc',width=>2}},{type=>'points',dataset=>'temp',x=>'x',y=>'y',coordinates=>'main'},{type=>'hline',y=>13,style=>{stroke=>'red',dash=>'dashed'}}]};
my $res=Xplot::Engine::render($req); die $res->{error}{message} unless $res->{success}; print $res->{output}{content};

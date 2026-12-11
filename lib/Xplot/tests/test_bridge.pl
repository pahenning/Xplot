########################################################################################
#
# test_bridge.pl
#
# FHEM module for Xplot
#
# Prof. Dr. Peter A. Henning and ChatGPT
#
# $Id: test_bridge.pl 2026-11-21 pahenning $
#
########################################################################################

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/../../..";
use Xplot::Bridge;
my $request={api_version=>1,canvas=>{width=>400,height=>250},datasets=>{d=>{columns=>['x','y'],rows=>[[0,1],[1,2]]}},axes=>{x=>{type=>'linear'},y=>{type=>'linear'}},coordinates=>{main=>{type=>'cartesian',viewport=>'main',x_axis=>'x',y_axis=>'y'}},viewports=>{main=>{layout=>'auto'}},objects=>[{type=>'line',dataset=>'d',x=>'x',y=>'y',coordinates=>'main'}]};
my $called=0;
my $res=Xplot::Bridge::render($request,sub {$called++; die 'callback failed' unless $_[0]{success}});
die 'render failed' unless $res->{success} && $called==1 && $res->{output}{content}=~/<svg\b/;
print "bridge OK\n";

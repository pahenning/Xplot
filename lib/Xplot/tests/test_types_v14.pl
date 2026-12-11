########################################################################################
#
# test_types_v14.pl
#
# FHEM module for Xplot
#
# Prof. Dr. Peter A. Henning and ChatGPT
#
# $Id: test_types_v14.pl 2026-11-21 pahenning $
#
########################################################################################
use strict; use warnings; use Test::More; use FindBin;
use lib "$FindBin::Bin/../../..";
use Xplot::Engine ();
my @types=('line','lines','steps','bars','needles','points',map("points:$_",qw(diamond circle square triangleup triangledown plus cross minus)),'horizontalLineFrom','horizontalLineTo','cubic','quadratic','quadraticSmooth');
for my $type (@types) {
 my $r=Xplot::Engine::render({api_version=>1,canvas=>{width=>600,height=>300},datasets=>{d=>{columns=>['x','y'],rows=>[[0,1],[1,2],[2,1],[3,3]]}},axes=>{x=>{},y=>{}},objects=>[{type=>$type,dataset=>'d',coordinates=>'main'}]});
 ok($r->{success},"$type renders") or diag($r->{error}{message});
 like($r->{output}{content}//'',qr/<(?:path|rect|circle|line|polygon)\b/,"$type emits geometry");
}
my $r=Xplot::Engine::render({api_version=>1,canvas=>{width=>600,height=>300},datasets=>{d=>{columns=>['x','y'],rows=>[[0,1],[1,2]]}},axes=>{x=>{},y=>{}},coordinates=>{main=>{type=>'cartesian',x_axis=>'x',y_axis=>'y'}},objects=>[{type=>'steps',dataset=>'d'}]});
ok($r->{success},'missing viewport defaults to main');
done_testing;

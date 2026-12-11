########################################################################################
#
# test_theme.pl
#
# FHEM module for Xplot
#
# Prof. Dr. Peter A. Henning and ChatGPT
#
# $Id: test_theme.pl 2026-11-21 pahenning $
#
########################################################################################

use utf8;
use strict;
use warnings;
use Test::More;
use FindBin;
use lib "$FindBin::Bin/../../..";
use Xplot::Theme ();
use Xplot::Engine ();
use File::Temp qw(tempfile);

my $themes = Xplot::Theme::load();
ok(exists $themes->{default}, 'default theme');
ok(exists $themes->{dark}, 'dark theme');
my $base = {
 api_version=>1,
 canvas=>{width=>600,height=>300,frame=>'rounded',theme=>'dark',title=>'V [m³]'},
 datasets=>{d=>{columns=>['x','y'],rows=>[[0,1],[1,2]]}},
 axes=>{x=>{type=>'linear'},y=>{type=>'linear',label=>'V [m³]'}},
 coordinates=>{main=>{type=>'cartesian',viewport=>'main',x_axis=>'x',y_axis=>'y'}},
 viewports=>{main=>{layout=>'auto'}},
 objects=>[{type=>'line',dataset=>'d',coordinates=>'main',style=>{stroke=>'gas',width=>2}}],
};
my $req=Xplot::Theme::apply($base);
is($req->{objects}[0]{style}{stroke},'#ba68c8','semantic gas color resolved');
is($req->{canvas}{background},'#202124','dark background');
is($req->{canvas}{foreground},'#eeeeee','dark foreground');
is($req->{canvas}{grid_color},'#444444','dark grid');
is($req->{canvas}{frame_color},'#aaaaaa','dark frame');
is($base->{objects}[0]{style}{stroke},'gas','source request not mutated');
my $result=Xplot::Engine::render($req);
ok($result->{success},'render success') or diag($result->{error}{message});
my $svg=$result->{output}{content}//'';
like($svg,qr/stroke="#ba68c8"/,'semantic stroke rendered');
like($svg,qr/fill="#eeeeee"/,'text uses theme foreground');
like($svg,qr/stroke="#444444"/,'grid uses theme color');
like($svg,qr/stroke="#aaaaaa"/,'frame uses theme color');
like($svg,qr/&#xB3;/,'unicode XML entity');
my $explicit=Xplot::Theme::apply({%$base,canvas=>{%{$base->{canvas}},theme=>'default'},objects=>[{%{$base->{objects}[0]},style=>{stroke=>'#123abc'}}]});
is($explicit->{objects}[0]{style}{stroke},'#123abc','explicit RGB unchanged');
my $bad=eval { Xplot::Theme::apply({%$base,objects=>[{%{$base->{objects}[0]},style=>{stroke=>'bluu'}}]}); 1 };
ok(!$bad && $@ =~ /Unknown color 'bluu'/,'unknown color rejected');
$bad=eval { Xplot::Theme::apply({%$base,canvas=>{%{$base->{canvas}},theme=>'nonexistent'}}); 1 };
ok(!$bad && $@ =~ /Unknown Xplot theme/,'unknown theme rejected');
done_testing;

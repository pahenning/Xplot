use strict;use warnings;use Test::More;use FindBin;use lib "$FindBin::Bin/../..";
use Xplot::Data qw(prepare);use Xplot::Engine ();
my $r={api_version=>1,canvas=>{width=>600,height=>400},axes=>{x=>{},y=>{label=>'Energy',label_position=>'top'}},coordinates=>{main=>{x_axis=>'x',y_axis=>'y'}},legend=>{position=>'top'},datasets=>{a=>{columns=>['x','y'],rows=>[[0,2],[1,3],[2,4]]},b=>{columns=>['x','y'],rows=>[[0,10],[2,20]]}},objects=>[{type=>'lines',dataset=>'a',x=>'x+0.5',y=>'y+$current{b}',x_values=>'interpolate',label=>'First',order=>{draw=>20,legend=>10},style=>{stroke=>'red'}},{type=>'lines',dataset=>'b',label=>'Second',order=>{draw=>10,legend=>20},style=>{stroke=>'blue'}}]};
my $p=prepare($r);is_deeply($p->{datasets}{$p->{objects}[0]{dataset}}{rows},[[0.5,12,0],[1.5,18,0],[2.5,24,0]],'original x lookup and independent transformations');
my $out=Xplot::Engine::render($r);ok($out->{success},'render');my $s=$out->{output}{content}//'';like($s,qr/<text x="[^"]+" y="[^"]+"[^>]*>Energy<\/text>/,'horizontal title');ok(index($s,'>First<')<index($s,'>Second<'),'legend order');
$r->{objects}[0]{x_values}='same';$p=prepare($r);is_deeply($p->{datasets}{$p->{objects}[0]{dataset}}{rows}[1],[undef,undef,undef],'missing match');
$r->{objects}[0]{y}='y/0';$p=prepare($r);is_deeply($p->{datasets}{$p->{objects}[0]{dataset}}{rows}[0],[undef,undef,undef],'division by zero');done_testing();

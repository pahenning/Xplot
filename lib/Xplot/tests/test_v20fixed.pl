use strict; use warnings; use Test::More; use FindBin; use lib "$FindBin::Bin/../..";
use Xplot::Engine (); use Xplot::Layout qw(calculate); use Xplot::Theme ();
my $r={api_version=>1,canvas=>{width=>600,height=>400,frame=>'rounded'},axes=>{x=>{label=>''},y=>{label=>'Energy',label_position=>'top'}},coordinates=>{main=>{x_axis=>'x',y_axis=>'y'}},legend=>{position=>'top',background=>'gray'},datasets=>{a=>{columns=>['x','y'],rows=>[[0,0],[10,10]]}},objects=>[{type=>'lines',dataset=>'a',label=>'Legend'}]};
$r=Xplot::Theme::apply($r); is($r->{legend}{background},'#808080','theme legend color');
my $ticks={x=>[0,10],y=>[0,10]}; my $l=calculate($r,$ticks,{x=>1},{y=>1});
my $o=Xplot::Engine::render($r);ok($o->{success},'render');my $s=$o->{output}{content}//'';
my $fy=$l->{frame_box}{y};my $ty=$fy+12;my $ly=$fy+15-8.4+14;
like($s,qr/<text x="[^"]+" y="$ty"[^>]*>Energy<\/text>/,'top title at frame');
like($s,qr/<text x="[^"]+" y="$ly"[^>]*>Legend<\/text>/,'top legend raised');
like($s,qr/text-anchor="start"[^>]*>0<\/text>/,'left tick anchored inside');
like($s,qr/text-anchor="end"[^>]*>10<\/text>/,'right tick anchored inside');
like($s,qr/fill="#808080" clip-path="url\(#[^"]+-legend\)"/,'background clipped');
$r->{axes}{x}{label}='X';my $l2=calculate($r,$ticks,{x=>1},{y=>1});is($l->{box}{height}-$l2->{box}{height},24,'empty horizontal title releases space');
for my $pos (qw(bottom outside)) {$r->{legend}{position}=$pos;ok(Xplot::Engine::render($r)->{success},"$pos legend renders");}
done_testing();

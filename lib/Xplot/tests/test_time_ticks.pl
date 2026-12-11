########################################################################################
#
# test_time_ticks.pl
#
# FHEM module for Xplot
#
# Prof. Dr. Peter A. Henning and ChatGPT
#
# $Id: test_time_ticks.pl 2026-11-21 pahenning $
#
########################################################################################
use strict; use warnings; use Test::More; use FindBin;
use lib "$FindBin::Bin/../../..";
use Time::Local qw(timelocal);
use Xplot::Axis qw(time_ticks);
my $start=timelocal(0,0,0,21,10,2026);
for my $width (300,600,900) {
 my $ticks=time_ticks([$start,$start+86400],$width,12);
 ok(@$ticks<=12,"at most 12 ticks for width $width");
 for my $t (@$ticks) {
  my @lt=localtime($t);
  is($lt[1],0,"aligned minute for width $width");
 }
}
my $short=time_ticks([$start+73*60,$start+4*3600],900,12);
ok(@$short>=2,'short interval ticks');
for my $t (@$short) { is((localtime($t))[1]%15,0,'quarter-hour alignment') }
done_testing;

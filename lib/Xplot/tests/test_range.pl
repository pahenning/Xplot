########################################################################################
#
# test_range.pl
#
# FHEM module for Xplot
#
# Prof. Dr. Peter A. Henning and ChatGPT
#
# $Id: test_range.pl 2026-11-21 pahenning $
#
########################################################################################

use strict; use warnings; use Test::More; use FindBin; use lib "$FindBin::Bin/../../.."; use Time::Local qw(timelocal); use Xplot::Range qw(bounds);
my $now=timelocal(0,30,12,21,10,2026);
for my $pair (['day -2',19,20],['day',21,22],['2days',20,22]) { my ($r,$start,$end)=@$pair; my ($a,$b)=bounds($r,$now); is($a,timelocal(0,0,0,$start,10,2026),"$r start"); is($b,timelocal(0,0,0,$end,10,2026),"$r end"); }
my ($a,$b)=bounds('year -1',$now); is($a,timelocal(0,0,0,1,0,2025),'last year start'); is($b,timelocal(0,0,0,1,0,2026),'last year end');
($a,$b)=bounds('month',$now); is($a,timelocal(0,0,0,1,10,2026),'month start'); is($b,timelocal(0,0,0,1,11,2026),'month end');
($a,$b)=bounds('week',$now); is($a,timelocal(0,0,0,16,10,2026),'week starts Monday');
done_testing;

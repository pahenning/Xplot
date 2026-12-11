use strict; use warnings; use Test::More; use FindBin;
use lib "$FindBin::Bin/../../..";
use Xplot::Config; use Xplot::Engine; use Xplot::Axis; use Xplot::SVG; use Xplot::Navigation; use Xplot::Source::DbLog;
use File::Temp qw(tempdir); use Time::Local qw(timelocal);
local $Xplot::Config::DIRECTORY=tempdir(CLEANUP=>1);
is(Xplot::Config::create_minimal('test.plot'),'test.plot','create');
ok(Xplot::Engine::render(Xplot::Config::request('test.plot'))->{success},'minimal render');
is(Xplot::Config::create_minimal('test.plot'),'test.plot','reuse');
my $r=[timelocal(0,0,0,1,0,2026),timelocal(0,0,0,1,0,2027)];
my $t=Xplot::Axis::time_ticks($r,400,12); is(scalar @$t,12,'twelve months');
is(Xplot::SVG::tick_text($t->[0],{type=>'time'},$r,1),'Jan','first month');
is(Xplot::SVG::tick_text($t->[11],{type=>'time'},$r,0),'Dez','last month');
is(Xplot::SVG::esc('<notitle>'),'&lt;notitle&gt;','escape');
{ package main; our %defs=(DB=>{TYPE=>'DbLog'}); our $internal_data; sub DbLog_Get { my $s="2026-11-01_12:00:00 12.5\n"; $internal_data=\$s; return undef } }
is(Xplot::Source::DbLog::get_data('DB','sensor','temperature','2026-11-01_00:00:00','2026-11-02_00:00:00')->{rows}[0][1],12.5,'mock DbLog');
ok(Xplot::Navigation::enabled({navigation=>{enabled=>'true'}}),'navigation enabled');
done_testing;

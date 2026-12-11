use strict; use warnings; use Test::More; use FindBin;
use lib "$FindBin::Bin/../../..";
use Xplot::Config (); use Xplot::Source::FileLog (); use Time::Local qw(timelocal);
our %defs=map { $_=>{NAME=>$_,TYPE=>'FileLog'} } qw(L M);
our $internal_data; my @calls; my $bad=0;
sub FileLog_Get {
 my ($hash,$dev,$file,$out,$from,$to,@spec)=@_;
 push @calls,[$dev,$file,$out,$from,$to,@spec];
 my $raw=join '',map { ($_ =~ /empty/ ? '' : "$from ".($_ =~ /^4:/ ? 4 : 7)."\n")."#$_\n" } @spec;
 $raw='' if $bad;
 $internal_data=\$raw; return undef;
}
my $now=timelocal(0,0,12,15,10,2026);
my ($start,$end)=Xplot::Range::bounds('month',$now);
is_deeply([Xplot::Source::FileLog::query_bounds($start,$end)],['2026-11-01_00:00:00','2026-11-30_23:59:59'],'month boundary');
my @year=Xplot::Range::bounds('year',$now);
is((Xplot::Source::FileLog::query_bounds(@year))[1],'2026-12-31_23:59:59','year boundary');
my @spec=('4:a:0:','7:b:0:','4:empty:0:','4:a:0:');
my @bounds=Xplot::Source::FileLog::query_bounds($start,$end);
my $batch=Xplot::Source::FileLog::get_batch('L',\@spec,@bounds);
is(scalar @calls,1,'one call'); is_deeply($batch,[map { Xplot::Source::FileLog::get_data('L',$_,@bounds) } @spec],'same as individual');
is_deeply($batch->[2]{rows},[],'empty block');
$bad=1; ok(!eval { Xplot::Source::FileLog::get_batch('L',\@spec,@bounds);1 },'reject incomplete response'); $bad=0;
my $cfg={canvas=>{},axes=>{x=>{type=>'time',range=>'month'},y=>{type=>'linear'}},coordinates=>{main=>{x_axis=>'x',y_axis=>'y'}},viewports=>{main=>{}},objects=>[],sources=>{}};
for my $i (0..7) { $cfg->{sources}{"s$i"}={type=>'filelog',device=>'L',range=>'month',spec=>{column=>4,regex=>"r$i"}}; }
$cfg->{sources}{other}={type=>'filelog',device=>'M',range=>'month',spec=>'7:b:0:'};
$cfg->{sources}{day}={type=>'filelog',device=>'L',range=>'day',spec=>'7:b:0:'};
$cfg->{sources}{rescan}={type=>'filelog',device=>'L',range=>'month',spec=>'7:b::'};
@calls=(); my $req=Xplot::Config::request_config($cfg,$now);
is(scalar @calls,4,'group by device and range, isolate rescan');
my ($group)=grep { @$_==13 } @calls;
ok($group,'eight specs in one call'); is($group->[4],'2026-11-30_23:59:59','correct upper bound');
is($req->{axes}{x}{range}{max},$end,'axis unchanged');
is(scalar keys %{$req->{datasets}},11,'all datasets');
ok(!Xplot::Source::FileLog::batch_safe('4:a:0:$val'),'custom function isolated');
done_testing;

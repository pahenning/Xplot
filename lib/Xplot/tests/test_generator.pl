use strict; use warnings; use FindBin; use lib "$FindBin::Bin/../..";
use Test::More; use File::Temp qw(tempdir); use Xplot::Generator; use Xplot::Config; use Xplot::Engine;
require "$FindBin::Bin/../../../FHEM/98_Xplot.pm";
our (%defs,$internal_data);
$defs{Log}={TYPE=>'FileLog'};
sub FileLog_analyzeData { return {series=>[
 {device=>'WZ',reading=>'temperature',type=>'numeric',column=>4,regexp=>'^\S+\s+WZ\s+temperature\:(?:\s|$)'},
 {device=>'WZ',reading=>'heating',type=>'binary',column=>4,regexp=>'^\S+\s+WZ\s+heating\:(?:\s|$)',map=>{On=>1,Off=>0}},
 {device=>'WZ',reading=>'text',type=>'text'}]}; }
# Reproduce FileLog's split, regex, lexical @fld eval and numeric filter.
sub FileLog_Get {
 my ($hash,$dev,$file,$out,$from,$to,@specs)=@_; my $ret='';
 for my $spec (@specs) {
  my ($col,$re,$default,$fn)=split /:/,$spec,4;
  for my $l ("$from WZ temperature: 21.5","$from WZ heating: Off","$from WZ heating: On","$from WZ heating: unknown") {
   next unless $l =~ /$re/; my @fld=split / /,$l;
   my $val=$fn ? eval($fn) : $fld[$col-1]; die $@ if $@;
   next unless defined($val) && $val =~ /^-?[.0-9]+(e[-+0-9]+)?$/i;
   $ret.="$fld[0] $val\n";
  }
  $ret.="#$spec\n";
 }
 $internal_data=\$ret; return undef;
}
my $dir=tempdir(CLEANUP=>1); local $Xplot::Config::DIRECTORY=$dir;
my $h={DEF=>'FileLog Log'}; is(main::Xplot_Define($h,'Plot Xplot FileLog Log'),undef,'define'); is($h->{DEF},'Plot','persistent definition'); is($h->{SOURCE_TYPE},'config','normal config');
my $cfg=Xplot::Config::load('Plot'); is(scalar @{$cfg->{objects}},2,'skip text');
my $r=Xplot::Config::request_config($cfg,time); is_deeply([map {$_->[1]} @{$r->{datasets}{s2}{rows}}],[0,1],'mapped before numeric filter');
is($r->{datasets}{s1}{rows}[0][1],21.5,'numeric'); my $o=Xplot::Engine::render($r); ok($o->{success},'render') or diag explain $o;
like(main::Xplot_Define({},'Plot Xplot FileLog Log'),qr/Cannot create/,'no overwrite');
is(main::Xplot_Define({},'Empty Xplot'),undef,'minimal config');
my $spec=Xplot::Source::FileLog::mapped_spec('4:abc::',{"a'\";"=>1}); my @fld=('','','',"a'\";"); my (undef,undef,undef,$fn)=split /:/,$spec,4; is(eval($fn),1,'safe literal');
done_testing;

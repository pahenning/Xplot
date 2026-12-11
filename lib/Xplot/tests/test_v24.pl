use strict; use warnings; use Test::More; use FindBin;
use lib "$FindBin::Bin/../../..";
use Xplot::Config;
use Xplot::Engine;
our %defs; our %attrs; our $calls=0;
sub AttrVal { $attrs{$_[0]}{$_[1]} // $_[2] }
sub Log3 {}
require "$FindBin::Bin/../../../FHEM/98_Xplot.pm";
local $Xplot::Config::DIRECTORY="$FindBin::Bin/../../../www/xplot";
for my $name ('A','B') {
 $defs{$name}={};
 is(Xplot_Define($defs{$name},"$name Xplot example_template"),undef,'define before attributes');
 $defs{$name}{NAME}=$name;
 $attrs{$name}{plotReplace}='device="'.$name.'" logdevice="Log'.$name.'" room={++$main::calls; qq{Room '.$name.'}}';
}
{
 no warnings 'redefine';
 local *Xplot::Source::FileLog::get_batch=sub {
  my ($dev,$specs)=@_;
  return [map { my $spec=$_;
  like($spec,qr/4:[AB]\\x3a(?:temperature|humidity)\\x3a/,'substituted regex');
  like($dev,qr/^Log[AB]$/,'substituted log');
  {columns=>['x','y'],rows=>[[time-3600,10],[time-1800,20]]} } @$specs];
 };
 for my $name ('A','B','A') {
  my $before=$calls;
  my $res=Xplot_Render($name,undef,undef,1);
  ok($res->{success},'render') or diag explain $res;
  like($res->{output}{content}//'',qr/Room $name/,'correct title');
  is($calls,$before+1,'evaluated once');
 }
}
my $p=Xplot_ParseReplace(q(a="a b" b={qq{nested } . "}"} c="a\"b"));
is_deeply($p,[['a','a b',0],['b','qq{nested } . "}"',1],['c','a"b',0]],'parser');
for my $bad ('a="x" a="y"','a={','a="x"b="y"') { ok(!eval { Xplot_ParseReplace($bad);1 },'reject malformed'); }
ok(!eval { Xplot::Config::load('example_template',{});1 },'missing parameter');
my $cfg=Xplot::Config::load('example_template',{device=>'A',logdevice=>'L',room=>q($fhem{device})});
is($cfg->{canvas}{title},q($fhem{device}),'single pass');
is(Xplot::Config::load_template('example_template')->{canvas}{title},q($fhem{room}),'template unchanged');
done_testing;

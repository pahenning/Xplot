########################################################################################
#
# test_config.pl
#
# FHEM module for Xplot
#
# Prof. Dr. Peter A. Henning and ChatGPT
#
# $Id: test_config.pl 2026-11-21 pahenning $
#
########################################################################################

use strict;
use warnings;
use Test::More;
use FindBin;
use lib "$FindBin::Bin/../../..";
use Xplot::Config ();
use Xplot::Engine ();
use File::Temp qw(tempdir);
use File::Copy qw(copy);
my $dir = tempdir(CLEANUP=>1);
copy("$FindBin::Bin/fixtures/gasd.xplot", "$dir/gasd.xplot") or die $!;
local $Xplot::Config::DIRECTORY = $dir;
my $cfg = Xplot::Config::load('gasd');
is(scalar(keys %{$cfg->{sources}}), 4, 'four sources');
is($cfg->{sources}{power}{spec}{column}, 7, 'column retained');
{
  no warnings 'redefine';
  local *Xplot::Source::FileLog::get_batch = sub {
    my ($device,$specs,$from,$to)=@_;
    return [map { my $spec=$_;
    is($device,'GasD','FileLog device');
    like($from, qr/^\d{4}-/, 'from timestamp');
    like($spec, qr/\\x3a/, 'colon encoded for FileLog');
    {columns=>['x','y'],rows=>[[1795200000,1],[1795203600,2]]} } @$specs];
  };
  my $req = Xplot::Config::request('gasd', 1795207200);
  is(scalar(keys %{$req->{datasets}}),4,'four datasets');
  ok($req->{axes}{time}{range}{max} > $req->{axes}{time}{range}{min},'time axis interval');
  my $result = Xplot::Engine::render($req);
  ok($result->{success},'render succeeds') or diag($result->{error}{message});
  like($result->{output}{content}//'', qr/<svg/, 'SVG generated');
}
done_testing;

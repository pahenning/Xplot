########################################################################################
#
# test_filelog_adapter.pl
#
# FHEM module for Xplot
#
# Prof. Dr. Peter A. Henning and ChatGPT
#
# $Id: test_filelog_adapter.pl 2026-11-21 pahenning $
#
########################################################################################

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/../../..";
use Xplot::Source::FileLog ();
{
 package main;
 our %defs = (GasD => { NAME=>'GasD', TYPE=>'FileLog' });
 our $internal_data;
 sub FileLog_Get {
   my ($hash,$device,$file,$out,$from,$to,$spec)=@_;
   die 'Bad arguments' unless $device eq 'GasD' && $file eq 'CURRENT' && $out eq 'INT' && $spec eq '4:G.Verb.energy\x3a:0:';
   my $str = "2026-11-20_12:00:00 12.5\n2026-11-20_12:01:00 13.2\n#4:G.Verb.energy\\x3a:0:\n";
   $internal_data=\$str;
   return undef;
 }
}
my $data=Xplot::Source::FileLog::get_data('GasD','4:G.Verb.energy\x3a:0:', '2026-11-20_11:00:00','2026-11-20_13:00:00');
die 'Incorrect dataset' unless @{$data->{rows}}==2 && $data->{rows}[0][1]==12.5 && $data->{rows}[1][1]==13.2;
print "FileLog adapter OK\n";

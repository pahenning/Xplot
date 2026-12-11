package Xplot::Source::DbLog;
use strict; use warnings;
use Time::Local qw(timelocal);
use Xplot::Axis qw(is_num);
#-----------------------------------------------
# Retrieve data from DbLog
sub get_data {
 my ($device,$source,$reading,$from,$to,$map)=@_;
 for ($device,$source,$reading) { die 'Invalid DbLog identifier' unless defined && /\A[A-Za-z0-9_.-]+\z/ }
 my $hash=$main::defs{$device};
 die "Unknown DbLog device $device" unless $hash && ($hash->{TYPE}//'') eq 'DbLog';
 local $main::internal_data;
 my $err=main::DbLog_Get($hash,$device,'history','INT',$from,$to,"$source:$reading");
 die "DbLog error: $err" if defined($err) && length($err);
 die 'DbLog returned no internal data' unless ref($main::internal_data) eq 'SCALAR';
 my @rows;
 for (split /\n/,${$main::internal_data}) {
  next if /^\s*(?:#|$)/;
  my ($y,$m,$d,$h,$mi,$s,$v)=/\A(\d{4})-(\d\d)-(\d\d)[_ ](\d\d):(\d\d):(\d\d)\s+(\S+)\s*\z/;
  die "Unexpected DbLog data: $_" unless defined $v;
  $v=exists($map->{$v})?$map->{$v}:undef if $map;
  die "Non-numeric DbLog value" unless is_num($v) || ($map && !defined($v));
  push @rows,[timelocal($s,$mi,$h,$d,$m-1,$y),defined($v)?0+$v:undef];
 }
 return {columns=>['x','y'],rows=>\@rows};
}
1;

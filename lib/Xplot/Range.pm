########################################################################################
#
# Range.pm
#
# FHEM module for Xplot
#
# Prof. Dr. Peter A. Henning and ChatGPT
#
# $Id: Range.pm 2026-11-21 pahenning $
#
########################################################################################

package Xplot::Range;
use strict;
use warnings;
use Time::Local qw(timelocal_nocheck);
use Exporter 'import';
our @EXPORT_OK = qw(bounds);

# Calendar-aligned local-time intervals; offsets shift by whole intervals.
#-----------------------------------------------
# Calculate time range boundaries
sub bounds {
  my ($spec, $now) = @_;
  $now = time unless defined $now;
  die 'Invalid range' if !defined($spec) || ref($spec);
  return ($now-86400, $now) if $spec eq 'last_24h';
  $spec =~ /\A\s*(hour|day|week|month|year|([1-9]\d*)\s*(hours|days|months|years))(?:\s+([+-]?\d+))?\s*\z/
    or die "Unsupported time range: $spec";
  my ($kind,$n,$plural,$offset)=($1,$2,$3,$4);
  my $unit = $plural // $kind;
  $unit =~ s/s\z//;
  $n //= 1;
  $offset //= 0;
  die 'Range count too large' if $n > 10000 || abs($offset)>10000;
  my @t = localtime($now);
  my ($y,$m,$d,$h)=($t[5]+1900,$t[4]+1,$t[3],$t[2]);
  my $anchor;
  if ($unit eq 'hour') { $anchor = _epoch($y,$m,$d,$h) }
  elsif ($unit eq 'day') { $anchor = _epoch($y,$m,$d,0) }
  elsif ($unit eq 'week') {
    my $dow=($t[6]+6)%7; # Monday = 0
    $anchor = _epoch($y,$m,$d-$dow,0);
  }
  elsif ($unit eq 'month') { $anchor = _epoch($y,$m,1,0) }
  else { $anchor = _epoch($y,1,1,0) }
  my $end = _shift($anchor,$unit,$offset*$n + 1);
  my $start = _shift($anchor,$unit,$offset*$n - $n + 1);
  # For a single unit, offset=0 means the current calendar interval.
  return ($start,$end);
}
#-----------------------------------------------
# Convert local time to an epoch
sub _epoch {
  my ($y,$m,$d,$h)=@_;
  return timelocal_nocheck(0,0,$h,$d,$m-1,$y);
}
#-----------------------------------------------
# Shift a calendar time
sub _shift {
  my ($epoch,$unit,$steps)=@_;
  my @t=localtime($epoch);
  if ($unit eq 'hour') { return _epoch($t[5]+1900,$t[4]+1,$t[3],$t[2]+$steps) }
  if ($unit eq 'day') { return _epoch($t[5]+1900,$t[4]+1,$t[3]+$steps,0) }
  if ($unit eq 'week') { return _epoch($t[5]+1900,$t[4]+1,$t[3]+7*$steps,0) }
  if ($unit eq 'month') {
    my $index = ($t[5]+1900)*12 + $t[4] + $steps;
    my $year = int($index/12);
    my $month = $index - $year*12 + 1;
    return _epoch($year,$month,1,0);
  }
  return _epoch($t[5]+1900+$steps,1,1,0);
}
1;

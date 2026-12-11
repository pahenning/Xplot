########################################################################################
#
# FileLog.pm
#
# FHEM module for Xplot
#
# Prof. Dr. Peter A. Henning and ChatGPT
#
# $Id: FileLog.pm 2026-11-21 pahenning $
#
########################################################################################

package Xplot::Source::FileLog;
use strict;
use warnings;
use Time::Local qw(timelocal);
use POSIX qw(strftime);

#-----------------------------------------------
# Convert range bounds to FileLog timestamps
sub query_bounds {
  my ($start,$end)=@_;
  die "Empty FileLog interval" unless $end>$start;
  return map { strftime("%Y-%m-%d_%H:%M:%S",localtime($_)) } ($start,$end-1);
}

# Arbitrary FileLog Perl functions and historical rescans can depend on
# the order of processing. Keep these specifications isolated.
#-----------------------------------------------
# Check whether a column specification can be batched
sub batch_safe {
  my ($spec)=@_;
  my (undef,undef,$default,$fn)=split /:/,$spec,4;
  return defined($default) && length($default) && (!defined($fn) || $fn eq "" || $fn eq "int");
}

# FileLog splits specifications on literal colons, even escaped ones.
sub escape_regex {
  my ($regex)=@_;
  # The analyzer uses noncapturing groups only for boundaries. General
  # noncapturing groups with backreferences must not be silently rewritten.
  $regex =~ s/\(\?:\\s\|\$\)/(?=\\s|\$)/g;
  $regex =~ s/\\\\|\\:|:/ $& eq '\\\\' ? $& : '\\x3a' /ge;
  return $regex;
}

# Build a restricted Perl expression for FileLog's existing eval hook.
# Map keys are encoded as character numbers, never interpolated as code.
sub mapped_spec {
  my ($spec,$map)=@_;
  my ($column,$regex,$default,$fn)=split /:/,$spec,4;
  die 'Invalid mapped FileLog column' unless $column =~ /\A[1-9]\d*\z/;
  die 'Cannot combine FileLog map with an existing function' if defined($fn) && length($fn);
  my $field='$fld['.($column-1).']';
  my $expr='undef';
  for my $key (reverse sort keys %$map) {
    my $v=$map->{$key};
    die 'Invalid FileLog map value' unless defined($v) && !ref($v) && $v =~ /\A[+-]?(?:\d+(?:\.\d*)?|\.\d+)(?:[eE][+-]?\d+)?\z/ && abs($v)<1e300;
    my $literal=length($key) ? 'join("",map{chr($_)}('.join(',',unpack('U*',$key)).'))' : '""';
    $expr='('.$field.'eq('.$literal.')?'.sprintf('%.15g',$v).':'.$expr.')';
  }
  return "$column:${regex}::".'(defined('.$field.')?'.$expr.':undef)';
}

# Runs only inside the FHEM main process. The rendering engine is FHEM-free.
#-----------------------------------------------
# Retrieve one FileLog dataset
sub get_data {
  my ($device, $spec, $from, $to,$map) = @_;
  return get_batch($device,[$spec],$from,$to,[$map])->[0];
}

#-----------------------------------------------
# Retrieve and split multiple FileLog datasets
sub get_batch {
  my ($device,$specs,$from,$to,$maps)=@_;
  die "Missing FileLog specifications" unless ref($specs) eq "ARRAY" && @$specs;
  die 'Missing FileLog device' unless defined $device && $device =~ /\A[A-Za-z0-9_.-]+\z/;
  die 'Invalid FileLog column specification' if grep { !defined($_) || $_ !~ /\A\d+:[^\s]*\z/ } @$specs;
  die 'Invalid from/to timestamp' unless defined $from && defined $to
    && $from =~ /\A\d{4}-\d\d-\d\d_\d\d:\d\d:\d\d\z/
    && $to   =~ /\A\d{4}-\d\d-\d\d_\d\d:\d\d:\d\d\z/;
  no strict 'refs';
  die "Unknown FileLog device $device" unless exists $main::defs{$device};
  my $hash = $main::defs{$device};
  die "$device is not a FileLog" unless ($hash->{TYPE}//'') eq 'FileLog';
  my @effective=map { $maps && $maps->[$_] ? mapped_spec($specs->[$_],$maps->[$_]) : $specs->[$_] } 0..$#$specs;
  # FileLog_Get writes a SCALAR reference into the FHEM-global internal_data.
  # We deliberately call the existing FileLog parser, not the filesystem.
  local $main::internal_data;
  my $error = main::FileLog_Get($hash, $device, 'CURRENT', 'INT', $from, $to, @effective);
  die "FileLog error: $error" if defined $error && length $error;
  die 'FileLog returned no internal data' unless ref($main::internal_data) eq 'SCALAR';
  my $raw = ${$main::internal_data};
  my @rows;
  my @datasets;
  for my $line (split /\n/, $raw) {
    $line =~ s/\r\z//;
    next if $line =~ /^\s*$/;
    if ($line =~ /^#(.*)$/) {
      die "Unexpected FileLog dataset separator: $line" unless @datasets < @$specs && $1 eq $effective[@datasets];
      push @datasets, {columns=>["x","y"],rows=>[@rows]};
      @rows=();
      next;
    }
    my ($date,$value) = $line =~ /\A(\d{4}-\d\d-\d\d_\d\d:\d\d:\d\d)\s+([^\s]+)\s*\z/
      or die "Unexpected FileLog data line: $line";
    my $map=$maps ? $maps->[@datasets] : undef;
    # Mapped values are already numeric when returned by FileLog.
    die "Non-numeric FileLog value: $value" unless ($map && !defined($value)) || $value =~ /\A[+-]?(?:\d+(?:\.\d*)?|\.\d+)(?:[eE][+-]?\d+)?\z/i;
    my ($yr,$mo,$day,$hh,$mm,$ss) = $date =~ /(\d{4})-(\d\d)-(\d\d)_(\d\d):(\d\d):(\d\d)/;
    my $epoch = eval { timelocal($ss,$mm,$hh,$day,$mo-1,$yr) };
    die "Invalid FileLog timestamp: $date" if $@ || !defined $epoch;
    push @rows, [$epoch, defined($value)?0+$value:undef];
  }
  die "Incomplete FileLog batch response" if @rows || @datasets != @$specs;
  return \@datasets;
}
1;

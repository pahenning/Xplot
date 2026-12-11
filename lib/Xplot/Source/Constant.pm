########################################################################################
#
# Constant.pm
#
# FHEM module for Xplot
#
# Prof. Dr. Peter A. Henning and ChatGPT
#
# $Id: Constant.pm 2026-11-21 pahenning $
#
########################################################################################
package Xplot::Source::Constant;
use strict;
use warnings;
use Time::Local qw(timelocal);
use Xplot::Axis qw(is_num);

#-----------------------------------------------
# Validate a numeric constant
sub _number {
  my ($value,$field) = @_;
  die "Missing $field" unless defined($value) && !ref($value);
  die "Invalid numeric $field: $value" unless is_num($value);
  return 0+$value;
}
#-----------------------------------------------
# Resolve a constant x coordinate
sub _xvalue {
  my ($value,$field) = @_;
  die "Missing $field" unless defined($value) && !ref($value);
  return 0+$value if is_num($value);
  if ($value =~ /\A(\d{4})-(\d\d)-(\d\d)[_ T](\d\d):(\d\d)(?::(\d\d))?\z/) {
    my ($year,$month,$day,$hour,$minute,$second)=($1,$2,$3,$4,$5,$6//0);
    my $t=eval { timelocal($second,$minute,$hour,$day,$month-1,$year) };
    die "Invalid timestamp $field: $value" if $@;
    my @lt=localtime($t);
    die "Invalid timestamp $field: $value" unless $lt[5]+1900==$year && $lt[4]+1==$month && $lt[3]==$day && $lt[2]==$hour && $lt[1]==$minute;
    return $t;
  }
  die "Invalid timestamp $field: $value";
}
#-----------------------------------------------
# Generate constant source data
sub get_data {
  my ($type,$cfg,$xmin,$xmax)=@_;
  die 'Constant configuration must be a hash' unless ref($cfg) eq 'HASH';
  my @rows;
  if ($type eq 'consty') {
    my $y=_number($cfg->{value},'consty.value');
    my $from=exists($cfg->{from}) ? _xvalue($cfg->{from},'consty.from') : $xmin;
    my $to=exists($cfg->{to}) ? _xvalue($cfg->{to},'consty.to') : $xmax;
    die 'consty requires an X-axis range or explicit from and to' unless defined($from) && defined($to);
    die 'consty.from must be <= consty.to' unless $from<=$to;
    @rows=([$from,$y],[$to,$y]);
  } elsif ($type eq 'constx') {
    my $x=_xvalue($cfg->{time}//$cfg->{x},'constx.time');
    my $y=_number($cfg->{y},'constx.y');
    my $y2=exists($cfg->{y2}) ? _number($cfg->{y2},'constx.y2') : $y;
    @rows=([$x,$y],[$x,$y2]);
  } else { die "Unsupported constant source type: $type" }
  return {columns=>['x','y'],rows=>\@rows};
}
1;

package Xplot::Navigation;
use strict; use warnings;
use Xplot::Range ();
#-----------------------------------------------
# Return available navigation levels
sub levels { return [ 'hour','6 hours','day','week','month','year','5 years' ] }
#-----------------------------------------------
# Check whether navigation is enabled
sub enabled { my ($cfg)=@_; return ref($cfg->{navigation}) eq 'HASH' && ($cfg->{navigation}{enabled}//'') =~ /\A(?:true|1)\z/i }
#-----------------------------------------------
# Determine navigation settings
sub settings {
 my ($cfg)=@_; return unless enabled($cfg);
 my $n=$cfg->{navigation}; my $levels=$n->{levels}//$n->{zoom_levels}//levels();
 die 'Invalid zoom levels' unless ref($levels) eq 'ARRAY' && @$levels;
 for (@$levels) { Xplot::Range::bounds($_); die 'Offsets not allowed in zoom levels' if / [+-]?\d+$/ }
 my ($axis)=grep { ($_->{type}//'') eq 'time' && defined($_->{range}) && !ref($_->{range}) } map {$cfg->{axes}{$_}} sort keys %{$cfg->{axes}};
 return unless $axis;
 my $range=$axis->{range}; my $off=0; $off=$1 if $range =~ s/\s+([+-]?\d+)$//;
 return {group=>$n->{group}//'main',levels=>$levels,range=>$range,offset=>$off};
}
1;

########################################################################################
#
# Coordinates.pm
#
# FHEM module for Xplot
#
# Prof. Dr. Peter A. Henning and ChatGPT
#
# $Id: Coordinates.pm 2026-11-21 pahenning $
#
########################################################################################

package Xplot::Coordinates;
use strict; use warnings;
use Exporter 'import'; our @EXPORT_OK=qw(map_x map_y);
#-----------------------------------------------
# Map an x coordinate to pixels
sub map_x { my ($v,$r,$box)=@_; return $box->{x}+($v-$r->[0])*$box->{width}/($r->[1]-$r->[0]) }
#-----------------------------------------------
# Map a y coordinate to pixels
sub map_y { my ($v,$r,$box)=@_; return $box->{y}+$box->{height}-($v-$r->[0])*$box->{height}/($r->[1]-$r->[0]) }
1;

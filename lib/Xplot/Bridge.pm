########################################################################################
#
# Bridge.pm
#
# FHEM module for Xplot
#
# Prof. Dr. Peter A. Henning and ChatGPT
#
# $Id: Bridge.pm 2026-11-21 pahenning $
#
########################################################################################

package Xplot::Bridge;
use strict;
use warnings;
use Xplot::Engine ();

# API for the FHEM-facing layer. Currently synchronous; later replace this
# implementation with BlockingCall while preserving the callback signature.
#-----------------------------------------------
# Render a request through the engine
sub render {
  my ($request, $callback) = @_;
  my $result = Xplot::Engine::render($request);
  $callback->($result) if defined $callback;
  return $result;
}
1;

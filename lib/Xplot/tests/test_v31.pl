use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/../..";
use Test::More;
use File::Temp qw(tempdir);
use XML::LibXML;
use Xplot::Config;
use Xplot::Engine;

sub plot {
 my $r=Xplot::Engine::render({api_version=>1,
  datasets=>{d=>{columns=>[qw(x y)],rows=>[[-1,0],[0,10],[10,10],[11,0]]}},
  axes=>{map {$_=>{range=>'0 10'}} qw(x y)},
  objects=>[map {{type=>$_,dataset=>'d'}} qw(lines bars points)],@_});
 die $r->{error}{message} unless $r->{success};
 return XML::LibXML->load_xml(string=>$r->{output}{content});
}
for my $frame (qw(rounded rect none)) {
 my $doc=plot(canvas=>{frame=>$frame});
 my ($clip)=$doc->findnodes('//*[local-name()="clipPath"]/*');
 ok($clip && !$clip->hasAttribute('rx') && !$clip->hasAttribute('ry'),"$frame rectangular clip");
 ok($doc->findnodes('//*[@clip-path]')->size,"$frame clips objects");
 is(!!$doc->findnodes('//*[@rx and @stroke]')->size,!!($frame eq 'rounded'),"$frame visible frame");
}
done_testing;

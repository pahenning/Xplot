package Xplot::PNG;
use strict; use warnings;
use File::Temp qw(tempfile);
use File::Basename qw(dirname);
#-----------------------------------------------
# Convert SVG to a PNG file
sub convert {
 my ($svg,$filename,$width)=@_;
 require XML::LibXML;
 my $parser=XML::LibXML->new(no_network=>1,load_ext_dtd=>0,expand_entities=>0);
 die 'DOCTYPE forbidden' if $svg =~ /<!DOCTYPE/i;
 my $doc=$parser->load_xml(string=>$svg);
 die 'Not SVG' unless $doc->documentElement->localname eq 'svg';
 for my $node ($doc->findnodes('//*[local-name()="foreignObject"]')) { $node->unbindNode; }
 $svg=$doc->toString(0);
 if (defined $width) {
  resize_document($doc,$width);
  $svg=$doc->toString(0);
 }
 require Image::LibRSVG;
 my ($fh,$tmp)=tempfile('.xplot-XXXXXX',DIR=>dirname($filename),UNLINK=>0); close $fh;
 my $ok=eval {
  my $r=Image::LibRSVG->new();
  die 'SVG load failed' unless $r->loadImageFromString($svg);
  $r->saveAs($tmp,'png');
  open my $in,'<:raw',$tmp or die $!; read($in,my $magic,8); close $in;
  die 'PNG conversion failed' unless $magic eq "\x89PNG\r\n\x1a\n";
  rename($tmp,$filename) or die "Cannot rename PNG: $!"; 1;
 };
 unless ($ok) { my $e=$@; unlink $tmp; die $e }
 return $filename;
}
#-----------------------------------------------
# Resize SVG dimensions proportionally
sub resize_document {
 my ($doc,$width)=@_;
 die 'Invalid PNG width (positive integer required)' unless !ref($width) && $width =~ /\A[1-9][0-9]*\z/;
 my $root=$doc->documentElement;
 my ($w,$h)=map {$root->getAttribute($_)} qw(width height);
 die 'Invalid SVG dimensions' unless $w =~ /\A\d+(?:\.\d+)?\z/ && $h =~ /\A\d+(?:\.\d+)?\z/ && $w>0 && $h>0;
 my $height=int($h*$width/$w+0.5); $height=1 if $height<1;
 $root->setAttribute('width',$width);
 $root->setAttribute('height',$height);
 return $doc;
}
1;

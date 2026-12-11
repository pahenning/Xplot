########################################################################################
#
# Expression.pm
#
# FHEM module for Xplot
#
# Prof. Dr. Peter A. Henning and ChatGPT
#
# $Id: Expression.pm 2026-11-22 pahenning $
#
########################################################################################
package Xplot::Expression;
use strict; use warnings;
use Exporter 'import'; our @EXPORT_OK=qw(compile_expression evaluate_expression);
#-----------------------------------------------
# Compile an arithmetic expression
sub compile_expression {
 my ($expr,$columns)=@_; die 'Invalid function' unless defined($expr) && !ref($expr);
 my @tok;my %refs;
 pos($expr)=0;
 while (pos($expr)<length($expr)) {
  if ($expr =~ /\G\s+/gc) {next}
  if ($expr =~ /\G\$(?:current|currval|curr)\{([A-Za-z_][A-Za-z0-9_.-]*)\}/gc) {push @tok,['ref',$1];$refs{$1}=1;next}
  if ($expr =~ /\G((?:\d+(?:\.\d*)?|\.\d+)(?:[eE][+-]?\d+)?)/gc) {push @tok,['num',0+$1];next}
  if ($expr =~ /\G([()+*\/-])/gc) {push @tok,[$1];next}
  if ($expr =~ /\G([A-Za-z_][A-Za-z0-9_]*)/gc) {die "Invalid character or unknown column $1" unless $columns && exists $columns->{$1};push @tok,['col',$1];next}
  die 'Invalid character in function';
 }
 my $i=0;
 my ($sum,$product,$unary);
 $unary=sub {
  my $t=$tok[$i] or die 'Incomplete function';
  if ($t->[0] eq '+'||$t->[0] eq '-') {$i++;return ['un',$t->[0],$unary->()]}
  if ($t->[0] eq '(') {$i++;my $n=$sum->();die 'Missing closing parenthesis' unless $tok[$i] && $tok[$i][0] eq ')';$i++;return $n}
  die 'Invalid function term' unless $t->[0] eq 'num'||$t->[0] eq 'ref'||$t->[0] eq 'col';$i++;return $t;
 };
 $product=sub {my $n=$unary->();while ($tok[$i] && ($tok[$i][0] eq '*'||$tok[$i][0] eq '/')) {my $op=$tok[$i++][0];$n=['bin',$op,$n,$unary->()]}return $n};
 $sum=sub {my $n=$product->();while ($tok[$i] && ($tok[$i][0] eq '+'||$tok[$i][0] eq '-')) {my $op=$tok[$i++][0];$n=['bin',$op,$n,$product->()]}return $n};
 my $tree=$sum->();die 'Unexpected token in function' if $i<@tok;
 return ($tree,[sort keys %refs]);
}
#-----------------------------------------------
# Evaluate a compiled expression
sub evaluate_expression {
 my ($node,$vars,$cols)=@_;my $kind=$node->[0];
 return $node->[1] if $kind eq 'num';
 return $cols->{$node->[1]} if $kind eq 'col';
 return $vars->{$node->[1]} if $kind eq 'ref';
 if ($kind eq 'un') {my $v=evaluate_expression($node->[2],$vars,$cols);return undef unless defined $v;return $node->[1] eq '-'?-$v:$v}
 my $a=evaluate_expression($node->[2],$vars,$cols);my $b=evaluate_expression($node->[3],$vars,$cols);
 return undef unless defined($a)&&defined($b);
 return $a+$b if $node->[1] eq '+';
 return $a-$b if $node->[1] eq '-';
 return $a*$b if $node->[1] eq '*';
 return undef if $b==0;
 return $a/$b;
}
1;

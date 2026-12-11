########################################################################################
#
# Theme.pm
#
# FHEM module for Xplot
#
# Prof. Dr. Peter A. Henning and ChatGPT
#
# $Id: Theme.pm 2026-11-22 pahenning $
#
########################################################################################

package Xplot::Theme;
use strict;
use warnings;
use YAML::Tiny ();
use Encode qw(decode FB_CROAK);
use File::Basename qw(dirname);

our $FILE = dirname(__FILE__) . '/themes.yaml';

#-----------------------------------------------
# Load theme definitions
sub load {
  my $preferred = '/opt/fhem/www/xplot/themes.yaml';
  my $file = -f $preferred ? $preferred : $FILE;
  open my $fh, '<:raw', $file or die "Cannot open theme file $FILE: $!";
  local $/;
  my $raw = <$fh>;
  close $fh;
  my $docs = YAML::Tiny->read_string(decode('UTF-8', $raw, FB_CROAK));
  die "Invalid theme YAML: ".($YAML::Tiny::errstr // 'unknown error') unless $docs && @$docs == 1;
  my $themes = $docs->[0]{themes};
  die 'Theme file must contain a themes mapping' unless ref($themes) eq 'HASH';
  return $themes;
}

#-----------------------------------------------
# Normalize an RGB color
sub _rgb {
  my ($value, $context) = @_;
  die "Invalid RGB color in $context" unless defined($value) && !ref($value)
    && $value =~ /\A\#[0-9a-fA-F]{3}(?:[0-9a-fA-F]{3})?\z/;
  return $value;
}

#-----------------------------------------------
# Resolve a theme color
sub resolve {
  my ($theme, $name, $palette) = @_;
  die 'Color must be a scalar' unless defined($name) && !ref($name);
  return _rgb($name, 'explicit color') if $name =~ /\A#/;
  # Backward compatibility with pre-theme canvas backgrounds.
  return $name if $name =~ /\A(?:white|black|none|transparent)\z/;
  die "Unknown color '$name' in theme '$theme'"
    unless ref($palette) eq 'HASH' && exists $palette->{$name};
  return _rgb($palette->{$name}, "theme '$theme' color '$name'");
}

#-----------------------------------------------
# Apply theme defaults
sub apply {
  my ($request) = @_;
  die 'Request must be a hash' unless ref($request) eq 'HASH';
  my $canvas = $request->{canvas};
  die 'Canvas must be a hash' unless ref($canvas) eq 'HASH';
  my $name = $canvas->{theme} // 'default';
  die 'Invalid theme name' unless !ref($name) && $name =~ /\A[A-Za-z0-9_-]+\z/;
  my $themes = load();
  die "Unknown Xplot theme '$name'" unless exists $themes->{$name};
  my $theme = $themes->{$name};
  die "Invalid Xplot theme '$name'" unless ref($theme) eq 'HASH' && ref($theme->{colors}) eq 'HASH';
  for my $key (qw(foreground grid frame)) {
    _rgb($theme->{$key}, "theme '$name' $key");
  }
  my %canvas = (%$canvas);
  require Xplot::Typography;
  my $resolve_text=sub {my $s=shift;return unless ref($s) eq 'HASH';for my $k (qw(text_fill text_fill_outside)) {$s->{$k}=resolve($name,$s->{$k},$theme->{colors}) if defined $s->{$k};}};
  $canvas{style}=Xplot::Typography::merge($theme->{style},$canvas->{style});$resolve_text->($canvas{style});$resolve_text->($canvas{title_style});
  for my $h (values %{$request->{axes}//{}},values %{$request->{viewports}//{}},(exists $request->{legend} ? $request->{legend} : ())) {next unless ref($h) eq 'HASH';$resolve_text->($h->{$_}) for qw(style title_style tick_style);$h->{style}{stroke}=resolve($name,$h->{style}{stroke},$theme->{colors}) if defined $h->{style}{stroke};}

  $canvas{background} = resolve($name, $canvas{background} // $theme->{background} // 'none', $theme->{colors});
  $canvas{plot_background} = resolve($name, $canvas{plot_background} // $theme->{plot_background} // 'none', $theme->{colors});
  $canvas{foreground} = resolve($name, $canvas{foreground} // $theme->{foreground}, $theme->{colors});
  $canvas{grid_color} = resolve($name, $canvas{grid_color} // $theme->{grid}, $theme->{colors});
  $canvas{device_link_color}=resolve($name,$canvas{device_link_color},$theme->{colors}) if defined $canvas{device_link_color};
  $canvas{frame_color} = resolve($name, $canvas{frame_color} // $theme->{frame}, $theme->{colors});
  my @objects;
  for my $object (@{$request->{objects} // []}) {
    die 'Invalid plot object' unless ref($object) eq 'HASH';
    my %copy = %$object;
    my $styles=$request->{styles}//{};die 'Invalid styles' unless ref($styles) eq 'HASH';
    my $type=$object->{type}//'';$type=~s/:.*//;
    my $defaults=$styles->{$type}//{};die 'Invalid type style' unless ref($defaults) eq 'HASH';
    my %local=%{$object->{style}//{}}; $local{text_fill}=$local{fill} if $type eq "text" && defined($local{fill}) && !defined($local{text_fill}); $object={%$object,style=>{%$defaults,%local}} if %$defaults || %local;
    if (exists $object->{style}) {
      die 'Invalid object style' unless ref($object->{style}) eq 'HASH';
      my %style = %{$object->{style}};
      if (exists $style{fill}) {my $g=$style{fill};$g=$theme->{gradients}{$g} if !ref($g) && exists($theme->{gradients}{$g}); if (ref($g) eq 'HASH') { require Xplot::Config; my $st=Xplot::Config::parse_flow($g->{stops},'gradient stops'); die 'Invalid gradient stops: expected at least two stop lists' unless ref($st) eq 'ARRAY' && @$st>=2; for (@$st) {die 'Invalid gradient stop: expected [position, color, optional opacity]' unless ref($_) eq 'ARRAY' && @$_>=2 && @$_<=3 && !grep { !defined($_) || ref($_) } @$_;} $g={%$g,stops=>$st}; $style{fill}={%$g,stops=>[map {[$_->[0],resolve($name,$_->[1],$theme->{colors}),@$_[2..$#$_]]} @{$g->{stops}}]}; } else {$style{fill}=resolve($name,$g,$theme->{colors});}}
      $style{stroke} = resolve($name, $style{stroke}, $theme->{colors}) if exists $style{stroke};
      $resolve_text->(\%style);$copy{style} = \%style;
    }
    if (($object->{type}//'') =~ /^(cylinder|pie)$/) {
      $copy{empty_fill}=resolve($name,$copy{empty_fill},$theme->{colors}) if defined $copy{empty_fill};
      if (ref($copy{segments}) eq 'ARRAY') { $copy{segments}=[map {my %p=%$_; my $fill=$p{style}{fill}//$p{fill}//$p{color}; if(defined $fill){my $r=apply({canvas=>{theme=>$name},objects=>[{style=>{fill=>$fill}}]});$p{style}={%{$p{style}//{}},fill=>$r->{objects}[0]{style}{fill}};} $resolve_text->($p{style});\%p} @{$copy{segments}}]; }
    }
    push @objects, \%copy;
  }
  my %legend;
  if (exists $request->{legend}) {
    die 'Invalid legend' unless ref($request->{legend}) eq 'HASH';
    %legend = %{$request->{legend}};
    $legend{background}=resolve($name,$legend{background},$theme->{colors}) if exists $legend{background};
  }
  return {%$request, styles=>{}, canvas => \%canvas, objects => \@objects, (exists $request->{legend} ? (legend=>\%legend) : ())};
}
1;

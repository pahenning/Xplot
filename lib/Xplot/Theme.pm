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
use Xplot::Axis qw(is_num);
use Time::HiRes ();
use Storable qw(dclone);
use Encode qw(decode FB_CROAK);
use File::Basename qw(dirname);
use File::Spec ();
use Cwd qw(abs_path);

our $FILE = File::Spec->catfile(dirname(abs_path(__FILE__)), '..', '..', 'www', 'xplot', 'themes.yaml');

#-----------------------------------------------
# Load theme definitions
my ($signature,$cached);
my %resolved;

sub load { return dclone(_themes()) }

sub _themes {
  my $file = $FILE;
  my @stat = Time::HiRes::stat($file);
  die "Cannot stat theme file $file: $!" unless @stat;
  my $key = join "\0", $file, @stat[0,1,7,9,10];
  return $cached if defined($signature) && $signature eq $key;
  open my $fh, '<:raw', $file or die "Cannot open theme file $file: $!";
  local $/;
  my $raw = <$fh>;
  close $fh;
  my $docs = YAML::Tiny->read_string(decode('UTF-8', $raw, FB_CROAK));
  die "Invalid theme YAML: ".($YAML::Tiny::errstr // 'unknown error') unless $docs && @$docs == 1;
  my $themes = $docs->[0]{themes};
  die 'Theme file must contain a themes mapping' unless ref($themes) eq 'HASH';
  %resolved=();
  ($signature,$cached)=($key,$themes);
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
  my %seen;
  my @path;
  while (1) {
    die "Color must be a scalar in theme '$theme'" unless defined($name) && !ref($name);
    return _rgb($name, 'explicit color') if $name =~ /\A#/;
    return $name if $name =~ /\A(?:none|transparent)\z/;
    return $name if $name =~ /\A(?:white|black)\z/ && !exists $palette->{$name};
    push @path,$name;
    my $path=join(' -> ',@path);
    die "Circular color reference in theme '$theme': $path" if $seen{$name}++;
    die "Unknown color '$name' in theme '$theme': $path"
      unless ref($palette) eq 'HASH' && exists $palette->{$name};
    $name=$palette->{$name};
  }
}

sub hatch {
  my ($fill,$foreground)=@_;
  my %p=(angle=>45,spacing=>8,width=>1,cross=>0,background=>'none',color=>$foreground,%$fill);
  for my $key (keys %p) {
    die "Unknown hatch parameter $key" unless $key =~ /\A(?:type|angle|spacing|width|cross|background|color)\z/;
    die "Invalid hatch $key" if !defined($p{$key}) || ref($p{$key});
  }
  for my $key (qw(angle spacing width)) {
    die "Invalid hatch $key" unless is_num($p{$key}) && ($key eq 'angle' || $p{$key}>0);
  }
  die 'Invalid hatch cross' unless $p{cross} =~ /\A(?:true|false|1|0)\z/i;
  $p{cross}=($p{cross} =~ /^(true|1)$/i) ? 1 : 0;
  return \%p;
}

sub _fill {
  my ($theme,$name,$fill,$foreground)=@_;
  my $patterns=$theme->{patterns}//{};
  if (!ref($fill) && exists $patterns->{$fill}) {
    die "Invalid hatch pattern $fill" unless ref($patterns->{$fill}) eq 'HASH'
      && ($patterns->{$fill}{type}//'hatch') eq 'hatch';
    $fill={%{$patterns->{$fill}},type=>'hatch'};
  }
  my $gradients=$theme->{gradients}//{};
  $fill=$gradients->{$fill} if !ref($fill) && exists $gradients->{$fill};
  return resolve($name,$fill,$theme->{colors}) unless ref($fill) eq 'HASH';
  if (($fill->{type}//'') eq 'hatch') {
    my $p=hatch($fill,$foreground);
    $p->{$_}=resolve($name,$p->{$_},$theme->{colors}) for qw(color background);
    return $p;
  }
  require Xplot::Config;
  my $stops=Xplot::Config::parse_flow($fill->{stops},'gradient stops');
  die 'Invalid gradient stops: expected at least two stop lists'
    unless ref($stops) eq 'ARRAY' && @$stops>=2;
  my @resolved;
  for my $stop (@$stops) {
    die 'Invalid gradient stop: expected [position, color, optional opacity]'
      unless ref($stop) eq 'ARRAY' && @$stop>=2 && @$stop<=3 && !grep { !defined || ref } @$stop;
    push @resolved,[$stop->[0],resolve($name,$stop->[1],$theme->{colors}),@$stop[2..$#$stop]];
  }
  return {%$fill,stops=>\@resolved};
}

#-----------------------------------------------
# Validate aliases once per selected theme and file revision.
sub _resolved_theme {
  my ($name)=@_;
  my $themes = _themes();
  return $resolved{$name} if exists $resolved{$name};
  die "Unknown Xplot theme '$name'" unless exists $themes->{$name};
  my $theme = $themes->{$name};
  die "Invalid Xplot theme '$name'" unless ref($theme) eq 'HASH' && ref($theme->{colors}) eq 'HASH';
  $theme={%$theme,colors=>{%{$theme->{colors}}}};
  die 'Invalid theme patterns' if exists($theme->{patterns}) && ref($theme->{patterns}) ne 'HASH';
  for my $key (keys %{$theme->{patterns}//{}}) {
    die "Ambiguous hatch pattern $key" if exists($theme->{gradients}{$key}) || exists($theme->{colors}{$key});
  }
  for my $color (sort keys %{$theme->{colors}}) {
    $theme->{colors}{$color}=resolve($name,$color,$theme->{colors});
  }
  for my $key (qw(foreground grid frame)) {
    resolve($name,$theme->{$key},$theme->{colors});
  }
  return $resolved{$name}=$theme;
}

# Apply theme defaults
sub apply {
  my ($request) = @_;
  die 'Request must be a hash' unless ref($request) eq 'HASH';
  my $canvas = $request->{canvas};
  die 'Canvas must be a hash' unless ref($canvas) eq 'HASH';
  my $name = $canvas->{theme} // 'default';
  die 'Invalid theme name' unless !ref($name) && $name =~ /\A[A-Za-z0-9_-]+\z/;
  my $theme = _resolved_theme($name);
  my %canvas = (%$canvas);
  require Xplot::Typography;
  my $resolve_text=sub {my $s=shift;return unless ref($s) eq 'HASH';for my $k (qw(text_fill text_fill_outside legend_text_fill)) {$s->{$k}=resolve($name,$s->{$k},$theme->{colors}) if defined $s->{$k};}};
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
      $style{fill}=_fill($theme,$name,$style{fill},$canvas{foreground}) if exists $style{fill};
      $style{stroke} = resolve($name, $style{stroke}, $theme->{colors}) if exists $style{stroke};
      $resolve_text->(\%style);$copy{style} = \%style;
    }
    if (($object->{type}//'') =~ /^(cylinder|pie|ring)$/) {
      $copy{empty_fill}=resolve($name,$copy{empty_fill},$theme->{colors}) if defined $copy{empty_fill};
      if (ref($copy{segments}) eq 'ARRAY') {
        $copy{segments}=[map {
          my %segment=%$_;
          my %style=%{$segment{style}//{}};
          my $fill=$style{fill}//$segment{fill}//$segment{color};
          $style{fill}=_fill($theme,$name,$fill,$canvas{foreground}) if defined $fill;
          $resolve_text->(\%style);
          $segment{style}=\%style if %style;
          \%segment
        } @{$copy{segments}}];
      }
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

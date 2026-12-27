########################################################################################
#
# 98_Xplot.pm
#
# FHEM module for Xplot
#
# Prof. Dr. Peter A. Henning and ChatGPT
#
# $Id: 98_Xplot.pm 2026-11-21 pahenning $
#
########################################################################################

# FHEM integration for the Xplot Perl engine.
package main;
use strict;
use warnings;
our (%defs,%data,%FW_webArgs);
our $FW_chash;
our $FW_ME;
use lib '/opt/fhem/lib';
use Xplot::Bridge ();
use Xplot::Source::FileLog ();
use Xplot::Config ();
use Xplot::Generator ();
use Xplot::Navigation ();
use Xplot::PNG ();
use JSON::PP ();
use MIME::Base64 ();
use File::Temp ();
use Text::Balanced qw(extract_codeblock extract_delimited);
use Xplot::SVG ();
use POSIX qw(strftime);
use Encode qw(encode_utf8 decode FB_CROAK);

#-----------------------------------------------
# Register the module and HTTP endpoints
sub Xplot_Initialize {
  my ($hash) = @_;
  $hash->{DefFn}    = 'Xplot_Define';
  $hash->{UndefFn}  = 'Xplot_Undef';
  $hash->{GetFn}    = 'Xplot_Get';
  $hash->{AttrList} = 'plotReplace:textField-long';
  $hash->{FW_detailFn} = 'Xplot_FW_detail';
  $hash->{FW_summaryFn} = 'Xplot_FW_detail';
  $hash->{FW_atPageEnd} = 1;
  $data{FWEXT}{'/Xplot_showLog'} = {FUNC=>'Xplot_showLog', FORKABLE=>1};
  $data{FWEXT}{'/Xplot_render'} = {FUNC=>'Xplot_HTTP', FORKABLE=>1};
  $data{FWEXT}{'/Xplot_renderSync'} = {FUNC=>'Xplot_showLog'};
}

#-----------------------------------------------
# Encode a URL parameter
sub Xplot_UrlEncode {
  my ($value)=@_;
  my $encoded=encode_utf8($value);
  $encoded =~ s/([^A-Za-z0-9_.~-])/sprintf('%%%02X',ord($1))/ge;
  return $encoded;
}

#-----------------------------------------------
# Build the configuration editor link
sub Xplot_ConfigLink {
  my ($config)=@_;
  return '<html><a href="?cmd=style%20edit%20'.Xplot_UrlEncode($config.'.xplot').'">'.
    Xplot::SVG::esc($config).'</a></html>';
}

#-----------------------------------------------
# Build a linked error message
sub Xplot_ErrorHtml {
  my ($name,$error)=@_;
  return '<div class="xplot-error"><a href="?detail='.Xplot_UrlEncode($name).'">'.
    Xplot::SVG::esc($name).'</a>: Xplot error: '.Xplot::SVG::esc($error).'</div>';
}

#-----------------------------------------------
# Format configuration errors without Perl's internal source location.
sub Xplot_ConfigError {
  my ($error)=@_;
  $error =~ s/ at [^\n]+ line \d+\.?\s*\z//;
  $error =~ s/\s+\z//;
  return "Xplot configuration error: $error";
}

# Define and validate an Xplot device
sub Xplot_Define {
  my ($hash, $def) = @_;
  my @args = split /\s+/, $def;
  my ($name, $type, @source) = @args;
  if (!@source) {
    my $config=eval { Xplot::Config::create_minimal($name) };
    return Xplot_ConfigError($@) if $@;
    @source=($config);
  }
  return 'Usage: define <name> Xplot <config> OR define <name> Xplot FileLog <device> OR define <name> Xplot <device> <reading>'
    unless @source == 1 || @source == 2;
  if (@source == 2 && $source[0] eq 'FileLog') {
    my $device=$source[1];
    return "Unknown FHEM device: $device" unless exists $defs{$device};
    return "$device is not a FileLog device" unless ($defs{$device}{TYPE}//'') eq 'FileLog';
    my $plotrange=defined(&AttrVal) ? AttrVal($device,'plotrange','') : '';
    return 'Xplot automatic generation does not yet support monthly plot ranges'
      if $plotrange =~ /\A\s*month(?:\s|\z)/i;
    my $ok=eval {
      die 'FileLog_analyzeData is not installed' unless defined &FileLog_analyzeData;
      my $analysis=FileLog_analyzeData($device);
      die 'Invalid FileLog analysis' unless ref($analysis) eq 'HASH';
      die $analysis->{error} if $analysis->{error};
      die 'Invalid FileLog series' unless ref($analysis->{series}) eq 'ARRAY';
      my %devices=map { ($_->{device}//'')=>1 } grep { ($_->{type}//'') =~ /\A(?:numeric|binary)\z/ } @{$analysis->{series}};
      my @series;
      for my $s (@{$analysis->{series}}) {
        next unless ($s->{type}//'') =~ /\A(?:numeric|binary)\z/;
        my $label=$s->{label}//$s->{reading};
        $label="$s->{device}: $label" if keys(%devices)>1;
        my $src={type=>'filelog',device=>$device,spec=>{regex=>Xplot_Unicode($s->{regexp}),column=>$s->{column}}};
        $src->{map}={map { Xplot_Unicode($_)=>$s->{map}{$_} } keys %{$s->{map}}} if ref($s->{map}) eq 'HASH';
        push @series,{name=>Xplot_Unicode($label),type=>$s->{type},source=>$src,
          (defined($s->{unit}) && length($s->{unit}) ? (unit=>Xplot_Unicode($s->{unit})) : ())};
      }
      my $cfg=Xplot::Generator::generate({title=>Xplot_Unicode($device),series=>\@series});
      Xplot::Config::write_config($name,$cfg);
      1;
    };
    return Xplot_ConfigError($@) unless $ok;
    @source=($name);
    $hash->{DEF}=$name;
  }
  if (@source == 1) {
    my $config = $source[0];
    return 'Invalid Xplot configuration name' unless $config =~ /\A[A-Za-z0-9_.-]+\z/;
    my $ok = eval { my $template=Xplot::Config::load_template($config); Xplot::Config::validate($template); 1 };
    return Xplot_ConfigError($@) unless $ok;
    $hash->{SOURCE_TYPE} = 'config';
    $hash->{'.SOURCE_CONFIG'} = $config;
    $hash->{SOURCE_CONFIG} = Xplot_ConfigLink($config);
    delete $hash->{SOURCE_DEVICE};
    delete $hash->{SOURCE_READING};
  } else {
    my ($device, $reading) = @source;
    return "Unknown FHEM device: $device" unless exists $defs{$device};
    $hash->{SOURCE_TYPE} = 'reading';
    $hash->{SOURCE_DEVICE} = $device;
    $hash->{SOURCE_READING} = $reading;
    delete $hash->{SOURCE_CONFIG};
    delete $hash->{'.SOURCE_CONFIG'};
  }
  $hash->{STATE} = 'initialized';
  return undef;
}

#-----------------------------------------------
# Release the device
sub Xplot_Undef { return undef; }

# Parse all pairs before evaluating any expression. Names may contain any
# characters except whitespace, equals and the closing placeholder delimiter.
#-----------------------------------------------
# Parse template replacement parameters
sub Xplot_ParseReplace {
  my ($input)=@_;
  my @pairs; my %seen;
  while ($input =~ s/\A\s+// || length $input) {
    last unless length $input;
    $input =~ s/\A([^\s=}]+)=// or die 'Invalid plotReplace name/value pair';
    my $key=$1;
    die "Duplicate plotReplace parameter '$key'" if $seen{$key}++;
    my $expr=substr($input,0,1) eq '{' ? 1 : 0;
    my ($token,$rest);
    if ($expr) { ($token,$rest)=extract_codeblock($input,'{}'); }
    elsif (substr($input,0,1) eq '"') { ($token,$rest)=extract_delimited($input,'"'); }
    else { die "Expected quoted string or Perl expression for '$key'"; }
    die "Unterminated plotReplace value for '$key'" unless defined($token) && length($token);
    die "Missing separator after '$key'" if length($rest) && $rest !~ /\A\s/;
    my $body=substr($token,1,-1);
    $body =~ s/\\(["\\])/$1/g unless $expr;
    push @pairs,[$key,$body,$expr];
    $input=$rest;
  }
  return \@pairs;
}
#-----------------------------------------------
# Load the device configuration
sub Xplot_Unicode {
  my ($value)=@_;
  return $value if utf8::is_utf8($value);
  my $copy=$value;
  my $decoded=eval { decode("UTF-8",$copy,FB_CROAK) };
  return $@ ? $value : $decoded;
}

sub Xplot_LoadConfig {
  my ($name)=@_;
  my %params;
  for my $pair (@{Xplot_ParseReplace(AttrVal($name,'plotReplace',''))}) {
    my ($key,$body,$expr)=@$pair;
    my $value=$body;
    if ($expr) {
      # Trusted administrator configuration, not a request parameter.
      my $ok=eval { $value=eval $body; die $@ if $@; 1 };
      die "plotReplace '$key': $@" unless $ok;
    }
    die "Invalid plotReplace result for '$key'" unless defined($value) && !ref($value);
    # FHEM may return UTF-8 octets rather than character strings.
    $params{$key}=Xplot_Unicode($value);
  }
  return Xplot::Config::load($defs{$name}{'.SOURCE_CONFIG'} // $defs{$name}{SOURCE_CONFIG},\%params);
}

#-----------------------------------------------
# Build the rendering request
sub Xplot_Request {
  my ($name,$range,$now,$cfg,$scoped,$context) = @_;
  my $hash = $defs{$name};
  die "Unknown plot device: $name" unless $hash;
  return Xplot::Config::request_config($cfg // Xplot_LoadConfig($name),$now,$range,$scoped,$context//{frozen=>0}) if ($hash->{SOURCE_TYPE}//'') eq 'config';
  my $device = $hash->{SOURCE_DEVICE};
  my $reading = $hash->{SOURCE_READING};
  die 'No source configured' unless defined $device && defined $reading;
  die "Source device $device no longer exists" unless exists $defs{$device};
  my $raw = ReadingsVal($device, $reading, undef);
  die "Reading $device:$reading is missing" unless defined $raw;
  # Reject non-finite values and strings; preserve decimal values.
  die "Reading $device:$reading is not numeric: $raw"
    unless $raw =~ /\A[+-]?(?:(?:\d+(?:\.\d*)?)|(?:\.\d+))(?:[eE][+-]?\d+)?\z/;
  my $value = 0 + $raw;
  my ($width,$height)=(800,400);
  my $delta = abs($value) * 0.1;
  $delta = 1 if $delta < 1;
  return {
    api_version => 1,
    canvas => { width => 0+$width, height => 0+$height,
                title => "$device: $reading = $raw", background => 'white' },
    datasets => { current => { columns => ['x','y'],
      rows => [[0,$value],[1,$value]] } },
    axes => {
      x => { type => 'linear', label => 'Aktueller Wert', range => { min => 0, max => 1 } },
      y => { type => 'linear', label => $reading,
             range => { min => $value-$delta, max => $value+$delta } },
    },
    coordinates => { main => { type => 'cartesian', viewport => 'main',
                                x_axis => 'x', y_axis => 'y' } },
    viewports => { main => { layout => 'auto' } },
    objects => [
      { type => 'line', dataset => 'current', x => 'x', y => 'y',
        coordinates => 'main', style => { stroke => '#0088cc', width => 2 } },
      { type => 'points', dataset => 'current', x => 'x', y => 'y',
        coordinates => 'main' },
    ],
  };
}

#-----------------------------------------------
# Render a plot and return its metadata
# Accept display data only. Convert scalars to numbers before substitution.
sub Xplot_Snapshot {
  my ($raw)=@_;
  return unless defined $raw;
  die "Invalid latest snapshot size\n" if ref($raw) || length($raw)>8192;
  my $s=eval { JSON::PP->new->max_depth(4)->decode($raw) };
  die "Invalid latest snapshot\n" unless ref($s) eq 'HASH' && keys(%$s)==2 &&
    ($s->{identity}//'') =~ /\A[a-f0-9]{64}\z/ && ref($s->{pairs}) eq 'HASH';
  for my $key (keys %{$s->{pairs}}) {
    my $pair=$s->{pairs}{$key};
    die "Invalid latest pair\n" unless $key =~ /\A[A-Za-z_][A-Za-z0-9_]*\.[A-Za-z_][A-Za-z0-9_]*\z/ &&
      ref($pair) eq 'ARRAY' && @$pair==2 && !grep {!Xplot::Axis::is_num($_)} @$pair;
    $_=0+$_ for @$pair;
  }
  return $s;
}

sub Xplot_Render {
  my ($name,$range,$now,$web_link,$forked,$options) = @_;
  $options //= {};
  my ($cfg,$settings);
  my $request = eval {
    if (($defs{$name}{SOURCE_TYPE}//'') eq 'config') {
      $cfg=Xplot_LoadConfig($name);

      die 'Navigation disabled' if defined($range) && $web_link && !Xplot::Navigation::enabled($cfg);
      if ($web_link || $options->{public}) {
        $settings=eval { Xplot::Navigation::settings($cfg) };
        Log3($name,2,"Xplot navigation: $@") if $@;
      }
      if ($options->{public} && defined($range)) {
        die "Navigation disabled\n" unless $settings;
        my $level=$range; $level =~ s/ [+-]?\d+$//;
        die "Navigation level not allowed\n" unless grep {$_ eq $level} @{$settings->{levels}};
      }
    }
    die "Navigation disabled\n" if $options->{public} && defined($range) && !$settings;
    my $live=$options->{live}//0;
    die "Invalid live flag\n" unless $live =~ /\A[01]\z/;
    my $frozen=defined($range) || defined($options->{latest});
    if ($live && $settings && defined($range) &&
        $range eq "$settings->{range} ".(0+$settings->{offset})) {
      # A claimed live refresh must still address the current calendar window.
      my @requested=Xplot::Range::bounds($range,$now);
      my @current=Xplot::Range::bounds($range,time);
      $frozen=0 if $requested[0]==$current[0] && $requested[1]==$current[1];
    }
    my $context={device=>[$name,$defs{$name}{'.SOURCE_CONFIG'}//$defs{$name}{SOURCE_CONFIG}],
      frozen=>$frozen,snapshot=>scalar Xplot_Snapshot($options->{latest})};
    my $req=Xplot_Request($name,$range,$now,$cfg,$options->{public},$context);
    if ($options->{padding} && %{$options->{padding}}) {
      $req->{layout}={%{$req->{layout}//{}},override_padding=>$options->{padding}};
    }
    my ($w,$h)=@{$options}{qw(width height)};
    if (defined($w) || defined($h)) {
      my ($ow,$oh)=@{$req->{canvas}}{qw(width height)};
      die "Invalid canvas dimensions\n" unless $ow>0 && $oh>0;
      $w //= int($ow*$h/$oh+.5); $h //= int($oh*$w/$ow+.5);
      die "Invalid output dimensions\n" if $w<1 || $h<1 || $w>4096 || $h>4096;
      @{$req->{canvas}}{qw(width height)}=($w,$h);
    }
    $req;
  };
  if ($@) {
    my $error = $@;
    Log3($name,2,"Xplot: $error");
    $error =~ s/\s+at\s+\S+\s+line\s+\d+.*//s;
    return { success => 0, error => { code => 'SOURCE_ERROR', message => $error } };
  }
  if ($web_link) {
    $request->{device_link}={href=>($FW_ME//'/fhem').'?detail='.Xplot_UrlEncode($name),title=>$name};
  }
  my $result=Xplot::Bridge::render($request);
  $result->{canvas_size}={map { $_ => $request->{canvas}{$_} } qw(width height)};
  $result->{navigation}=$settings;
  return $result;
}

#-----------------------------------------------
# Handle SVG and PNG get commands
sub Xplot_Get {
  my ($hash, @args) = @_;
  my ($name, $cmd) = @args;
  return 'Unknown argument, choose one of svg:noArg png' unless defined $cmd && ($cmd eq 'svg' || $cmd eq 'png');
  if ($cmd eq 'png') {
    return 'Usage: get <name> png [width]' if @args > 3;
    my $width=$args[2];
    return 'Invalid PNG width (positive integer required)' if defined($width) && $width !~ /\A[1-9][0-9]*\z/;
    my $result=eval {
      my $dir=File::Temp->newdir(CLEANUP=>1);
      my $file="$dir/plot.png";
      my $error=Xplot2Png($name,$file,$width);
      die "$error\n" if defined $error;
      open my $fh,'<:raw',$file or die "Cannot read PNG: $!";
      my $bytes=do { local $/; <$fh> };
      close $fh;
      die 'Invalid PNG output' unless defined($bytes) && substr($bytes,0,8) eq "\x89PNG\r\n\x1a\n";
      MIME::Base64::encode_base64($bytes,'');
    };
    return 'Xplot error: '.$@ if $@;
    return $result;
  }
  my ($range,$now);
  if (@args>2) {
    return 'Navigation disabled' unless ($hash->{SOURCE_TYPE}//'') eq 'config';
    ($range,$now)=@args[2..3];
    return 'Invalid navigation range' unless defined $range;
    $range =~ s/_/ /g;
    return 'Invalid navigation anchor' unless defined($now) && $now =~ /\A\d{1,12}\z/ && $now<=time;
  }
  my $result = Xplot_Render($name,$range,$now,1);
  return 'Xplot error: '.($result->{error}{message} // 'unknown error')
    unless $result->{success};
  return $result->{output}{content};
}

#-----------------------------------------------
# Create the deferred web plot placeholder
sub Xplot_FW_detail {
  my ($webname, $name, $room, $pageHash) = @_;
  # Upgrade an already defined device after a module reload.
  my $hash=$defs{$name};
  if (($hash->{SOURCE_TYPE}//'') eq 'config' && !defined $hash->{'.SOURCE_CONFIG'}) {
    my $config=$hash->{SOURCE_CONFIG};
    if (defined($config) && $config =~ /\A[A-Za-z0-9_.-]+\z/) {
      $hash->{'.SOURCE_CONFIG'}=$config;
      $hash->{SOURCE_CONFIG}=Xplot_ConfigLink($config);
    }
  }
  my $base=Xplot::SVG::esc($FW_ME//'/fhem');
  my $script=join '',map {'<script type="module" src="'.$base.'/xplot/'.$_.'?v=31"></script>'} qw(xplot.js navigation.js);
  return $script.'<div class="xplot" data-xplot-device="'.Xplot::SVG::esc($name).
    '" data-xplot-base="'.$base.'" style="max-width:100%;min-height:40px" aria-busy="true">Loading plot...</div>';
}

#-----------------------------------------------
# Handle the HTTP rendering request
sub Xplot_showLog {
  my ($arg)=@_;
  my $name=$FW_webArgs{dev}//'';
  my $result=eval {
    die "Unknown Xplot device\n" unless $defs{$name} && ($defs{$name}{TYPE}//'') eq 'Xplot';
    die "Not authorized\n" if $FW_chash && (!Authorized($FW_chash,'cmd','get') || !Authorized($FW_chash,'devicename',$name));
    my ($range,$now)=@FW_webArgs{qw(range now)};
    if (defined $range || defined $now) {
      die "Invalid navigation parameters\n" unless defined($range) && defined($now) && $now =~ /\A\d{1,12}\z/ && $now<=time;
      die "Navigation disabled\n" unless ($defs{$name}{SOURCE_TYPE}//'') eq 'config';
      $range =~ s/_/ /g;
      Xplot::Range::bounds($range,$now);
    }
    my %padding=map { $_=>$FW_webArgs{"padding_$_"} }
      grep {exists $FW_webArgs{"padding_$_"}} qw(left right top bottom);
    Xplot_Render($name,$range,$now,1,$FW_chash && $FW_chash->{isChild},{live=>$FW_webArgs{live},latest=>$FW_webArgs{latest},padding=>\%padding});
  };
  if ($@ || !$result) {
    my $error=$@ || 'Unknown render error';
    $error =~ s/\s+at\s+\S+\s+line\s+\d+.*//s;
    $result={success=>0,error=>{message=>$error}};
  }
  return ('application/json; charset=UTF-8',JSON::PP->new->ascii->encode($result));
}

# Public read-only HTTP API. Uses FHEMWEB plotfork.
sub Xplot_HTTP {
  my ($arg)=@_;
  my @response=eval {
    my %q=%FW_webArgs;
    my %allowed=map {$_=>1} qw(dev format live latest range offset now width height device_link fwcsrf padding_left padding_right padding_top padding_bottom);
    die "Unknown HTTP parameter\n" if grep {!$allowed{$_}} keys %q;
    my $name=$q{dev}//'';
    die "Unknown Xplot device\n" unless $defs{$name} && ($defs{$name}{TYPE}//'') eq 'Xplot';
    die "Not authorized\n" if $FW_chash && (!Authorized($FW_chash,'cmd','get') || !Authorized($FW_chash,'devicename',$name));
    my $format=$q{format}//'svg';
    die "Invalid format\n" unless $format =~ /\A(?:svg|png|json)\z/;
    for my $k (qw(width height)) { die "Invalid $k\n" if defined($q{$k}) && ($q{$k}!~/\A[1-9]\d{0,3}\z/ || $q{$k}>4096); }
    die "Invalid device_link\n" if defined($q{device_link}) && $q{device_link}!~/\A[01]\z/;
    my ($range,$now)=@q{qw(range now)};
    if (defined($range) || defined($now) || defined($q{offset})) {
      die "Range required for navigation\n" unless defined($range);
      die "Invalid range\n" unless $range =~ /\A(?:hour|day|week|month|year|[1-9]\d{0,3} (?:hours|days|months|years))\z/;
      my $offset=$q{offset}//0;
      die "Invalid offset\n" unless $offset =~ /\A[+-]?\d{1,4}\z/;
      $now//=time; die "Invalid navigation anchor\n" unless $now =~ /\A\d{1,12}\z/ && $now<=time;
      $range.=" $offset"; Xplot::Range::bounds($range,$now);
    }
    my %padding=map { $_=>$q{"padding_$_"} } grep {exists $q{"padding_$_"}} qw(left right top bottom);
    my $r=Xplot_Render($name,$range,$now,$q{device_link}//0,$FW_chash && $FW_chash->{isChild},{public=>1,live=>$q{live},latest=>$q{latest},padding=>\%padding,width=>$q{width},height=>$q{height}});
    die (($r->{error}{message}//'Render failed')."\n") unless $r->{success};
    return ('application/json; charset=UTF-8',JSON::PP->new->ascii->encode($r)) if $format eq 'json';
    my $svg=$r->{output}{content};
    return ('image/svg+xml',utf8::is_utf8($svg)?encode_utf8($svg):$svg) if $format eq 'svg';
    my $dir=File::Temp->newdir(CLEANUP=>1); my $file="$dir/plot.png";
    Xplot::PNG::convert($svg,$file);
    open my $fh,'<:raw',$file or die "Cannot read PNG: $!";
    my $bytes=do {local $/; <$fh>}; close $fh;
    return ('image/png',$bytes);
  };
  return @response unless $@;
  my $error=$@||'Render failed'; $error =~ s/\s+at\s+\S+\s+line\s+\d+.*//s;
  return ('application/json; charset=UTF-8',JSON::PP->new->ascii->encode({success=>0,error=>{message=>$error}}));
}

#-----------------------------------------------
# Export a plot to a PNG file
sub Xplot2Png {
  my ($name,$filename,$width)=@_;
  # Preserve the existing optional export options hash.
  my $options = ref($width) eq 'HASH' ? $width : {width=>$width};
  my $ok=eval {
    my $request=Xplot_Request($name,$options->{range},$options->{now});
    $request->{canvas}{background}=Xplot::Theme::resolve('export',$options->{background},{}) if defined $options->{background};
    my $result=Xplot::Bridge::render($request);
    die $result->{error}{message} unless $result->{success};
    Xplot::PNG::convert($result->{output}{content},$filename,$options->{width});
    1;
  };
  unless ($ok) { my $e=$@; Log3($name,2,"Xplot2Png: $e"); return "Xplot2Png: $e" }
  return undef;
}
1;

=pod

=over

=item helper

=item summary Configurable SVG plots with YAML templates and PNG export

=item summary_DE Konfigurierbare SVG-Plots mit YAML-Vorlagen und PNG-Export

=back

=begin html

<a name="Xplot"></a>
<h3>Xplot</h3>
<ul>
<p>Xplot renders plots from YAML configuration files using FileLog, DbLog and constant or array data sources. Web plots require JavaScript. The FHEMWEB attribute <code>plotfork</code> controls forked rendering; DbLog supports forked rendering.</p>
<a name="Xplotdefine"></a>
<h4>Define</h4>
<ul>
<li><code>define &lt;name&gt; Xplot &lt;config&gt;</code>: use a configuration in <code>www/xplot</code>, without the .xplot suffix.</li>
<li><code>define &lt;name&gt; Xplot</code>: create or use a minimal configuration named after the device.</li>
<li><code>define &lt;name&gt; Xplot FileLog &lt;device&gt;</code>: generate a new configuration from FileLog_analyzeData (requires the optional FileLog extension).</li>
<li><code>define &lt;name&gt; Xplot &lt;device&gt; &lt;reading&gt;</code>: legacy direct reading plot.</li>
</ul>
<p>The SOURCE_CONFIG internal links to the configuration editor. Include the Xplot files in FHEMWEB's editFileList.</p>
<a name="Xplotset"></a>
<h4>Set</h4>
<p>No module-specific set commands.</p>
<a name="Xplotget"></a>
<h4>Get</h4>
<ul>
<li><a name="Xplot-get-svg"></a><code>get &lt;name&gt; svg</code>: return SVG markup. Configuration-based plots also accept a range (spaces replaced by underscores) and an epoch anchor.</li>
<li><a name="Xplot-get-png"></a><code>get &lt;name&gt; png [width]</code>: return Base64-encoded PNG data. Optional width is a positive integer in pixels; height scales proportionally. Requires XML::LibXML and Image::LibRSVG. Decode the returned text to obtain the PNG file.</li>
</ul>
<a name="Xplotattr"></a>
<h4>Attributes</h4>
<ul>
<li><a name="Xplot-attr-plotReplace"></a><code>plotReplace</code>: whitespace-separated name="string" or name={Perl expression} pairs for $fhem{name} template substitutions. Perl expressions run with FHEM privileges; use trusted, read-only expressions.</li>
</ul>
<h4>Perl interface</h4>
<p><code>Xplot2Png($name,$filename[, $width])</code> writes a PNG file synchronously and returns undef on success or an error string. The optional third argument may also be a hash reference with width, background, range and now.</p>
</ul>

=end html

=begin html_DE

<a name="Xplot"></a>
<h3>Xplot</h3>
<ul>
<li><a href="https://wiki.fhem.de/wiki/Kategorie:Xplot">Deutsche Dokumentation im Wiki</a></li>
<ul>
<p>Xplot erzeugt grafische Darstellungen aus YAML-Konfigurationsdateien unter Verwendung von FileLog, DbLog und konstanten Array-Datenquellen. Die Anzeige erfordert JavaScript. 
Das FHEMWEB-Attribut <code>plotfork</code> steuert das Rendering über Kindprozesse.</p>
<a name="Xplotdefine"></a>
<h4>Define</h4>
<ul>
<li><code>define &lt;name&gt; Xplot &lt;config&gt;</code>: Verwende eine Konfigurationsdatei aus <code>www/xplot</code>. Angabe ohne die .xplot Endung.</li>
<li><code>define &lt;name&gt; Xplot</code>: erzeuge oder benutze eine minimale Xplot-Konfigurationsdatei, benannt nach dem Device</li>
<li><code>define &lt;name&gt; Xplot FileLog &lt;device&gt;</code>: erzeuge eine Konfigurationsdatei aus dem Aufruf von FileLog_analyzeData 
(Stand 11.12.2026: erfordert die optionale FileLog-Erweiterung, siehe https://wiki.fhem.de/wiki/Erste_Schritte_mit_Xplot#Erweiterung_von_FileLog ).</li>
</ul>
<p>Das Internal SOURCE_CONFIG verlinkt auf den Editor. Dazu müssen die Xplot-Dateien in editFileList aufgenommen werden, 
siehe https://wiki.fhem.de/wiki/Konfigurationsdateien_f%C3%BCr_Xplot#Bearbeiten_der_Konfigurationsdateien </p>
<a name="Xplotset"></a>
<h4>Set</h4>
<p>Keine set-Kommandos</p>
<a name="Xplotget"></a>
<h4>Get</h4>
<ul>
<li><a name="Xplot-get-svg"></a><code>get &lt;name&gt; svg</code>: liefere SVG zurück. Kofigurationsbasierte Plots können mit den Parametern rang (spaces ersetzt durch Unterstriche) und einen Epochen-Anker.</li>
<li><a name="Xplot-get-png"></a><code>get &lt;name&gt; png [width]</code>: liefere eine Base64-codierte PNG-Datei. Der optionale Parameter width ist eine positive Ganzzahl, die Höhe skaliert entsprechend.
Erfordert XML::LibXML und Image::LibRSVG. Der zurückgelieferte Text muss noch decodiert werden.</li>
</ul>
<a name="Xplotattr"></a>
<h4>Attribute</h4>
<ul>
<li><a name="Xplot-attr-plotReplace"></a><code>plotReplace</code>: Leerzeichen-separierte Liste mit name="string" oderr name={Perl expression} Paaren, diese werden 
in der Konfigurationsdatei als for $fhem{name} ersetzt. Perl-Ausdrücke laufen mit FHEM-Rechten; bitt enur vertrauenswürdigen Code verwenden.</li>
</ul>
<h4>Perl interface</h4>
<p><code>Xplot2Png($name,$filename[, $width])</code> erzeugt eine PNG-Datei (synchron) und liefert bei Erfolg undef zurück, oder einen Fehlerstring. DAs optionale dritte Argument
kann eine Hash-Referenz mit width, background, range und now sein.</p>
</ul>

=end html_DE

=cut

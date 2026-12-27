########################################################################################
#
# Config.pm
#
# FHEM module for Xplot
#
# Prof. Dr. Peter A. Henning and ChatGPT
#
# $Id: Config.pm 2026-11-22 pahenning $
#
########################################################################################

package Xplot::Config;
use strict;
use warnings;
use POSIX qw(strftime);
use Time::Local qw(timelocal);
use Xplot::Navigation ();
use Xplot::Range ();
use Xplot::Theme ();
use YAML::Tiny ();
use Encode qw(decode encode FB_CROAK);
use Storable qw(dclone);
use Xplot::Source::FileLog ();
use Xplot::Source::DbLog ();
use Fcntl qw(O_WRONLY O_CREAT O_EXCL);
use Xplot::Source::Constant ();
use Xplot::Variables ();
use Xplot::Axis qw(is_num);
use Xplot::Expression qw(compile_expression evaluate_expression);
use Text::ParseWords ();

our $DIRECTORY = '/opt/fhem/www/xplot';

#-----------------------------------------------
# Load a YAML template
use Cwd qw(abs_path);
use File::Basename qw(dirname basename);

sub _expand {
  my ($file,$content,$root,@chain)=@_;
  return $content if index($content,'$include{')<0;
  my @lines=split /\r\n?|\n/,$content,-1;
  for my $i (0..$#lines) {
    next unless $lines[$i] =~ /\A( *)\$include\{([^{}]*)\} *\z/;
    my ($indent,$name)=($1,$2);
    my $where=join(' -> ',@chain,"$file line ".($i+1),$name);
    die "Invalid include path: $where\n" unless $name =~ m{\A[A-Za-z0-9_.-]+(?:/[A-Za-z0-9_.-]+)*\z};
    $name.='.xplot' unless basename($name) =~ /\.[^.]+\z/;
    my $path=abs_path(dirname($file)."/$name");
    die "Include not found: $where\n" unless defined $path;
    die "Include outside configuration directory: $where\n" unless index($path,"$root/")==0;
    die "Include cycle: $where\n" if grep {$_ eq $path} (@chain,$file);
    die "Include not found: $where\n" unless -f $path;
    open my $fh,'<:raw',$path or die "Cannot open include: $where: $!\n";
    local $/;
    my $raw=<$fh>;
    close $fh;
    my $part=eval {decode('UTF-8',$raw,FB_CROAK)};
    die "Invalid UTF-8 in include: $where\n" if $@;
    $part =~ s/^\x{feff}//;
    $part=_expand($path,$part,$root,@chain,$file);
    $part =~ s/(?:\r\n?|\n)\z//;
    $part =~ s/^/$indent/mg;
    $lines[$i]=$part;
  }
  return join("\n",@lines);
}

sub load_template {
  my ($name) = @_;
  die 'Invalid configuration name' unless defined $name && $name =~ /\A[A-Za-z0-9_.-]+\z/;
  my $file = "$DIRECTORY/$name.xplot";
  die "Configuration not found: $file" unless -f $file;
  open my $fh, '<:raw', $file
    or die "Cannot open $file: $!";
  local $/;
  my $content = <$fh>;
  close $fh;
  eval { $content = decode('UTF-8', $content, FB_CROAK); 1 }
    or die "Invalid YAML in $file (location unknown): invalid UTF-8\n";
  $content=_expand(abs_path($file),$content,abs_path($DIRECTORY)) if index($content,'$include{')>=0;
  my @lines=split /\r\n?|\n/,$content;
  for my $i (0..$#lines) {
    next unless $lines[$i] =~ /\A(?:\x{feff})? *(?:- +)*([^\S \r\n])/;
    my $char=$1 eq "\t" ? 'tab' : sprintf('U+%04X',ord($1));
    die "Invalid YAML in $file line ".($i+1).": $char in indentation\n";
  }
  # YAML::Tiny rejects inline mappings. Expand just the numeric axis range
  # shorthand, leaving other YAML (including scalar content) untouched.
  if ($content =~ /^ +range: *\{/m) {
    my ($axes,$axis_indent,$field_indent);
    for my $line (@lines) {
      if ($line =~ /^\S/ && $line !~ /^#/) {
        $axes=($line =~ /^axes: *(?:#.*)?$/);
        undef $axis_indent;
      }
      next unless $axes && $line =~ /^( +)[^ #]/;
      $axis_indent //= length($1);
      if (length($1)==$axis_indent) { undef $field_indent; next }
      $field_indent //= length($1);
      next unless $line =~ /^( +)range: *\{([^{}]+)\} *(?:#.*)?$/ && length($1)==$field_indent;
      my ($indent,$fields)=($1,$2);
      my @entries=split /,/,$fields,-1;
      next if grep {!/^\s*(?:min|max|offset)\s*:\s*[-+.0-9eE]+\s*$/} @entries;
      for (@entries) {s/^\s+|\s+$//g; s/\s*:\s*/: /;}
      $line=$indent.'range:'.join('',map {"\n$indent  $_"} @entries);
    }
    $content=join("\n",@lines)."\n";
  }
  my $yaml = eval {
    local $SIG{__WARN__} = sub { die $_[0] };
    YAML::Tiny->read_string($content);
  };
  unless ($yaml) {
    my $error=$@ || $YAML::Tiny::errstr || 'unknown error';
    $error =~ s/\s+at (?!line\b)[^'\n]+? line \d+\.?\s*\z//;
    $error =~ s/\s+\z//;
    my $where='location unknown';
    my $detail=$error;
    $detail =~ s/'[^']*'//g;
    if ($detail =~ /\bline\s+(\d+)\b/i && $1>0 && $1<=@lines) {
      $where="line $1";
    } elsif ($error =~ /(?:line|plain scalar:)\s*'(.+)'/i) {
      my $fragment=$1;
      my @matches=map {$_+1} grep {index($lines[$_],$fragment)>=0} 0..$#lines;
      if ($error =~ /duplicate key '([^']+)'/i) {
        my $key=$1;
        @matches=map {$_+1} grep {$lines[$_] =~ /^\s*(?:-\s+)?['"]?\Q$key\E['"]?\s*:/} 0..$#lines;
      }
      $where='line '.$matches[0] if @matches==1;
      $where='possible lines '.join(', ',@matches) if @matches>1;
    }
    die "Invalid YAML in $file ($where): $error\n";
  }
  die "Invalid YAML in $file (location unknown): Exactly one YAML document is required\n" unless @$yaml == 1;
  my $cfg = $yaml->[0];
  die "Invalid YAML in $file (location unknown): Configuration must be a mapping\n" unless ref($cfg) eq 'HASH';
  my %allowed = map { $_ => 1 } qw(api_version canvas sources axes coordinates
    viewports objects styles grid layout legend interaction navigation);
  for my $key (sort keys %$cfg) {
    next if $allowed{$key};
    my @lines=split /\n/, $content;
    my ($line,$indent);
    for my $i (0..$#lines) {
      next unless $lines[$i] =~ /^( *)['"]?\Q$key\E['"]?\s*:/;
      next if defined($indent) && length($1)>=$indent;
      ($line,$indent)=($i,length($1));
    }
    my $where=defined($line) ? ' line '.($line+1) : '';
    die "Unknown YAML top-level key '$key' in $file$where\n";
  }
  if (exists $cfg->{interaction}) {
    my $i=$cfg->{interaction}; die 'Invalid interaction' unless ref($i) eq 'HASH';
    for my $k (keys %$i) {
      die "Unknown interaction key $k" unless $k =~ /\A(?:tooltip|legend|cursor|cursor_group)\z/;
      if ($k eq 'cursor_group') {die 'Invalid cursor_group' unless defined($i->{$k}) && !ref($i->{$k}) && $i->{$k} =~ /\A[\w.-]+\z/; next;}
      die "Invalid interaction $k" unless defined($i->{$k}) && !ref($i->{$k}) && $i->{$k} =~ /\A(?:true|false|0|1)\z/i;
      $i->{$k}=($i->{$k} =~ /\A(?:true|1)\z/i)?1:0;
    }
  }
  return $cfg;
}

#-----------------------------------------------
# Replace template values recursively
sub _replace_value {
  my ($value,$params)=@_;
  if (ref($value) eq 'HASH') { return { map { $_ => _replace_value($value->{$_},$params) } keys %$value }; }
  if (ref($value) eq 'ARRAY') { return [ map { _replace_value($_,$params) } @$value ]; }
  return $value if !defined($value) || ref($value);
  return _parameter($params,$1) if $value =~ /\A\$fhem\{([^}]*)\}\z/;
  $value =~ s/\$fhem\{([^}]*)\}/_parameter($params,$1)/ge;
  return $value;
}
#-----------------------------------------------
# Resolve a template parameter
sub _parameter {
  my ($params,$key)=@_;
  die "Missing Xplot parameter '$key'" unless exists $params->{$key};
  die "Invalid Xplot parameter '$key'" unless defined($params->{$key}) && !ref($params->{$key});
  return $params->{$key};
}
#-----------------------------------------------
# Load and normalize a configuration
sub load {
  my ($name,$params)=@_;
  my $cfg=_replace_value(load_template($name),$params//{});
  return normalize_numeric(validate($cfg));
}
#-----------------------------------------------
# Validate configuration structure
sub validate {
  my ($cfg)=@_;
  die 'Unsupported configuration API version' unless ($cfg->{api_version}//'') eq '1';
  die "Missing or invalid objects" unless ref($cfg->{objects}) eq "ARRAY";
  my $radial = !grep { !(($_->{type}//'') =~ /^(?:spiderweb|image|video|cylinder|pie|ring)$/ || (($_->{type}//'') =~ /^(?:point(?::.*)?|text)$/ && (($_->{coordinates}//'relative') eq 'relative'))) } @{$cfg->{objects}};
  $cfg->{axes}//={} if $radial; $cfg->{coordinates}//={} if $radial;
  $cfg->{sources}//={};
  for my $key (qw(canvas sources axes coordinates)) {
    die "Missing or invalid $key" unless ref($cfg->{$key}) eq 'HASH';
  }
  die 'Invalid viewports' if exists($cfg->{viewports}) && ref($cfg->{viewports}) ne 'HASH';
  $cfg->{viewports} //= { main => { layout => 'auto' } };
  die 'Missing or invalid objects' unless ref($cfg->{objects}) eq 'ARRAY';

  return $cfg;
}

# YAML::Tiny intentionally treats flow sequences as strings. Normalize the
# limited scalar flow sequences needed for inline numeric array datasets.
#-----------------------------------------------
# Parse a flow-style list
sub parse_flow {
 my ($v,$where)=@_; return [map {parse_flow($_,$where)} @$v] if ref($v) eq 'ARRAY';
 return $v if ref($v) || !defined($v) || $v !~ /\A\s*\[(.*)\]\s*\z/s;
 my $body=$1; return [] unless $body =~ /\S/;
 my (@out,$part,$depth,$quote); $part='';$depth=0;$quote='';
 for my $ch (split //,$body) {
  if($quote){$part.=$ch;$quote='' if $ch eq $quote;next;}
  if($ch eq '"' || $ch eq "'"){$quote=$ch; $part.=$ch;next;}
  $depth++ if $ch eq '['; $depth-- if $ch eq ']';
  die "Invalid list at $where" if $depth<0;
  if($ch eq ',' && !$depth){push @out,$part;$part='';}else{$part.=$ch;}
 }
 die "Invalid list at $where" if $depth || $quote; push @out,$part;
 return [map {s/\A\s+|\s+\z//g; die "Empty list entry at $where" unless length; /\A(['"])(.*)\1\z/s ? $2 : parse_flow($_,$where)} @out];
}
sub _flow_list {
  my ($value,$where) = @_;
  my $list=parse_flow($value,$where);
  die "Invalid $where" unless ref($list) eq 'ARRAY';
  return $list;
}

# Evaluate only schema-defined numeric fields, never arbitrary text.
#-----------------------------------------------
# Evaluate a static numeric expression
sub _numeric {
  my ($v,$where,$optional)=@_;
  return $v unless defined $v;
  return 0+$v if is_num($v);
  return $v if $optional && !ref($v) && ($v =~ /\A(?:auto|interval)\z/ || $v =~ /\A\d{4}-\d\d-\d\d(?:[_ T]|\z)/);
  die "Invalid numeric expression at $where" if ref($v);
  my ($tree,$refs)=compile_expression($v,{});
  die "Dynamic expression not allowed at $where" if @$refs;
  my $n=evaluate_expression($tree,{},{});
  die "Invalid numeric result at $where" unless is_num($n);
  return $n;
}
#-----------------------------------------------
# Normalize selected numeric fields
sub _fields {
  my ($h,$where,$optional,@keys)=@_;
  my $defer=$where =~ /^(?:axes\.|object$|segment$|annotation$|style$|hline$|vline$)/;
  return unless ref($h) eq 'HASH';
  for my $k (@keys) { next if $defer && defined($h->{$k}) && !ref($h->{$k}) && $h->{$k}=~/\$/; $h->{$k}=_numeric($h->{$k},"$where.$k",$optional) if defined $h->{$k}; }
}
#-----------------------------------------------
# Normalize numeric configuration values
sub normalize_numeric {
  my ($c)=@_;
  for my $vp (values %{$c->{viewports}//{}}) { $vp->{show_axes}=parse_flow($vp->{show_axes},'show_axes') if exists $vp->{show_axes}; }
  for my $a (values %{$c->{axes}//{}}) { for my $k (qw(ticks subticks)) {$a->{$k}=parse_flow($a->{$k},$k) if exists $a->{$k};} }
  for my $o (@{$c->{objects}//[]}) { $o->{axis_labels}=parse_flow($o->{axis_labels},'axis_labels') if exists $o->{axis_labels}; my $g=$o->{style}{fill}; $g->{stops}=parse_flow($g->{stops},'gradient stops') if ref($g) eq 'HASH' && exists $g->{stops}; }
  _fields($c->{canvas},'canvas',0,qw(width height));
  for my $id (keys %{$c->{axes}//{}}) {
    my $a=$c->{axes}{$id}; next unless ref($a) eq 'HASH';
    _fields($a,"axes.$id",0,qw(padding offset));
    die "Dynamic time range would depend on data acquisition: $id" if ($a->{type}//'') eq 'time' && ref($a->{range}) eq 'HASH' && grep {defined($_) && !ref($_) && /\$/} @{$a->{range}}{qw(min max offset)};
    _fields($a->{range},"axes.$id.range",0,qw(min max offset));
    if (exists $a->{ticks}) {
      $a->{ticks}=[] if !ref($a->{ticks}) && $a->{ticks} eq '[]';
      die "Invalid ticks for $id" unless ref($a->{ticks}) eq 'ARRAY';
      for my $i (0..$#{$a->{ticks}}) {
        my $r=$a->{ticks}[$i];
        if (!ref($r) && $r =~ /\A\s*\[(.*)\]\s*\z/s) {
          my @v=Text::ParseWords::parse_line(',',0,$1);
          s/\A\s+|\s+\z//g for @v;
          $r=\@v;
        }
        $r=[$r,$r] if !ref($r) && is_num($r);
        die "Invalid tick pair for $id" unless ref($r) eq 'ARRAY' && @$r==2 && defined($r->[1]) && !ref($r->[1]);
        $r->[0]=_numeric($r->[0],"axes.$id.ticks",0);
        $a->{ticks}[$i]=$r;
      }
    }
  }
  for my $id (keys %{$c->{sources}//{}}) {
    my $a=$c->{sources}{$id}; next unless ref($a) eq 'HASH';
    if (($a->{type}//'') eq 'consty') { _fields($a,$id,0,'value'); _fields($a,$id,1,qw(from to)); }
    if (($a->{type}//'') eq 'constx') { _fields($a,$id,0,qw(y y2)); _fields($a,$id,1,qw(x time)); }
    _fields($a->{spec},$id,0,'column');
    if (($a->{type}//'') eq 'array' && ref($a->{rows}) eq 'ARRAY') {
      my $cols=_flow_list($a->{columns},$id); my ($yi)=grep {$cols->[$_] eq 'y'} 0..$#$cols;
      $a->{rows}=[map {my $r=_flow_list($_,$id); [map { $a->{map} && defined($yi) && $_==$yi ? $r->[$_] : _numeric($r->[$_],$id,0) } 0..$#$r]} @{$a->{rows}}];
    }
  }
  for my $o (@{$c->{objects}//[]}) {
    next unless ref($o) eq 'HASH';
    _fields($o,'object',0,qw(baseline axes radius min intervals));
    _fields($o,'object',0,'size') unless ($o->{type}//'') =~ /^(image|video|cylinder|pie|ring)$/; # dimensions mode
    _fields($o,'object',1,qw(width bar_width x1 x2 y1 y2 fill_from fill_to));
    _fields($o->{style},'style',0,qw(width fill_opacity font_size opacity));
    _fields($o->{order},'order',0,qw(draw legend));
    _fields($o,'annotation',1,qw(x y n)) if ($o->{type}//'') =~ /^(?:point(?::.*)?|text)$/;
    if (($o->{type}//'') =~ /^(image|video|cylinder|pie|ring)$/) { _fields($o,'object',0,qw(x y width height z zmax inner_radius outer_radius start_angle sweep_angle refresh title_gap)); for my $p (@{$o->{segments}//[]}) { _fields($p,'segment',0,'z'); for my $g ($p->{fill},$p->{style}{fill}) { $g->{stops}=parse_flow($g->{stops},'gradient stops') if ref($g) eq 'HASH' && exists $g->{stops}; } } }
    _fields($o,'annotation',0,'rotate');
    _fields($o,'hline',0,qw(y from to)) if ($o->{type}//'') eq 'hline';
    _fields($o,'vline',0,qw(x from to)) if ($o->{type}//'') eq 'vline';
  }
  _fields($c->{legend},'legend',0,qw(reserve shiftx shifty));
  _fields($c->{layout},'layout',0,qw(viewport_gap legend_shiftx legend_shifty)) if ref($c->{layout}) eq 'HASH';
  if (ref($c->{layout}) eq 'HASH') {
    _fields($c->{layout}{axis_spacing},'axis_spacing',0,qw(tick_labels titles));
    _fields($c->{layout}{margins},'margins',0,qw(left right top bottom));
  }
  _fields($_,'viewport',0,qw(row column)) for values %{$c->{viewports}//{}};
  return $c;
}

#-----------------------------------------------
# Create a minimal configuration file
sub write_config {
  my ($name,$cfg)=@_;
  die 'Invalid configuration name' unless defined($name) && $name =~ /\A[A-Za-z0-9_.-]+\z/;
  normalize_numeric(validate(dclone($cfg)));
  my $yaml=YAML::Tiny->new($cfg)->write_string;
  die 'Cannot serialize configuration' unless defined $yaml;
  my $bytes=encode('UTF-8',$yaml,FB_CROAK);
  my $file="$DIRECTORY/$name.xplot";
  sysopen(my $fh,$file,O_WRONLY|O_CREAT|O_EXCL,0644) or die "Cannot create $file: $!";
  binmode($fh,':raw');
  my $ok=print $fh $bytes;
  my $closed=close $fh;
  unless ($ok && $closed) { unlink $file; die "Cannot write $file" }
  return $name;
}
sub create_minimal {
  my ($name)=@_;
  die 'Invalid configuration name' unless defined($name) && $name =~ /\A[A-Za-z0-9_.-]+\z/;
  return $name if -f "$DIRECTORY/$name.xplot";
  return write_config($name,{api_version=>1,canvas=>{title=>''},
    sources=>{demo=>{type=>'array',columns=>['x','y'],rows=>[[0,0],[1,1]]}},
    axes=>{x=>{type=>'linear'},y=>{type=>'linear'}},coordinates=>{main=>{x_axis=>'x',y_axis=>'y'}},
    objects=>[{type=>'line',dataset=>'demo'}]});
}
#-----------------------------------------------
# Build a request from a configuration name
sub request {
  my ($name, $now, $override, $params) = @_;
  return request_config(load($name,$params),$now,$override);
}
#-----------------------------------------------
# Build a request from a loaded configuration
sub request_config {
  my ($cfg,$now,$override,$scoped,$context)=@_;
  $context //= {frozen=>defined $override};
  my ($original,$device)=($cfg,$context->{device});
  $context={%$context,identity=>sub {
    require Digest::SHA;
    require JSON::PP;
    return Digest::SHA::sha256_hex(JSON::PP->new->canonical->utf8->encode([$device,$original]));
  }};
  $cfg=dclone($cfg);
  $now = time unless defined $now;
  if (defined $override) {
    Xplot::Range::bounds($override,$now);
    my $settings=$scoped ? Xplot::Navigation::settings($cfg) : undef;
    my $initial=$settings ? $settings->{range}.($settings->{offset} ? ' '.$settings->{offset} : '') : undef;
    for my $a (values %{$cfg->{axes}}) { $a->{range}=$override if ($a->{type}//'') eq 'time' && !ref($a->{range}) && (!defined($initial) || (($a->{range}//'') eq $initial || ($a->{range}//'') eq "$initial 0")) }
    for my $s (values %{$cfg->{sources}}) { $s->{range}=$override if ($s->{type}//'') =~ /^(filelog|dblog)$/ && (!defined($initial) || (($s->{range}//'last_24h') eq $initial || ($s->{range}//'last_24h') eq "$initial 0")) }
  }
  my (%datasets, %ranges, %filelog_groups);
  for my $a (values %{$cfg->{axes}}) {
    next unless ref($a) eq 'HASH' && ($a->{type}//'linear') =~ /^(linear|log)$/;
    $a->{range}=Xplot::Axis::range_spec($a->{range}) if defined $a->{range};
  }
  # Resolve the configured time ranges first. Constant sources use these
  # boundaries unless explicit from/to values are supplied.
  for my $axis (keys %{$cfg->{axes}}) {
    my $a = $cfg->{axes}{$axis};
    next unless ref($a) eq 'HASH' && ($a->{type}//'') eq 'time';
    next unless defined($a->{range}) && !ref($a->{range});
    my ($start,$end) = Xplot::Range::bounds($a->{range},$now);
    $ranges{$a->{range}} = {min=>$start,max=>$end};
  }
  for my $id (sort keys %{$cfg->{sources}}) {
    my $src = $cfg->{sources}{$id};
    die "Invalid source $id" unless ref($src) eq 'HASH';
    my $type = $src->{type}//'';
    my $map=$src->{map};
    die "Invalid map for $id" if defined($map) && (ref($map) ne 'HASH' || grep {!is_num($_)} values %$map);
    if ($type eq 'array') {
      my $columns=_flow_list($src->{columns},"array $id columns");
      die "Array $id needs at least two columns" unless @$columns>=2;
      my %unique;
      for my $col (@$columns) {
        die "Invalid or duplicate column in array $id" if ref($col) || $col !~ /\A[A-Za-z_][A-Za-z0-9_]*\z/ || $unique{$col}++;
      }
      die "Array $id rows must be a list" unless ref($src->{rows}) eq 'ARRAY';
      my @rows;
      for my $row (@{$src->{rows}}) {
        my $values=_flow_list($row,"array $id row");
        die "Array $id row has wrong number of columns" unless @$values==@$columns;
        if ($map) {my ($yi)=grep {$columns->[$_] eq 'y'} 0..$#$columns; die "Missing y column for map" unless defined $yi; $values->[$yi]=exists($map->{$values->[$yi]})?$map->{$values->[$yi]}:undef;}
        die "Array $id row contains non-numeric value" if grep { !is_num($_) && !($map && !defined($_)) } @$values;
        push @rows, [map { defined($_)?0+$_:undef } @$values];
      }
      $datasets{$id}={columns=>[ @$columns ],rows=>\@rows};
      next;
    }
    if ($type eq 'constx' || $type eq 'consty') {
      # A constant source is attached to a coordinate system through its
      # object(s), so its X axis can be determined unambiguously.
      my @users = grep { ($_->{dataset}//'') eq $id } @{$cfg->{objects}};
      die "Constant source $id is not referenced by an object" unless @users;
      my $axis_name;
      for my $obj (@users) {
        my $cn = $obj->{coordinates}//'main';
        my $co = $cfg->{coordinates}{$cn};
        die "Unknown coordinates $cn for constant $id" unless ref($co) eq 'HASH';
        my $ax = $co->{x_axis}//'x';
        die "Constant source $id uses multiple X axes" if defined($axis_name) && $axis_name ne $ax;
        $axis_name=$ax;
      }
      my $ax = $cfg->{axes}{$axis_name};
      die "Unknown X axis $axis_name for constant $id" unless ref($ax) eq 'HASH';
      my $r = $ax->{range};
      my ($start,$end);
      if (ref($r) eq 'HASH') {
        die "Dynamic axis range for constant $id would create a data acquisition dependency" if grep {defined($_) && !ref($_) && /\$/} @{$r}{qw(min max offset)};
        ($start,$end)=@{$r}{qw(min max)};
        if (($ax->{type}//'linear') eq 'linear' && defined($start) && defined($end)) {
          ($start,$end)=@{Xplot::Axis::range($ax,[])};
        }
      }
      elsif (defined $r && exists $ranges{$r}) { ($start,$end)=@{$ranges{$r}}{qw(min max)} }
      elsif (($ax->{type}//'') eq 'time') { die "Constant $id needs an X-axis time range" }
      $datasets{$id}=Xplot::Source::Constant::get_data($type,$src,$start,$end);
      next;
    }
    die "Unsupported source type for $id: $type" unless $type eq 'filelog' || $type eq 'dblog';
    my $range = $src->{range}//'last_24h';
    my ($start, $end) = Xplot::Range::bounds($range, $now);
    my $hold=($src->{hold}//0) =~ /^(?:1|true)$/i;
    my $query_start=$hold?0:$start;
    my $from = strftime('%Y-%m-%d_%H:%M:%S', localtime($query_start));
    my $to   = strftime('%Y-%m-%d_%H:%M:%S', localtime($end));
    if ($type eq 'dblog') {
      $datasets{$id}=Xplot::Source::DbLog::get_data($src->{device},$src->{source},$src->{reading},$from,$to,$map);
      $ranges{$range}={min=>$start,max=>$end};
      next;
    }
    my $spec = $src->{spec};
    if (ref($spec) eq 'HASH') {
      die "Missing regex in source $id" unless defined($spec->{regex}) && !ref($spec->{regex}) && length($spec->{regex});
      die "Invalid column in source $id" unless defined($spec->{column}) && $spec->{column} =~ /\A[1-9]\d*\z/;
      my $regex = $spec->{regex};
      $regex = Xplot::Source::FileLog::escape_regex($regex);
      $spec = "$spec->{column}:$regex:".($hold || $map ? "" : "0").":";
    } elsif (ref($spec) || !defined($spec)) {
      die "Invalid specification in source $id";
    }
    ($from,$to)=Xplot::Source::FileLog::query_bounds($query_start,$end);
    my $device=$src->{device};
    die "Missing FileLog device in source $id" unless defined $device;
    if (Xplot::Source::FileLog::batch_safe($spec)) {
      push @{$filelog_groups{$device}{$from}{$to}}, [$id,$spec,$map];
    } else {
      $datasets{$id}=Xplot::Source::FileLog::get_data($device,$spec,$from,$to,$map);
    }
    $ranges{$range} = { min => $start, max => $end };
  }
  for my $device (sort keys %filelog_groups) {
    for my $from (sort keys %{$filelog_groups{$device}}) {
      for my $to (sort keys %{$filelog_groups{$device}{$from}}) {
        my $group=$filelog_groups{$device}{$from}{$to};
        my $data=Xplot::Source::FileLog::get_batch($device,[map { $_->[1] } @$group],$from,$to,[map {$_->[2]} @$group]);
        $datasets{$group->[$_][0]}=$data->[$_] for 0..$#$group;
      }
    }
  }
  for my $id (keys %datasets) {
    my $src=$cfg->{sources}{$id}; next unless ($src->{hold}//0) =~ /^(?:1|true)$/i;
    next unless ($src->{type}//'') =~ /^(?:filelog|dblog)$/;
    my ($start,$end)=Xplot::Range::bounds($src->{range}//'last_24h',$now); my $stop=$end<$now?$end:$now;
    my ($prior,@rows); for my $r (sort {$a->[0]<=>$b->[0]} @{$datasets{$id}{rows}}) {if ($r->[0]<$start) {$prior=$r} elsif ($r->[0]<=$stop) {push @rows,$r}}
    unshift @rows,[$start,$prior->[1]] if $prior && $stop>=$start && (!@rows || $rows[0][0]>$start);
    push @rows,[$stop,$rows[-1][1]] if @rows && $rows[-1][0]<$stop;
    $datasets{$id}{rows}=\@rows;
  }
  my %axes = %{$cfg->{axes}};
  for my $axis (keys %axes) {
    my $a = $axes{$axis};
    next unless ref($a) eq 'HASH' && ($a->{type}//'') eq 'time';
    my $r = $a->{range};
    next if !defined($r) || ref($r);
    my ($start, $end) = Xplot::Range::bounds($r, $now);
    $ranges{$r} = { min=>$start, max=>$end };
  }
  for my $axis (keys %axes) {
    my $a = $axes{$axis};
    die "Invalid axis $axis" unless ref($a) eq 'HASH';
    if (($a->{type}//'') eq 'time' && !ref($a->{range}) && defined $a->{range}) {
      die "Unknown time range for axis $axis" unless exists $ranges{$a->{range}};
      $axes{$axis} = {%$a, range => $ranges{$a->{range}}};
    }
  }
  my $request = Xplot::Theme::apply({
    interaction => $cfg->{interaction},
    api_version => 1,
    canvas => $cfg->{canvas},
    datasets => \%datasets,
    axes => \%axes,
    coordinates => $cfg->{coordinates},
    viewports => $cfg->{viewports},
    objects => $cfg->{objects},
    styles => $cfg->{styles},
    (exists $cfg->{grid} ? (grid => $cfg->{grid}) : ()),
    (exists $cfg->{legend} ? (legend => $cfg->{legend}) : ()),
    (exists $cfg->{layout} ? (layout => $cfg->{layout}) : ()),
  });
  Xplot::Variables::apply($request,$now,\%ranges,$context);
  return $request;
}
1;

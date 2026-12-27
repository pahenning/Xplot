# Xplot – Installation

Perl-Modul YAML::Tiny installieren (Debian/Ubuntu):

```sh
sudo apt install libyaml-tiny-perl
```

Archiv auspacken und Eigentümer der Xplot-Dateien setzen (FHEM-Dienstkonto üblicherweise `fhem`, Gruppe `dialout`):

```sh
cd /opt/fhem
sudo unzip -o /pfad/zur/xplot_v24.4.zip
sudo chown fhem:dialout FHEM/98_Xplot.pm
sudo chown -R fhem:dialout lib/Xplot www/xplot
```

Bei einem Update gegebenenfalls alte README_v*.md in lib/Xplot entfernen.
Anschließend FHEM neu starten, damit auch die Perl-Bibliotheken neu geladen werden.

20fixed: layout corrections and optional legend.background (RGB or theme color).

Version 22: optional theme plot_background; transparent default canvas and plot backgrounds; full rounded frame fill; improved Y title spacing; automatic minor ticks (axes.<name>.subticks: false disables); top-level grid: false or mapping x: true/false, y: auto/left/right/false, style: dotted (default) or existing dash styles.

Version 21: bars align/width/fill; steps align; removed ibars, fsteps, histeps. Right legend text uses SVG end anchoring. See Wiki changes for migration.

Migration: steps now defaults to center; use align: left for old steps,
right for old fsteps, center for old histeps. Use bars with width: interval,
align: right for interconnected bars; fill: false for outlines. Numeric width
is in X-axis units (seconds for time). From V30fixed6, interval bars use the nearest
spacing at both ends. Existing bar_width remains a fallback for width.

## Version 23

- Theme file: www/xplot/themes.yaml only. Back up customized themes before unpacking.
- Date labels omit leading zeros; first date includes year. Calendar-year axes use twelve German month abbreviations.
- `define NAME Xplot` creates NAME.xplot if absent.
- DbLog source: type: dblog, device: LogDB, source: Wetterstation, reading: temperature, range: day. Uses DbLog_Get; verify against installed FHEM.
- Optional navigation mapping: enabled: true, group: main, zoom_levels (YAML list). The first plot defines group settings. Browser fetches SVG and navigation metadata via the Xplot FHEMWEB extension; no page reload.
- PNG: `{ Xplot2Png("NAME", "/tmp/plot.png") }`; optional hash with background, range, now (epoch). Requires XML::LibXML and Image::LibRSVG.
- PNG and live FHEM integration require installation tests.

## Version 23fixed

- Range parser accepts spaced and compact plural ranges (6 hours, 3 days, 5 years). Navigation initialization errors are logged.
- Calendar-year X axes: twelve month labels, year on a separate left-aligned row. Calendar-month X axes: day numbers with a dot, month abbreviation and year on a separate left-aligned row. Layout reserves space for the extra row. Top axes place the extra row outward.
- FHEM plots have a clickable upper-left frame corner (15 SVG units), independent of navigation and frame shape. The link opens the Xplot device details, including after navigation refresh. Standalone rendering and PNG export do not receive the link. Multi-viewport plots have one link in the first panel.

## Version 24

Shared templates: `plotReplace` accepts whitespace-separated `name="string"`
or `name={Perl expression}` pairs. Example:

```
define TH.XP Xplot example_template
attr TH.XP plotReplace device="TH.EG" logdevice="TH.EG.FL" room={AttrVal("TH.EG","room","")}
```

`$fhem{name}` is replaced once in YAML scalar values (not mapping keys),
after parsing and before source loading. Quote placeholders in YAML. Each
render loads a fresh configuration; navigation metadata and dimensions reuse
that same configuration. PNG uses the same parameter evaluation. Standalone
callers may pass a hash reference as the fourth argument to Config::request
or second argument to Config::load. Missing/duplicate parameters, invalid
syntax, undefined or reference results are errors. Empty strings and zero
are allowed. Names cannot contain whitespace, `=` or `}`. In literal strings,
`\"` and `\\` are decoded. Perl expressions execute in package main with
FHEM process privileges: only trusted administrators may edit plotReplace;
there is no expression sandbox or separate FHEM authorization check here.
Run tests from the installation root with `perl -Ilib lib/Xplot/tests/test_v24.pl`.

### Version 24.1

- Static arithmetic (`+`, `-`, `*`, `/`, parentheses) in numeric YAML fields after `$fhem{...}` substitution; compact range strings retain their existing syntax. Text and dataset expressions are unchanged.
- Duplicate YAML mapping keys are rejected, including duplicate top-level sections.
- Calendar day plots have a second date row; `date_label: false` disables the additional row on time axes.
- Numeric axes accept `ticks`, a list of `[position, label]` pairs. Positions support static arithmetic. Manual ticks replace automatic major and minor ticks; out-of-range ticks are omitted, and the grid follows major ticks. `ticks: []` disables ticks.
- Run regression tests from the installation root with `PERL5LIB="$PWD/lib" prove lib/Xplot/tests/test_*.pl` (bridge and FileLog adapter scripts are standalone demos, not TAP tests).

### Version 24.2

- `Xplot2Png(name, filename, width)` accepts an optional positive integer pixel width. The original SVG viewBox and layout are preserved; the raster height is rounded proportionally. The existing options hash remains supported, including `width`, `background`, `range`, `now`. Export remains synchronous.
- `plotWidth` and `plotHeight` are removed. Delete old attributes before upgrading; in YAML templates use canvas width/height with `$fhem{...}` and `plotReplace`. Legacy direct FileLog/reading definitions use fixed defaults (900×350 / 800×400); switch to YAML for configurable dimensions.
- Failed plots display a linked device name. Navigation errors also identify the failing device when a response is received.
- `SOURCE_CONFIG` displays a link to FHEMWEB's configuration editor. The raw name is kept in `.SOURCE_CONFIG`; the browser supplies the current CSRF token. Configure FHEMWEB `editFileList` to include the Xplot files. No changes to FHEMWEB are needed.

### Version 24.3

FileLog requests use an inclusive upper timestamp one second before the
exclusive Xplot range end. Axis ranges and DbLog requests are unchanged.
FileLog sources using the same device, CURRENT file selection and time
interval are fetched together in one FileLog_Get call. Results are split
at the ordered column-spec separators, including empty datasets.
Specifications without an explicit nonempty default or with custom/delta
functions are fetched individually to preserve FileLog rescan and evaluation
semantics. No changes to FHEM's 92_FileLog.pm are required.

### Version 24.4 — deferred FHEMWEB rendering

Room and detail views now emit placeholders. The browser requests JSON containing SVG, canvas dimensions and navigation metadata from `/Xplot_showLog`. FHEMWEB owns the fork lifecycle; set `attr WEB plotfork 1` to enable it explicitly (replace WEB with the web instance). With `plotfork 0`, requests still load separately but render in the main process. No core module changes are needed.

Navigation uses the same endpoint; a group accepts one navigation action at a time and updates only after all member responses succeed. Errors retain device links. Initial placeholder height is provisional until the actual canvas size arrives.

DbLog configurations are conservatively retried via the non-forkable `/Xplot_renderSync` endpoint when a child detects a DbLog source, before fetching data. DbLog fork safety has not been verified. `plotReplace` expressions should be read-only; they may be evaluated twice on this fallback. `get <device> svg` and `Xplot2Png` remain synchronous. JavaScript is required for web plots.

## Version 25

The FHEM command `get NAME png [width]` returns a single line of Base64-encoded PNG data (not raw binary). Decode it to obtain a PNG file. Width is optional and must be a positive integer; the height is proportional. The command uses the same synchronous export path as `Xplot2Png`, with a private temporary directory removed after the request. For direct file output use `Xplot2Png` as before. Both require XML::LibXML and Image::LibRSVG.

Date variables `${month_name}` and `${year}` describe the calendar date of the render anchor (`now`, normally the current time), not the displayed interval. Navigation may retain an anchor while changing the range. For navigable plot titles use `${range_start:%B %Y}` or `${range_end:%d.%m.%Y}`. The latter represents the exclusive upper boundary, not the last included second. These formats use Perl strftime and local time.

Named Perl routines in the integration and engine have descriptive headers. The FHEM module includes English commandref documentation and a German Wiki reference. DbLog fork safety remains unverified; the synchronous fallback from 24.4 remains active.

## Version 26fixed – new options

* Curve objects: `fill: true`, `baseline: 0` (default), or `baseline_dataset: id`.
  `x_values: same` or `interpolate` matches baseline samples. `fill_from` and
  `fill_to` restrict the filled region without restricting the visible curve.
* `rect`: optional `x1`, `x2`, `y1`, `y2` default to axis limits. `autoscale`
  defaults to false. `fill` defaults to true; stroke width defaults to zero.
* `style.fill` accepts a color or a mapping with `type: linear` or `radial`,
  `direction: down` (linear: up/down/left/right), and `stops`, each an array
  `[position, color, optional opacity]`. Theme-specific named gradients can
  be placed under `gradients` in the theme. Gradients currently use the SVG
  element bounding box.
* `spiderweb`: `dataset` supplies rows `[x,n]` (radial value, axis number).
  `axes` is an integer >=3, `radius` is the positive radial maximum,
  `intervals` is the number of subdivisions (default 5). Axis 1 points up.
  A viewport containing only spiderweb objects has no Cartesian ticks or grid.
  Use columns `x,n` or explicitly select the columns using `x` and `y`.
* `type: log` on either Cartesian axis uses base 10 and positive limits.
  Nonpositive samples break curves. The default baseline is the lower limit.
* `legend.reserve`: fraction of legend height reserved (0..1, default 1).

Known limitations: gradient object/viewport scopes are not implemented;
interpolated baselines can bridge gaps in the baseline dataset; mixed radial/Cartesian plots retain Cartesian axes. Time bounds accept local YYYY-MM-DD or YYYY-MM-DD HH:MM:SS (also T or underscore separators). Logarithmic minor ticks are not implemented.

## Version 27

* Flow sequences in list-valued configuration fields support nested lists, including gradient stops, axis ticks, viewport show_axes and spiderweb labels. YAML::Tiny remains the parser; arbitrary YAML flow mappings are not supported.
* `point:diamond:4` and `text` are dataset-free objects with x/y coordinates. Point shapes match `points`. Text supports `text`, `anchor` (top/middle/bottom combined with left/center/right), `rotate` (clockwise degrees), and style font_size, font_family, font_weight, font_style, fill, fill_opacity. Both default to no autoscaling.
* Spiderweb-only viewports need no Cartesian coordinates or axes. Multiple spiderweb objects in a viewport share axes, radius, intervals and axis_labels. Use `viewport` to assign a radial object to a named viewport.
* Logarithmic axes (base 10): subticks defaults to auto; false disables them; a list such as [2, 5] selects multipliers. `grid.subticks: true` draws minor grid lines for selected logarithmic grid axes.
* See example_annotations, example_spiderweb, example_envelope_gradients and example_logarithmic in www/xplot.
== Version 27fixed ==
=== Zustandswerte ===
Der optionale Parameter map in einer Datenquelle ordnet Rohwerte numerischen Y-Werten zu. Nicht zugeordnete Werte ergeben Datenlücken. Unterstützt werden array, filelog und dblog.
<syntaxhighlight lang="yaml">
    map:
      'Off': 0
      'On': 1
    hold: true
</syntaxhighlight>
hold gilt für FileLog und DbLog: Der letzte verfügbare Wert vor dem Intervall wird am Anfang eingesetzt, der letzte Wert bis zum Intervallende bzw. zur Gegenwart fortgeführt. Die historische Abfrage kann bei großen Logs teuer sein; die tatsächliche Historienverfügbarkeit hängt vom Backend ab.
Für Zustände steps mit align: left verwenden. Optional fill: true und baseline: 0.
<syntaxhighlight lang="yaml">
    ticks:
      - [0, 'Off']
      - [1, 'On']
</syntaxhighlight>
Numerische Ticklisten ohne Beschriftungen sind ebenfalls zulässig.
=== Annotationen ===
point und text können mit viewport (Standard main), x (radialer Wert) und n (auch gebrochener Achsenindex, 1 bis kleiner N+1) radial positioniert werden. Alternativ coordinates: relative mit x und y zwischen 0 und 1; Ursprung links unten im Plotbereich. Diese Annotationen beeinflussen die Skalierung nicht.
=== Spiderweb ===
scale_axis: false deaktiviert die Skalenbeschriftung und Ticks links der oberen radialen Achse. Standard true. Die obere Legende erhält bei rein radialen Plots 6 Pixel zusätzlichen Abstand.

## V28
See HTTP.wiki for the public HTTP API and standalone web component. Spiderweb objects accept `min` (default 0), strictly less than `radius`; all polygons in a viewport must share the radial scale. Radial annotations use the same scale.

## V28fixed
Spiderweb polygon values below `min` or above `radius` are drawn at the nearest radial boundary; source values remain unchanged. Invalid, duplicate and missing samples report the dataset and available row/axis/value details. Radial `text` and `point` coordinates may exceed `radius` without changing the scale; viewport clipping still applies. Coordinates below `min` remain invalid.

## V29

`<xplot-view device="EDay12" width="400" height="250" refresh="60">` uses a visibility-aware refresh interval in seconds (default 0). Initial requests are lazy. Base URL precedence: explicit `base`, `meta[name="fhemweb_url"]`, `/fhem`. Hidden plots do not start periodic requests; an in-flight request may finish. Navigation state is retained.

Optional YAML configuration:

```yaml
interaction:
  tooltip: true
  legend: true
  cursor: true
  cursor_group: energy
```

All switches default to false. Tooltips show nearest actual Cartesian samples; legend toggles existing labelled objects without rescaling. Cursor synchronization uses the first series' X axis and matching axis types within the same document. JSON adds `interaction.panels` with panel bounds, series metadata and points `[x,y,svg_x,svg_y]`. Radial cursor/tooltips are not supported. No server request is needed for these interactions.

DbLog is allowed in FHEMWEB forked rendering, including the public endpoint. If problems arise, use `attr <FHEMWEB-device> plotfork 0`. Direct get and PNG export remain synchronous. No change to `$FW_xplotdir`.

## V29fixed

`legend.position: top` or `bottom` can be combined with `legend.outside: true`.
The legacy `position: outside` remains an alias for a bottom outside legend.
Top inside legends start 15 SVG units below the actual frame edge.
Outside legends reserve space in addition to axis margins; `reserve: 1` is recommended.
`legend.shiftx` and `legend.shifty` default to zero and move the legend after layout (positive right/down), without changing reserved space.
FHEM replacement values are normalized to Unicode; YAML diagnostics retain source fragments and identify uniquely matching source lines.

## V29extended: automatic configuration generation

`define <name> Xplot FileLog <logdevice>` now calls the optional FHEM
function `FileLog_analyzeData($logdevice)` and generates `<name>.xplot`.
The saved DEF is changed to the configuration name. Existing files are
never overwritten. The old experimental direct gas plot is replaced;
convert any old definitions before upgrading if that plot is still needed.
The analyzer is not included in Xplot and must be installed separately.
The optional FileLog UI patch adds the Create Xplot link; ordinary Xplot
configuration-based devices do not require either extension.

`Xplot::Generator::generate({title=>...,range=>'day',series=>[...]})`
returns a configuration hash without FHEM access or file writes. Each
series contains `name`, `type` (numeric or binary), and a complete Xplot
`source` mapping. Binary series also need a map (in source or series).
The first eight supported series are used, with individual alternating
left/right axes, automatic numeric scaling, lines or steps, and navigation.
Text and mixed series are skipped. Binary axes use -0.1..1.1.
`Xplot::Config::write_config($name,$cfg)` validates the basic schema,
serializes UTF-8 YAML and creates the file exclusively.

FileLog maps are compiled into a restricted expression using the existing
FileLog evaluation hook, before its numeric filter. Unknown values are
skipped by FileLog, not returned as explicit gaps. A map cannot be combined
with an existing legacy FileLog function. Mapped requests are not batched
with ordinary numeric requests. The generated analyzer boundary regex is
converted to a lookahead so no literal colon remains in the column spec.
General colon-bearing regex syntax (e.g. scoped flags) is not supported by
FileLog's colon-separated specification format.

## V29fixed2

Legend positions use the final frame geometry. The old `layout.legend_shiftx` and `layout.legend_shifty` remain fallback aliases; new keys take precedence independently. Interior legends reserve space for adjacent horizontal axis labels at reserve 1. Smaller reserve values may intentionally overlap. `contrib/` contains optional FileLog integration; install separately. Automatic generation uses all analyzed numeric/binary columns, groups numeric series with matching units, defaults to top inside legend, and rejects monthly plotrange.

## V30

New image, video, cylinder and pie objects; see V30.wiki and example_v30.xplot / example_media.xplot.

### Dataset value references (V30fixed5)
In data coordinates and functions, `$current{dataset}` refers to the value at the original X coordinate (exact match or `x_values: interpolate`). Missing matches produce gaps. In labels it remains the last value. Use `$lastval{dataset}` for the constant last numeric value in chronological X order. `$currval{dataset}` is a deprecated alias for `$lastval{dataset}`. See V30fixed5.wiki.

## V30fixed6

The configuration API remains at 1. Unknown YAML root keys are errors.
The supported keys are `api_version`, `canvas`, `sources`, `axes`, `coordinates`,
`viewports`, `objects`, `styles`, `grid`, `layout`, `legend`, `interaction` and
`navigation`. Check the reported file and line for spelling mistakes.

### Bars and annotations

For bars, `auto` and `interval` both use full local spacing. With `align: right`,
a sample ends at its X value and starts at the preceding X value. With
`left` it starts at X and reaches the next sample. With `center` the sides
are the adjacent midpoints. At an open edge the nearest spacing is repeated.
A single distinct X uses 5 px. The plot clips overhangs. Numeric widths
remain in X units, e.g. 86400 seconds. A missing shift hides the corresponding
bar without changing its neighbours' horizontal geometry.

For `text` and `point`, explicit `coordinates` wins. Otherwise `n` selects
spiderweb coordinates. Cartesian annotations prefer `main` or the first
coordinate name in lexical order within the chosen viewport. Specify a name
to disambiguate. With no Cartesian system the annotation uses relative
coordinates from (0,0) at bottom left to (1,1) at top right. An annotation-only
viewport needs no axes.

Pie and cylinder objects accept `title`. The renderer centers it above the
anchored object with a 4 px gap and uses the object's typography. Reserve
enough space above the object. `label` remains the legend entry.

```yaml
objects:
  - type: pie
    title: Storage
    label: Battery
    x: 0.5
    y: 0.5
    width: 100
    z: 62
    zmax: 100
    style:
      font_size: 14
      text_fill: primary
      fill: secondary
```

### Themes and compatibility

Select `default`, `light`, `dark`, `harmony-light` or `harmony-dark` via
`canvas.theme`. All ship the 148 lowercase CSS named colors. This changes
the appearance of historical nonstandard names. For example, default
`red` is now CSS #FF0000. Use an explicit #CC0000 for the previous shade.
Existing custom hex colors, fill names and application keys remain supported.

In a theme definition, palette values may point forward or backward through
other names. Quote hex strings. Unknown names and cycles produce an error
with the reference chain. The same palette resolves foreground, grid, frame,
segment fills, text and gradient stop colors. Example custom theme file:

```yaml
themes:
  default:
    foreground: ink
    grid: subtle
    frame: ink
    colors:
      ink: primary
      primary: l0
      l0: '#234567'
      subtle: '#ddd'
      empty: none
      clear: transparent
```

Xplot uses only `www/xplot/themes.yaml` relative to the installation root
(normally `/opt/fhem`). Standalone tests may override `$Xplot::Theme::FILE`.
The cache tracks the path, device, inode, size, modification and change times.
Edits and atomic replacements take effect on the next request. A missing file
is an error. The obsolete `lib/Xplot/themes.yaml` can be removed manually
from existing installations; it is no longer read or distributed.

Each series palette is stored as nine static sRGB values. The offline OKLCH
calculation used theme index i in the order above and series index j from
0 to 8. Hue was (25 + 17i + 160j) modulo 360 degrees, base lightness was
0.52, 0.55, 0.77, 0.53 or 0.78 respectively, with offsets 0, −0.055 and
+0.055 for successive groups of three. Chroma started at 0.19 and decreased
by 0.002 until the color fit sRGB. Series contrast is at least 3:1 against
the shipped background (white backing for transparent light areas).
Custom backgrounds need a separate contrast check. Functional aliases
`primary`, `secondary` and `accent` select l0 through l2. The harmony themes
also map solar, grid, battery, gas and water to l0 through l4.

## V30fixed7

### Hatch fills

[example_hatching.xplot](../../www/xplot/example_hatching.xplot) combines named
and inline patterns with 3D objects. Use a hatch wherever a gradient is accepted,
including filled curves, areas between curves, rectangles, bars, spiderweb
polygons and individual cylinder or pie segments.

```yaml
style:
  fill:
    type: hatch
    color: primary
    angle: 45
    spacing: 8
    width: 1
    background: none
    cross: false
```

Omit `color` to inherit the effective canvas foreground. The other fields show
their defaults. Positive angles rise to the right. Spacing is perpendicular
to the lines. Both spacing and stroke width must be positive, in SVG units
(pixels at native size). `cross: true` adds perpendicular strokes. The
transparent background can be replaced with a theme color, alias or RGB hex
value. The same color rules apply to the lines. Object `fill_opacity` applies
to the complete pattern.

Define named fills under `themes.<theme>.patterns` in
[`www/xplot/themes.yaml`](../../www/xplot/themes.yaml), alongside `gradients`.
Use distinct names for patterns, gradients and colors. The default theme
provides `diagonal` and `crossgrid`, e.g. `style.fill: crossgrid` (set
`fill: crossgrid` inside the style mapping). PNG export uses librsvg.
Resizing scales the entire drawing and very fine lines can blur at low resolution.

### Calendar months and navigation

Set `range: 12 months` on a time axis and on the corresponding FileLog or
DbLog sources. A positive integer N selects N complete local calendar months.
At offset zero the current month is last. On 15 January 2027 the 12-month
interval starts on 1 February 2026 and ends just before midnight starting
1 February 2027. FileLog receives the last included second. DbLog receives
the exclusive end. `year` continues to mean January through December.

Each offset steps by N months. Use `range: 3 months -1` for the preceding
block or HTTP parameters `range=3%20months&offset=-1` on a navigation-enabled
plot allowing that level. The existing range safety limits apply. Add entries
such as `3 months`, `6 months` and `12 months` to the YAML sequence
`navigation.levels`. See [example_months.xplot](../../www/xplot/example_months.xplot).
Two through twelve months use monthly labels and a year below the first
month and each subsequent January. `date_label: false` hides the year row.
One month retains daily labels. Longer spans use coarser calendar intervals.

### YAML diagnostics

Parser diagnostics name the .xplot file and use one-based configuration
lines. If the parser supplies only a fragment, check all listed candidates.
An unknown location means the parser supplied no usable match. Indent with
ordinary spaces. Tabs and Unicode whitespace in indentation are reported
with the offending line. Quoted values can contain these characters.
Duplicate keys are errors.

### Legends and linked axes

```yaml
legend:
  layout: horizontal
  position: top
  side: auto
  wrap: true
axes:
  y:
    range:
      min: 0
  y2:
    position: right
    range:
      axis: y
      shared: true
```

Horizontal legends use the available width on a single side or divide it
according to label and symbol widths. With the default `wrap: true` entries
move to additional rows as needed. Set `wrap: false` to keep each side on
one row and ensure the labels fit yourself. Vertical legends keep one entry
per row. Outside legends reserve space according to the resulting row count.

The linked axis normally copies the source limits (`shared: false`). Set
`shared: true` on each contributing link to include its data in the ultimate
source's automatic limits. Specify explicit bounds on that source. Linked
axes must have matching types and cannot form cycles. Logarithmic limits
remain positive. Positions, including `both`, and automatic legend sides
are independent of scaling. Use block mappings as shown for YAML::Tiny.

### Cylinder and pie titles

`title_position` defaults to `top`. The other choices are `bottom`, `left`,
`right` and `center`. Text stays horizontal and inherits object typography.
`title_gap` defaults to 4 SVG units and must be nonnegative. Exterior titles
clear the anchored object, its depth and segment labels. Leave room inside
the canvas for the text. A centered title ignores the gap and fill level.
Omit `title` to draw no title. `label` still controls the legend entry.

## Synchronisierte Plotrahmen

### Einheiten und Legendenfarben

In `www/xplot/example_units.xplot` stehen zwei relative Textobjekte. Bei
`type: text` ergänzt `unit: '°C'` den Text um ein SVG-`tspan` mit halber
Schriftgröße und 0,15 em Abstand in der Größe des Haupttexts. Schriftfamilie,
Gewicht, Stil, Farbe, Grundlinie und Rotation gelten gemeinsam. `text` und
`unit` unterstützen dieselben Variablen. Eine fehlende oder leere Einheit
lässt die bisherige Darstellung unverändert.

`anchor` kombiniert `top`, `middle` oder `bottom` mit `left`, `center` oder
`right`, etwa `bottom-right`. `center` entspricht `middle-center`. Der
Bezugspunkt gilt für den gesamten Text an kartesischen, relativen oder
radialen Positionen. Bei gemischten Schriftgrößen verschiebt Xplot die
gemeinsame Grundlinie um 0,8, 0,35 bzw. −0,2 em. Die genauen Glyphenränder
hängen von der verfügbaren Schrift ab.

`www/xplot/example_legend_colors.xplot` zeigt `style.legend_text_fill` am
jeweiligen Plotobjekt. RGB-Hexwerte, Farbnamen und Aliase des gewählten
Themes überschreiben die Legendentextfarbe für diesen Eintrag. Symbol,
Kurvenfarbe, Klickverhalten und Reihenfolge bleiben erhalten. Ohne Angabe
greift die bisherige Farbwahl.

### Ringe und Winkelverläufe

```yaml
objects:
  - type: ring
    x: 0.5
    y: 0.5
    width: 200
    height: 180
    inner_radius: 70
    outer_radius: 100
    start_angle: -135
    sweep_angle: 270
    z: 75
    zmax: 100
    empty_fill: lightgray
    title: Leistung
    style:
      stroke: navy
      width: 1
      fill: angularHeat
```

* `x` und `y` sind standardmäßig relativ. Alternativ benennt `coordinates`
  ein Koordinatensystem. `width` (100) und `height` (wie `width`) bezeichnen
  die nominalen Durchmesser in Pixeln. `size: relative` verwendet Anteile der
  Plotfläche. Die neun Anker wie beim Text beziehen sich auf das nominale
  Rechteck. Die Vorgabe ist die Mitte. So bleiben Ringe konzentrisch.
* Beide Radien sind Prozentwerte der jeweiligen Halbachse. Es gilt
  `0 <= inner_radius < outer_radius <= 100`. Die Vorgaben sind 70 und 100.
  Mit Innenradius 0 entsteht ein Kreissektor oder eine gefüllte Ellipse.
  `start_angle` beginnt standardmäßig bei 0° an der Zwölf. `sweep_angle`
  reicht von −360° bis +360° ohne 0°. Positive Werte laufen im Uhrzeigersinn,
  die Vorgabe ist 360°. Zahlen unterstützen die üblichen Ausdrücke.
* Entweder bestimmen `z` und `zmax` den Anteil (0 ≤ z ≤ zmax, zmax > 0),
  oder `segments` verteilt den Winkel in Listenreihenfolge proportional zu
  den nichtnegativen `z`-Werten mit positiver Summe. `empty_fill` färbt den
  Rest bei Teilfüllung und ist standardmäßig transparent.
* Segmente können `text` und `style` enthalten. `text_position: auto` setzt
  kurze Beschriftungen aufrecht in die Ringmitte des Segments und weicht bei
  Platzmangel nach außen aus. `inside` und `outside` erzwingen die Position.
  Bei vielen schmalen Segmenten kurze Texte verwenden und Platz am Rand lassen.
  Titel unterstützen `title_position` (top, bottom, left, right, center)
  und `title_gap` (4). Für Füllung, Kontur und Schrift gelten die Pie-Stile.
* `style.fill` akzeptiert bei `ring` und `pie` auch `type: polar`.
  Beispiel für einen Verlauf innerhalb eines Segments
  ```yaml
  style:
    fill:
      type: polar
      scope: element
      stops:
        - [0, green, 0.4]
        - [0.5, yellow]
        - [1, red]
  ```
  Die Stopps sind aufsteigend von 0 bis 1 angeordnet. Der optionale dritte
  Wert gibt die Deckkraft von 0 bis 1 an. `scope: element` (Vorgabe) spannt
  den Verlauf über jedes Segment. `scope: object` verwendet den gesamten
  Öffnungswinkel. Bei 30 % Füllstand sieht man dann die ersten 30 %.
  Die Richtung folgt dem Vorzeichen des Winkels. Benannte Verläufe stehen
  unter `themes.<theme>.gradients` in `www/xplot/themes.yaml`, z. B.
  `angularHeat` im Theme `default`. Polare Pies werden flach gezeichnet.
  Xplot interpoliert Farbe und Deckkraft in bis zu 256 angrenzenden
  SVG-Sektoren pro Segment. Die Kontur folgt nach der Füllung. Bei starker
  Vergrößerung können Farbstufen sichtbar werden.

`www/xplot/example_rings.xplot` kombiniert drei konzentrische Ringe,
beschriftete Segmente, ein gegenläufiges Gauge mit transparentem Verlauf
und ein Kreisdiagramm.

### Abstände im Einzelplot

```yaml
layout:
  plot_padding:
    left: 100
    right: 80
    top: 50
    bottom: 90
  sync:
    horizontal: column1
    vertical: row1
```

Jede Seite ist optional und bezeichnet den gesamten Abstand vom Canvasrand
zur Rahmenlinie in SVG-Einheiten. Xplot berechnet zuerst den Eigenbedarf
aus Achsen, Beschriftungen, Titel und den bisherigen `layout.margins`.
Die verfügbare Breite nach Anwendung von links und rechts bestimmt den
Legendenumbruch. Außenlegenden erhöhen den vertikalen Bedarf, Innenlegenden
reservieren innerhalb des Rahmens Platz. Achsen-`padding` bleibt ein
separater Innenabstand. Bei abgerundeten Rahmen zählt die sichtbare Kante.
Die automatischen Abstände gelten für ausgelassene Seiten und als
Platzbedarf für feste Seiten. Negative, nicht endliche oder zu kleine
Vorgaben und nicht positive Restflächen führen zu einer Fehlermeldung.
Für Raster mit mehreren Viewports oder expliziten Zeilen/Spalten lehnt
die Engine diese Optionen ab. Die Ausrichtung ist für einen einzelnen
kartesischen Standard-Viewport `main` vorgesehen.

`/fhem/Xplot_render?dev=A&format=svg&padding_left=120&padding_top=60`
überschreibt nur die genannten Seiten. `padding_right` und `padding_bottom`
funktionieren ebenso für SVG, JSON und PNG. Die Werte gelten für diesen
Aufruf und durchlaufen dieselbe Prüfung. Die SVG-Wurzel liefert für jede
Seite `data-xplot-padding-left`, `-right`, `-top`, `-bottom` (jeweils mit
Präfix `data-xplot-padding`). `data-xplot-configured-padding-<Seite>`
enthält die YAML-Reservierung, falls vorhanden. `data-xplot-sync-horizontal`
und `data-xplot-sync-vertical` enthalten die optionalen YAML-Gruppen.
Der Server kennt keine anderen Gruppenmitglieder.

### FHEMWEB, HTML und FTUI3

In der FHEMWEB-Raum- und Detailansicht wertet Xplot die YAML-Gruppen
automatisch aus. Dazu lädt FHEMWEB `xplot.js` und `navigation.js`.
Die Ausrichtung ist unabhängig von der Navigationsgruppe. Beim Aktualisieren
der Installation müssen beide Skripte und `98_Xplot.pm` zusammenpassen.

Für das eigenständige Beispiel `www/xplot/example_sync.html` in FHEM
die folgenden Geräte anlegen und die HTML-Datei neben `xplot.js` über
denselben Webserver bereitstellen.

```text
define A Xplot example_sync_A
define B Xplot example_sync_B
define C Xplot example_sync_C
define D Xplot example_sync_D
define E Xplot example_sync_E
define F Xplot example_sync_F
```

In FTUI3 das Modul einmal laden und die Elemente z. B. in einer Spalte
übereinander platzieren. Pfad und `base` an die eigene Installation anpassen.

```html
<script type="module" src="/fhem/xplot/xplot.js"></script>
<xplot-view device="A" base="/fhem" width="400" height="280"
  sync-horizontal="column1" sync-vertical="" refresh="60"></xplot-view>
<xplot-view device="C" base="/fhem" width="400" height="230"
  sync-horizontal="column1" sync-vertical="" refresh="90"></xplot-view>
```

Jedes HTML-Attribut ersetzt nur die entsprechende YAML-Gruppe. Ein leeres
Attribut deaktiviert diese Richtung. Gruppen sind je Dokument und Richtung
getrennt. Spalten benötigen gleiche dargestellte Breite, gleichen linken
Ursprung und dieselbe horizontale Skalierung. Zeilen benötigen entsprechende
Höhen, Oberkanten und vertikale Skalierung. Bei inkompatiblen Abmessungen
entfällt der Abgleich der betroffenen Richtung. Auch Navigationsleisten
oberhalb des SVG beeinflussen die Oberkante. Gleiche Zeitpunkte liegen
bei identischen Zeitgrenzen, gleicher X-Achsenskalierung und gleichem
innerem Achsenabstand übereinander.

Pro Browserframe bestimmt die Komponente je Seite das Maximum aus
Eigenbedarf und YAML-Reservierungen. Abweichende Seiten beider Richtungen
gehen zusammen in den nächsten Request. Änderungen des Eigenbedarfs können
die Reservierungen auch verkleinern. Pro Komponente sind bis zu vier
Korrekturrunden zwischen externen Aktualisierungen vorgesehen. Bei
Platzfehlern versucht sie einmal die automatische Berechnung ohne Overrides.
Ein fehlgeschlagener Abruf blockiert die anderen Plots nicht. Daten,
Navigation, Zoom, Skalierung, Sichtbarkeit und Refresh bleiben unabhängig
von diesen Gruppen. Bestehende Navigationsgruppen gelten weiterhin.

## V31

Das [vollständige Beispiel](../../www/xplot/example_v31.xplot) lädt ein
[Achsenfragment](../../www/xplot/example_v31_axes.xplot). Beide Dateien im
selben Konfigurationsverzeichnis ablegen. Die API bleibt bei Version 1.

### Konfigurationsfragmente (#37)

Eine eigene Zeile mit `$include{name}` fügt vor dem YAML-Parser den Inhalt
einer Datei ein. Jede Zeile erhält die Einrückung der Direktive zusätzlich
zur eigenen Einrückung. Ein Fragment beginnt deshalb am linken Rand.
Ein vollständiges Template lässt sich ebenso als einzige Zeile einbinden.

~~~yaml
axes:
  $include{example_v31_axes}
objects:
  $include{teile/kurven.yaml}
  - type: text
    text: 'Stand $latestval{level}'
    x: 0.5
    y: 0.5
~~~

Die Datei teile/kurven.yaml kann beispielsweise so beginnen.

~~~yaml
- type: lines
  dataset: level
  label: '$fhem{station}'
~~~

Der Pfad gilt relativ zur jeweils einbindenden Datei. Ohne Endung ergänzt
Xplot .xplot. Für Pfadteile sind ASCII-Buchstaben, Ziffern, Punkt,
Unterstrich und Bindestrich zulässig. Aufgelöste Ziele müssen im
Konfigurationsverzeichnis bleiben. Verschachtelung und wiederholtes
Einbinden sind möglich. Zyklen erzeugen einen Fehler mit Include-Kette.
Änderungen wirken beim nächsten Laden. Parameter und Variablen werden
erst nach dem Einfügen verarbeitet. Pfade sind statisch. Es gibt weder
Bedingungen noch eine Zusammenführung doppelter YAML-Schlüssel.
YAML-Zeilennummern beziehen sich auf den zusammengesetzten Text.

### Achsengrenzen und Ticks (#38, #40)

~~~yaml
axes:
  y:
    type: linear
    range: 0 auto
    position: both
    tick_direction: inside
  pressure:
    type: log
    position: right
    range: auto 100 + 2
    tick_direction: both
~~~

Ohne Bereichsvorgabe oder mit auto bestimmt Xplot beide Grenzen aus den
Daten. Ein einzelnes min oder max im Mapping entspricht der festen Seite
der Kurzform. Beispielsweise entspricht der Druckbereich oben folgendem
Mapping.

~~~yaml
range:
  max: 100
  offset: 2
~~~

Bei Gleichstand oder Überschreitung weicht nur die automatische Seite um
0,5 Einheiten bzw. eine Zehnerpotenz aus. Ohne brauchbare Daten dienen
0 bis 1 bzw. 1 bis 10 als Ausgangswerte. Bei zwei automatischen gleichen
Grenzen erweitert Xplot weiterhin beide Seiten. Zwei feste Grenzen müssen
aufsteigend sein. Der vorzeichenbehaftete Offset verschiebt anschließend
beide Grenzen. Logarithmische Grenzen müssen vor und nach der Verschiebung
positiv sein. Zeitbereiche bleiben unverändert.

Für lineare, logarithmische und Zeitachsen zeichnet outside (Standard)
Haupt- und Nebenticks nach außen, inside nach innen und both in voller
Länge auf jeder Seite. Das gilt auch für explizite Ticks und auf jeder
Seite einer gespiegelten Achse. Die Beschriftung bleibt außen. Bei inside
entfällt der äußere Tick-Anteil am automatischen Platzbedarf für Layout
und Synchronisation. Mindestabstände und vorgegebene Ränder gelten weiter.

### Aktueller und ausgewählter Zeitraum (#39)

~~~yaml
canvas:
  title: 'Auswahl $lastval{sensor.y:1} – aktuell $latestval{sensor.y:1}'
objects:
  - type: lines
    dataset: sensor
    label: 'Zeitstempel $currdate{sensor} / $latestdate{sensor}'
~~~

Bei einem Tagesplot mit letztem Messwert 21,3 um 14 Uhr zeigen zunächst
beide Werte 21,3. Wechselt die Ansicht auf gestern, folgen `$lastval` und
`$currval` dem letzten gültigen Wert von gestern. `$currdate` liefert dessen
X-Wert (bei Zeitreihen Unix-Sekunden). `$latestval` bleibt bei 21,3 und
`$latestdate` beim zugehörigen Zeitstempel von heute um 14 Uhr. Dieser
Stand stammt aus dem letzten regulären Rendern des konfigurierten
Bereichs. Identische Regeln gelten beim Zoomen. Während der Navigation
werden keine neueren Logeinträge nachgeladen. Bei Rückkehr und jeder
regulären Aktualisierung des Ausgangsbereichs ersetzt Xplot den Stand.
Liegt der letzte Logeintrag außerhalb des Bereichs, wird er nicht gesucht.

Ohne Spalte gilt y bzw. die zweite Spalte. Eine Präzision von 0 bis 12
gibt Nachkommastellen an. Auch Ausdrücke wie y-`$latestval{sensor.y}`
können die Statistik verwenden. Fehlende Werte ergeben im Text einen
Bindestrich und in numerischen Ausdrücken einen Fehler.

Bei Verwendung der Variablen enthält die JSON-Antwort latest mit einer
Konfigurationskennung und pairs (je dataset.spalte ein Paar aus Wert
und X-Wert). Jede Ansicht behält nur ihren eigenen letzten Stand.
Navigation und reine Layoutkorrekturen senden ihn als JSON-Parameter
latest zurück (maximal 8192 Zeichen, zusätzlich gelten URL-Limits des
Servers). Ein regulärer Gruppenrefresh mit Bereichsangabe verwendet
live=1 bei übereinstimmendem Ausgangsbereich und aktuellem Zeitanker.
Direkte historische Aufrufe ohne passenden Stand liefern fehlende Werte.
Gerätewechsel, Konfigurationsänderungen und Neuladen verwerfen den
alten Stand. Die Kennung schützt vor Verwechslungen. Vom Client gelieferte
Anzeigen sind kein vertrauenswürdiger Messnachweis. Lokale Darstellungen
und Exporte können die Statistik direkt aus ihren Daten bestimmen.

### Abgerundete Rahmen (#41)

~~~yaml
canvas:
  frame: rounded
~~~

Der sichtbare Rahmen behält seine Rundung. Das Rechteck zum Abschneiden
von Kurven, Flächen, Balken und Punkten folgt in jedem kartesischen
Viewport den Achsengrenzen bis in die Ecken. Die Legende hat weiterhin
ihren eigenen Ausschnitt. rect (Standard) und none bleiben unverändert.

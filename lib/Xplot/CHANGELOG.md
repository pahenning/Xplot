# V31
- Expand relative configuration fragments before YAML parsing (#37).
- Preserve fixed numeric limits with automatic opposite bounds (#38).
- Retain latest configured-range values and timestamps per view (#39).
- Support inward and two-sided ticks with synchronized padding (#40).
- Keep Cartesian clips rectangular under rounded frames (#41).

# V28fixed
- Clamp spiderweb polygon geometry to radial bounds without modifying data.
- Detailed spiderweb sample diagnostics.
- Allow radial annotations beyond radius; retain viewport clipping.

# V28
- Public read-only synchronous HTTP endpoint with SVG, PNG and JSON output, validated navigation and dimensions.
- Standalone xplot-view component and test page; no FHEM icon dependency for navigation.
- Spiderweb min (default 0), including negative values; radial annotations use the same transform.
- Existing relative and fractional radial annotations and radial legend spacing retained from V27fixed.
- No free zoom, theme override, CORS changes or asynchronous DbLog implementation.

## V29
- Visibility-aware lazy loading and refresh, meta base URL.
- Opt-in interaction metadata, tooltips, legend toggles and synchronized cursor.
- Enable DbLog in forked HTTP rendering.

## V29fixed
- Normalize UTF-8 plotReplace values at the FHEM boundary.
- Improve YAML source diagnostics.
- Correct upper legend inset and outside legend placement; add outside top/bottom and manual legend shifts.

## V29extended
- FHEM-independent configuration generator and exclusive UTF-8 YAML writer.
- Automatic FileLog-based Xplot definition via optional FileLog_analyzeData.
- FileLog map evaluation before numeric filtering; escaped colon handling.
- Regression tests for generation, mapping, rendering and overwrite protection.

## V29fixed2
- Integrate extended FileLog analysis metadata and shared unit axes.
- Correct legend geometry and migrate shifts to legend with legacy aliases.
- Include optional FileLog helper and link patch separately.

## V30
- Media objects and proportional cylinder/pie objects in Objects/.
- Visibility-dependent frontend media lifecycle.

## V30fixed
- Shared typography, inherited text styles and per-segment overrides.
- Positive canvas dimensions, explicit margins, frame none, compact axisless layout.
- Nine anchors for cylinder, pie, image and video.
- Adaptive cylinder labels and explicit visible end contour.

## V30fixed2
- Pie lower contour and object-scoped radial gradients.
- Frame-independent device link, relative object dimensions, media fit and opacity.
- Deferred dataset statistics in numeric axis and object fields.

## V30fixed3
- Axis range references, mirrored axes, late axis variables, title clearance and object-type styles.

## V30fixed4
- Fix mixed dataset column/statistics coordinate expressions and contextual compile errors.
- Embed HTML video players via visibility-managed iframes.

## V30fixed5
- Preserve pointwise current references in coordinate expressions and functions until data preparation.
- Introduce lastval; currval is a deprecated constant last-value alias.
- Regression coverage for zero series, matching, interpolation, missing points and constant references.
- No changes to bar visibility or shifting.

## V30fixed6

- #1 Align full-width automatic and interval bars with their sample, including both edges and shifted bars.
- #2 Report unknown YAML root keys with file and source line when available.
- #3 Infer text and point coordinates per viewport, including axisless panels.
- #4 Add styled, anchored pie and cylinder titles.
- #12 Resolve palette aliases, including canvas defaults and special paints.
- #13 Standardize CSS colors, retain replaced shades as legacy aliases and ship static OKLCH series.
- #14 Cache parsed themes and resolved palettes until the selected file changes.
- #15 Share fill and gradient resolution between objects and segments.

## V30fixed7

- #22 Add hatch and cross-hatch paints, named theme patterns and PNG regression coverage.
- #23 Navigate rolling calendar months and mark year transitions on time axes.
- #24 Locate YAML problems in the configuration, including ambiguous lines and invalid spaces.
- #25 Allocate legend width by demand and optionally share linked axis data for autoscaling.
- #26 Place cylinder and pie titles relative to the anchored shape and its labels.

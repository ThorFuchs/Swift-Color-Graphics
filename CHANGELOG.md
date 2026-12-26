# Changelog

Releases are tagged from `VERSION` when a pull request that changes it is
merged (see `.github/workflows/release.yml`). Details of every wave are in
[Design/AsBuilt.md](Design/AsBuilt.md).

## 0.2.0 (2026-12-26)

- `DiagramRequest.style` gives the sheet around the swatches the background,
  ink and line colour of a document, light or dark (`SheetColors`, also a
  parameter of `ColorGraphicsEngine.scene`). Swatches are data and keep their
  colours; accent and palette have no use here. Without a style the
  sheet is the neutral one of the finish.
- Doc comments for the public API of `ColorGraphicsDiagrams`
  (`ColorDrawing`, `ColorDiagramSource`, `ColorDiagramEngine`). No behaviour
  change.
- `ColorGraphicsEngine.scene(for:in:sheet:finish:showsNotes:)`: `finish: .refined` draws all fifteen profiles in
  a quieter look, set in Inter. Swatches have soft corners, rules are hairlines, long names take two lines, and
  the sheet is only as high as its content. Small parts of a proportion strip have a key, and the names of a hue
  wheel stand around its ring.
- `showsNotes` puts methods, sources and limits into the drawing or leaves them out. The summary always has them.
  A plain sheet shows them unless told otherwise, a refined one does not.
- **Changed look:** the refined finish is the default of `ColorGraphicsEngine` and of `ColorDiagramEngine`, whose
  `drawing(for:finish:showsNotes:)` also takes `.plain`, the look of 0.1.0. A drawing can be lower than the
  requested height. The engine version is `color-graphics-cg05.2`, so caches draw again.
- `SheetColors.refined` and `.refinedDark`, `SheetColors.styled(background:ink:line:finish:)`, and the switches
  `--plain`, `--notes` and `--dark` of `color-graphics-render`.

## 0.1.0 (2026-12-20)

First release. Engine version `color-graphics-cg05.1`.

### Added

- CG01 + CG02 (#4): native colour engine for the five core profiles (swatch,
  palette, colour table, role board, theme matrix) with a strict JSON reader,
  sRGB codec, roles and aliases, scene, layout and deterministic SVG.
- CG02B + CG03 (#5): proportion strip, gradient bar and samples, direct colour
  grid, tone scale, hue wheel and hue spectrum.
- CG03B + CG03C (#6): image palette (host-decoded images, median cut) and
  contrast matrix (judged on exact values).
- CG04 (#7): colour catalogues bound by exact namespace and edition, the 148
  locked CSS Color 4 named colours, and a bounded DTCG 2025.10 adapter for
  import and export.
- CG05 (#8): colour-vision preview (Machado 2009, tabulated severities only),
  a CoreGraphics PDF renderer on Apple platforms, and `ColorDiagramEngine`,
  which registers the language `color` (`*.color.json`) with
  Swift-DiagramKit.
- CLI `color-graphics-render` (`--bind css-named-color`, `--export-dtcg`).
- Release workflow that tags from `VERSION` (#9).

### Known limits

- sRGB only, no colour management, no clamping.
- The sheet is always light; `DiagramRequest.style` is not applied.
- Labels use Helvetica metrics; no font provider yet.

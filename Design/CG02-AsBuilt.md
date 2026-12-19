# CG01 + CG02 — As built

2026-12-19 · First executable waves of the [qualification plan](Qualification.md) and its [R1 extension](Qualification-R1.md). R0/R1 design documents, catalogues and examples are unchanged; this note records what is implemented and what is still open.

## Package

| Target | Responsibility |
| --- | --- |
| `ColorGraphicsCore` | Typed declarations (`Swatch`, `CatalogRef`, `RoleSchema`, `RoleMode`, `ColorContext`, `ColorRequest`, `ColorFrame`), strict JSON decoding of the [declaration surface](Declarations.md), the sRGB codec, `PaintPreview`, role/alias resolution into `ColorSpec`, diagnostics with stable codes and paths, fixed limits. |
| `ColorGraphics` | Projections of a `ColorSpec` into a passive `ColorScene` (rects, text, lines, groups with metadata) with measured labels and a receipt. |
| `ColorGraphicsSVG` | Deterministic standalone SVG: no script, style, `href` or external reference; hatch pattern for unavailable colours; `<title>`/`<desc>` and `data-` metadata per swatch, row, role and pair. |
| `color-graphics-render` | CLI: renders the specimen catalogue or one request against a context. |

Dependencies: Swift-Color `from: 0.1.1` (`ColorKit`) only. The scaffold's unused Swift-DiagramKit and `Paint` dependencies were dropped; a DiagramKit adapter belongs to CG05 (registry integration only after contracts are admitted).

## CG01 decisions

- **Colour identity stays in Swift-Color.** A literal swatch holds a `ColorKit.Color` (XYZ-D50). This package defines no colour equality; swatch identity is the ID, so equal colours with different IDs stay two swatches.
- **sRGB is the only admitted source and output space.** Components must be three finite values in 0…1; other spaces are `unsupported-color-space`. Output encoding never clamps: a colour outside sRGB is `out-of-gamut`.
- **Source literals are preserved and checked.** A `hex-srgb` source text must encode the declared components (`source-mismatch` otherwise); labels show the author's literal.
- **8-bit rounding is robust to round-trip noise.** Channels are snapped to 1e-6 of a step before round-half-even, so exact halves (127.5 → 128) do not flip on XYZ round-trip error.
- **References are not colours.** A catalogue reference is `unavailable` (no preview) or `preview` (a separately supplied colour, drawn with a dashed boundary and a PREVIEW badge). Unavailable is a hatch pattern plus text, never white, grey or transparent.
- **Opacity is paint.** `PaintPreview` composites colour + opacity over a backdrop, source-over in encoded sRGB (CSS default) or linear-light sRGB, chosen explicitly. Not wired into a profile yet (`opacityPreview` stays unadmitted).
- **Strict wire format.** Unknown fields, unknown enum values, duplicate label fields, wrong input kinds and non-integer versions are errors. Profiles of later waves report `planned-profile` with their wave.

## CG02 projections

| Profile | Layouts | Notes |
| --- | --- | --- |
| `color-swatch` | `rectangle` (chip above labels), `square` (square chip, labels beside) | Unavailable reference shows catalogue, entry and resolution as text. |
| `color-palette` | `strip`, `grid`, `groups` | Input order is kept, never sorted. Groups must partition the palette (`invalid-groups`). Repeated values stay separate entries. |
| `color-table` | Columns as requested; `pageSize` stacks numbered pages | Absent data is stated (`not catalogued`, `no preview`, `—` for no entry). |
| `color-role-board` | Cards per schema group (or `groupOrder`), optional pair tiles | Aliases resolve with their path (`alias of secondary`); cycles always fail; required missing fails under `strict`, is drawn as MISSING under `annotate`. Pair tiles carry a note that they are not contrast assessments. |
| `color-theme-matrix` | Roles × modes, aligned by role ID | All modes must use the requested schema and version; each mode listed once. |

Layout is deterministic: Helvetica Core 14 AFM widths (taken over from Swift-Composition-Graphics) measure every label, long labels are shortened with an ellipsis and reported as `label-truncated` notes, and a frame that cannot hold the content fails with `layout-overflow`. The scene receipt records engine version (`color-graphics-cg02.1`), profile, Swift-Color reference (`xyz-d50.bradford.v1`), output profile (`srgb`), font profile and unit.

## Evidence

- `swift test` (Swift 6.4.2, Linux): 42 tests in 9 suites, including independent codec vectors (all 256 channel values, endpoints, `#1F5287` → 31/82/135), opacity vectors (encoded 0.5 → 128; linear 0.5 → 0.7353570 → 188), strict decoding and reference failures, role/alias/mode cases, frame containment of every element and byte-equal goldens for all 15 Simple/Advanced/Showcase specimens (`Tests/ColorGraphicsTests/Golden`, refresh with `UPDATE_GOLDEN=1 swift test` and review the diff).
- Visual review of all 15 renders (Chromium). CI (`.github/workflows/cg02.yml`) runs the catalogue validators, Linux tests and renders, and macOS tests plus an iOS Simulator build.

## Open

- CG02B proportion strip, CG03 gradients/grid/tone scale/hue wheel/spectrum, CG03B image palette, CG03C contrast, CG04 catalogues and DTCG, CG05 renderer qualification (PDF, real fonts, DiagramKit adapter).
- Text is measured with Helvetica metrics and written with a Helvetica/Arial stack; real fonts from Swift-Fonts/Swift-Typography wait for the shared font-provider API.
- The scene's neutral sheet colours (ink, rules) are fixed constants; design-token styling of the frame comes with the DiagramKit/DesignTokens integration. Swatch colours themselves are never restyled.

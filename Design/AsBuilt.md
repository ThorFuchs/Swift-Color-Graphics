# CG01–CG03C — As built

2026-12-19, extended 2026-12-20 with CG02B, CG03, CG03B and CG03C · Executable waves of the [qualification plan](Qualification.md) and its [R1 extension](Qualification-R1.md). R0/R1 design documents, catalogues and examples are unchanged; this note records what is implemented and what is still open.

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

## CG02B and CG03 projections (2026-12-20)

| Profile | Layouts | Notes |
| --- | --- | --- |
| `color-proportion-strip` | horizontal bar with legend, vertical bar with nudged labels | Entries + residual must equal the denominator (relative tolerance 1e-9); nothing is renormalised. A non-zero residual is a hatched "Unassigned" segment and cannot be hidden. Basis is stated: author target ("not a measurement") or measured image population with algorithm, region, alpha, sampling and denominator; a bound image is re-counted (see CG03B). |
| `color-gradient-bar` | horizontal, vertical; stop markers; parameter ticks | Interpolation through Swift-Color's `ColorGradient` (`srgb` / `linearSRGB`). Domain only [0, 1]; stops strictly increasing from 0 to 1, literal colours only. `srgb-encoded` is written as an exact SVG gradient; `srgb-linear` as 32 encoded stops per interval with the largest midpoint deviation reported (`gradient-approximation`). |
| `color-gradient-samples` | strip with reference bar and sample ticks | `uniformEndpoints` gives i/(n−1); explicit positions are strictly increasing and must match `sampleCount` (2…256). |
| `direct-color-grid` | row and column keys, cells with labels | Rectangular only; key counts match; keys unique; `null` is a hatched MISSING cell, never black, white or transparent. |
| `color-tone-scale` | horizontal, vertical; equal spacing | Keys are labels, strictly increasing as declared; spacing never implies luminance. |
| `color-hue-wheel` | ring or saturation radius; neutrals in the centre or a separate list; optional HSL guide | HSL of encoded sRGB (CSS Color 4). 0° at the top, clockwise. Achromatic swatches have no hue and are never placed at red. Relations are dashed author annotations ("not a harmony claim"). Swatches without a colour fail. |
| `color-hue-spectrum` | swatch strip, ring, rainbow arc | start in [0, 360), signed span up to 360°; `includeBoth` divides by n−1, `excludeFinal` by n; a full turn with `includeBoth` fails (duplicate seam). Powerless hue (S = 0, L = 0 or 1) fails. Continuous intervals are drawn as 1° bands filled at their midpoints, recorded as `gradient-approximation`. |

Label fields are checked per profile.

## CG03B image palette and CG03C contrast matrix (2026-12-20)

| Profile | Layouts | Notes |
| --- | --- | --- |
| `image-palette` | `imageAbove` (palette strip below), `imageBeside` (palette list); `fit` (whole image, analysed region outlined, the rest dimmed) or `analyzedCrop` | The engine never fetches or decodes files: the context's `images` holds host-bound, oriented sRGB RGBA8 pixels (at most 2^20). `histogramRGB8` counts exact RGB8 keys of the eligible pixels, ranked by count then RGB ascending; at most `maxColors` (1…64), never padded; the rest is a hatched "Not shown" entry with its count. Alpha 0 never counts, pixels below `minimumAlpha` are excluded and hatched in the image. Regions are half-open integer rectangles inside the image. An empty eligible set is `empty-population`. Caption states algorithm, version, region, alpha, eligible, excluded, shown and not shown. |
| | `medianCutRGB8` candidate-1 (pinned) | Split the bucket with the largest population × channel extent (ties: earliest), along the widest channel (ties R, G, B); lower part = shortest prefix holding ≥ half the population, kept to 1…n−1; representative = population-weighted mean rounded half to even; ranked by population then RGB. Counts are cluster populations (`cluster-population` note); the showcase result is cross-checked by an independent script. |
| `color-contrast-matrix` | `pairCards` (≤ 12 pairs), `matrix` (rows foregrounds, columns backgrounds, ≤ 64 pairs) | Metric `wcag22-relative-luminance-contrast` candidate-1: opaque sRGB only, decode threshold 0.04045, (L1 + 0.05)/(L2 + 0.05). Only literal colours are measured; a reference or preview gets no ratio (`no-contrast-ratio`) and a hatched sample. Optional criterion `wcag22-text` AA/AAA × normal/large (4.5/3/7/4.5). Display truncates to two decimals; verdicts compare the exact ratio. Verdicts are words ("Meets"/"Below"), not colours. Footer: no accessibility certification. |

Proportion strips with an `imagePopulation` basis are now re-counted when the image is bound and the basis is `histogramRGB8` candidate-1 over all pixels in sRGB: the denominator must equal the eligible count, every weight the exact frequency of its swatch's RGB8 value, the residual the rest (`population-mismatch` otherwise). An unbound image or another algorithm keeps the `unverified-population` note.

Engine version is now `color-graphics-cg03c.1`. Label fields are checked per profile (`share`, `count`, `position`, `index`, `hue` only where they apply).

## Evidence

- `swift test` (Swift 6.4.2, Linux): 70 tests in 15 suites, including independent codec vectors (all 256 channel values, endpoints, `#1F5287` → 31/82/135), opacity vectors (encoded 0.5 → 128; linear 0.5 → 0.7353570 → 188), strict decoding and reference failures, role/alias/mode cases, frame containment of every element and byte-equal goldens for all 42 Simple/Advanced/Showcase specimens of the fourteen admitted profiles; CG03 adds independent vectors for encoded and linear-light interpolation, HSL forward/inverse, end policies, backwards spans and every negative case listed above; CG03B/C add histogram ties, alpha and region cases, pinned median-cut vectors, population re-counting, and contrast vectors (21:1, 1:1, symmetry, #767676/#777777 on white = 4.54/4.47, truncation at the 4.5 threshold) (`Tests/ColorGraphicsTests/Golden`, refresh with `UPDATE_GOLDEN=1 swift test` and review the diff).
- Visual review of all 42 renders (Chromium). CI (`.github/workflows/cg02.yml`) runs the catalogue validators, Linux tests and renders, and macOS tests plus an iOS Simulator build.

## Open

- Image decoding stays on the host (ICC, orientation, formats); CG04 catalogues and DTCG, CG05 renderer qualification (PDF, real fonts, DiagramKit adapter) and the colour-vision preview.
- Text is measured with Helvetica metrics and written with a Helvetica/Arial stack; real fonts from Swift-Fonts/Swift-Typography wait for the shared font-provider API.
- The scene's neutral sheet colours (ink, rules) are fixed constants; design-token styling of the frame comes with the DiagramKit/DesignTokens integration. Swatch colours themselves are never restyled.

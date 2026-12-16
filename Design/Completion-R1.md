# CG-R1 — Color Graphics completion and reference discovery

2026-12-16 · Source-backed broad/deep review of practical design, brand, colorimetry and token graphics. Conceptual additive catalogue; no Swift implementation, rendering or external catalogue admission. [R0](../Catalogue/R0/README.md) is the original baseline. The active [R1 catalogue](../Catalogue/R1/README.md) has 12 families and 15 semantic profiles with 45 input examples. R0 remains unchanged.

## 1. Scope rule

The project exists to make static color reference graphics easy to regenerate in authored documents, brand guides, moodboards and presentations. Prefer common, useful artifacts over specialist device/colorimetric charts. Color is payload. Derived colors, palette weights, contrast values or hue coordinates may be calculated by **bounded, explicitly selected derivations**, then presented through the same color-native scene system. The derivation is not the renderer. General statistical graphs, arbitrary field encodings, image editor, token graph solver, live UI and full color-management service remain elsewhere. Supplied/precomputed derived data can be admissible independently from algorithm generation.

## 2. Research dispositions

| Established artifact / precedent | R1 placement | Decision and reason |
| --- | --- | --- |
| Color card, named brand swatch, physical color code | color-swatch / color-table | Existing; values and catalog identity separate, qualified preview or unavailable state. |
| Brand color palette, grouped primary/secondary/accent colors | color-palette / color-role-board | Existing; grouping or swatch geometry is a display parameter. |
| Moodboard, photograph + dominant colors (Adobe Color, Canva) | **image-palette** | New: actual source image plus bound extraction recipe/result, crop and color population provenance. |
| Theme extraction (Android Palette, Material Color Utilities) | image-palette derivation | Distinguish exact pixel frequency, quantized population and aesthetic/theme scoring. Not all "dominant" colors are most frequent. No upstream dependency selected. |
| Brand usage/color balance (e.g. Dow guidance and Optos brand color balance) | **color-proportion-strip** | New: explicit weighted appearance in brand guidelines or measured population with common denominator. 60/30/10 is illustrative, never a universal rule. A general pie chart remains chart-engine owned. |
| Discrete, continuous or cyclic multi-hue rainbow | **color-hue-spectrum** | New coordinate-derived sweep whose output can be strip/swatches/ring/rainbow arc. Digital HSL hues, not optical wavelength. Source hue sweep is not ordinary two-stop gradient. |
| Complementary / analogous / triadic / tetradic / split-complementary / monochromatic color schemes (Adobe) | hue-wheel + palette, derivation recipes | Existing profile with explicit generating rule/coordinates, source and annotation; no need new profile for every harmony. |
| Gradient ramp and discrete samples; named interpolation paths (CSS Color) | gradient-bar / gradient-samples | Existing; hue sweep distinct. No implicit gamut/clamping/hue interpolation. |
| Tint/shade/tone families, color atlas pages (Munsell as precedent) | tone-scale / direct-color-grid / palette | Existing show supplied or qualified generated values. Simple HSL lightness/saturation slice may yield direct grid; not a certified Munsell atlas or projection of full color gamut. |
| Foreground/background swatch pair examples, contrast checker (EightShapes, W3C) | **color-contrast-matrix** | New: explicit ordered row/column pair set, pair previews, optional named metric and criterion. Single-pair check/card = same profile. No blanket accessibility verdict. |
| Color-vision simulation palette sheet (Adobe and Machado et al.) | **color-vision-preview** | New, optional later: side-by-side modeled appearance. Not medical diagnosis, not proof of color-blind safety. |
| Color roles and theme modes (Material 3, Carbon, DTCG Resolver contexts), design token reference sheets | color-role-board / color-theme-matrix / color-table | Existing; resolved context inputs, aliases and versioned role IDs. Generic token dependency graph belongs Graph models. |
| Pair color differences, color consistency proofing (CIEDE2000) | Deferred metric extension to pair review | Specialized colorimetry. Use explicit qualified CIELAB conversion/reference conditions; no inferred perceptual equality or arbitrary pass thresholds. |
| Scientific/data colormap catalog, cyclic/ordered/sequential/diverging palettes (ColorBrewer, Crameri) | color-palette / gradient | Reference sheet in Color Graphics; actual data mapping in chart engine. Rainbow as color demonstration distinct from choosing rainbow data scale. |
| Color histograms, feature-space point clouds, ΔE matrices and pixel-location distributions | Statistical/field / optional derived metadata | General analysis stays chart/field engine; image palette board reports finite extracted populations, not a general image analytics suite. |
| CIE chromaticity and gamut polygons/volumes, spectral power plots, ICC/proofing, ink separation, Kelvin/illuminant diagrams | Hold | Color-science-specific, needs physical/model profiles and separate admission. No fake spectrum, no CIE chart from arbitrary RGB hue. |

## 3. Product decisions

Five additive semantic profiles, four new families (image-derived-color, color-usage, color-pair-review, color-vision-preview) and one extension of existing hue-wheel family. Aesthetic variants (horizontal/vertical palettes, rainbow arc, mosaic, different card shape) aren't extra data models. A palette may be extracted from an image, manually authored or generated from a declared hue algorithm. These origins are different provenance, not interchangeable assumptions.

Image Palette Board is the highest-value new vertical slice. Implement bounded local pixel input and exact histogram first; then evaluate deterministic median-cut representative colors for photographs. Population and representative selection/ranking separate. The display is simply image plus swatches, optional shares. Separate precomputed analysis result from request and persist source/crop/algorithm/normalization/scoring. Use full or caller-defined image region independent of presentation geometry; if display shows a different crop, disclose it or constrain to analyzed crop. See [derived inputs](Derived-Inputs-R1.md). No external image licenses or cloud photo extraction required.

Hue Spectrum provides a digital color wheel-derived sweep, optionally a glowing/rainbow-looking arc in documents, generated from explicit HSL model and start/span plus fixed saturation/lightness. Full-turn digital hue closes without a duplicate discrete endpoint. Do not equate magenta-inclusive HSL hue with physical spectral wavelengths. A brand rainbow may instead supply an arbitrary named palette. A gradient across color stops and a fixed-coordinate hue traversal are intentionally distinct.

Contrast matrix and optional vision preview are diagnostic reference graphics. Even if a numerical criterion or model is later qualified, report exact assumptions and preserve textual values. Never declare a whole theme/palette accessible based on a subset of pairs or a simulation alone. Color contrast for text depends on actual background/context and applicable criterion. CVD simulation remains optional and evidence-gated, not a requirement for first release.

## 4. Bibliographic source ledger (reviewed 2026-12-16)

Source links are conceptual evidence only, not pinned datasets, code or licenses. No proprietary UI, image assets, palette libraries or third-party implementations copied. 

- [Adobe Color wheel / extraction and harmonies](https://color.adobe.com/create/color-wheel) and [accessibility preview](https://color.adobe.com/create/color-accessibility).
- [Canva image palette generator](https://www.canva.com/colors/color-palette-generator/).
- [Android Palette](https://developer.android.com/develop/ui/views/graphics/palette-colors), [Material Color Utilities extraction concepts](https://github.com/material-foundation/material-color-utilities/blob/main/concepts/color_extraction.md): population versus scored swatch/theme target; quantization and scoring separate.
- [Median cut quantization retrospective, Celebi and Pérez-Delgado, JOSA A 2026, DOI 10.1364/JOSAA.577058](https://pubmed.ncbi.nlm.nih.gov/41841952/); [ImageMagick quantize option](https://imagemagick.org/script/command-line-options.php#quantize): color-space choice affects reduction. Bibliographic, no source-code import.
- [Dow Brand Guide 2025, Color Balance](https://brand.dow.com/content/dam/corp/documents/brand/dow-brand-guide-oct2025.pdf#page=31), [Optos Brand Guidelines, Color Balance](https://www.optos.com/globalassets/public/optos/media-portal/optos-brand-guideline-2025.pdf#page=38): examples of authored brand color share/balance graphics, not templates or mandate.
- [CSS Color Level 4 hue interpolation](https://www.w3.org/TR/2026/CRD-css-color-4-20260227/#hue-interpolation): named hue path policies (dated reference).
- [Contrast Grid](https://contrast-grid.eightshapes.com/) and [WCAG 2.2 Understanding Contrast Minimum](https://www.w3.org/WAI/WCAG22/Understanding/contrast-minimum.html): foreground/background grid and contextual text criterion.
- [Machado, Oliveira, Fernandes 2009, DOI 10.1109/TVCG.2009.113](https://pubmed.ncbi.nlm.nih.gov/19834201/): candidate CVD model reference, no implementation/license admission.
- [Munsell color history](https://munsell.com/wp-content/uploads/2011/03/munsell-color-history-dorothy-nickerson.pdf): hue/value/chroma distinction; no proprietary color-book reproduction.
- [ISO/CIE 11664-6:2022](https://www.iso.org/standard/82662.html): CIEDE2000 reference description; no acquisition or implementation of standard claimed.
- [DTCG Resolver Module 2025.10](https://www.designtokens.org/tr/2025.10/resolver/): input-selected contexts/modes; Community Group report, not W3C Recommendation.
- [Scientific colour maps overview](https://s-ink.org/scientific-colour-maps): ordered/cyclic/diverging scale considerations. No color maps copied.

R0 source catalog/role research remains relevant; see [Color catalogues](Color-Catalogues.md).

## 5. Result

Active R1: 15 profiles, 45 declared specimen inputs (15 per tier). No admission of code, external libraries, additional color catalogs, real photograph inputs, ICC transforms, contrast/CVD algorithms or actual visual outputs. An original three-fixture synthetic RGBA8 pixel bank enables bounded independent reference checks for exact frequency/population only. The new implementation waves in [Qualification R1](Qualification-R1.md) are planned, not executed.

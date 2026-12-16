# CG-R1 — Completed candidate Color Graphics catalogue

2026-12-16 · Design completion pass. [CG-R0](../R0/README.md) remains immutable. One semantic model, **12 families, 15 profiles**; 45 original declaration specimens (three tiers each), of which 30 R0 declarations are unchanged. No implemented engine or rendered specimen implied.

| Family | Profile | Semantic input | Planned wave |
| --- | --- | --- | --- |
| swatch | Color Swatch (`color-swatch`) | Color + optional Swatch metadata | CG02 |
| palette | Color Palette (`color-palette`) | List<Color> / ordered/keyed Swatch records | CG02 |
| color-gradient | Gradient Bar (`color-gradient-bar`) | Gradient stops, interpolation and parameter domain | CG03 |
| color-gradient | Gradient Samples (`color-gradient-samples`) | Gradient + sampling count and position rule | CG03 |
| color-grid | Direct Color Grid (`direct-color-grid`) | Matrix<Color> plus optional row/column keys | CG03 |
| color-tone-scale | Tone Scale (`color-tone-scale`) | ToneScale (family ID, ordered index/value records) | CG03 |
| color-hue-wheel | Hue Wheel (`color-hue-wheel`) | HueWheel content, coordinate model, hue policy | CG03 |
| color-table | Color Table (`color-table`) | List<Swatch> / CatalogEntry records | CG02 |
| color-role-system | Color Role Board (`color-role-board`) | RoleSchema + RoleBindings + theme/mode | CG02 |
| color-role-system | Color Theme Matrix (`color-theme-matrix`) | RoleSchema + keyed mode-to-RoleBindings | CG02 |
| image-derived-color | Image Palette Board (`image-palette`) | ImageRef + PaletteExtractionSpec or precomputed result bound to image identity | CG03B |
| color-usage | Color Proportion Strip (`color-proportion-strip`) | Ordered swatch/share records with checked common denominator and basis | CG02B |
| color-hue-wheel | Hue Spectrum / Rainbow (`color-hue-spectrum`) | HueSweep (coordinate model, start, signed span, saturation/lightness, sampling) | CG03 |
| color-pair-review | Contrast Pair Matrix (`color-contrast-matrix`) | Ordered foreground/background swatches, compositing context, metric and optional criterion | CG03C |
| color-vision-preview | Color-Vision Preview (`color-vision-preview`) | Ordered swatches, model/version/severity and output policy or precomputed bound comparisons | CG05-optional |

New profiles:
- Image Palette Board — analysis and image-context display; independent extraction and representation.
- Color Proportion Strip — explicit measured or authored color shares, never a hidden normalization.
- Hue Spectrum / Rainbow — declared digital hue sweep, with strip/swatch/ring or arc layouts, not physical wavelengths.
- Contrast Pair Matrix — one or many ordered foreground/background pairs and named metric context.
- Color-Vision Preview — optional later simulation proof sheet, not a medical or accessibility verdict.

Complementary/triadic rules, tint/shade/tone grid presets, accessibility pair previews and token documentation reuse existing projections or the new derivation contracts rather than inventing further profile IDs. General numerical histograms, charts, layouts and token-dependency graphs stay in their respective engines. See [completion audit](../../Design/Completion-R1.md) and [derived input contracts](../../Design/Derived-Inputs-R1.md).

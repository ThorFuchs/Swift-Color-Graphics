# CG-R0 — Semantic specimen classification

One semantic data model: **color-design**. Eight families, ten conceptual profiles. Each profile is a semantic projection, not a layout variant or separate renderer. This is classification, not actual engine support.

| Family | Profile | Semantic input | Wave |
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

[profiles.json](profiles.json) contains stable candidate IDs, intent, tagged input kind, properties, required checks and planned wave. [Examples/Catalog](../../Examples/Catalog/README.md) contains 30 input specimens (10 Simple, 10 Advanced, 10 Showcase). Distinguish the prior eight Color-native chart/table profiles from the two role-system additions; no schema or package API frozen. Color as mark paint/encoding is outside this semantic model. Gamut diagrams and advanced color management remain deferred.

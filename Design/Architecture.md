# CG-R0 — Native Color Graphics architecture

Date: 2026-12-16. Status: design proposal; no executable Swift surface, rendered specimen or color-resource admission. This is the standalone Color Graphics design aligned with the established color-native visualization ontology; eight recovered profiles plus two design-system profiles.

## 1. Product and ownership

Color Graphics presents **Color as semantic data**. A discrete palette already contains colors; a direct grid already has one Color per cell; a gradient defines a color-valued path. A role board visualizes explicit semantic color assignments. This is distinct from a quantitative heatmap, statistical scale, choropleth or graph styling, where color is the encoding of another value. Consumers may reuse a resolved palette as an encoding, but this engine does not define the other chart's value-to-color scale. A composite brand reference page may embed multiple Color Graphics views without turning into a generic document or Story engine.

| Decision | Candidate direction |
| --- | --- |
| CG-D01 | Reuse a shared Color/Paint representation and codec when qualified. Do not fork foundational Color equality, connection space or identity in this package. |
| CG-D02 | Color value is separate from swatch name, catalog designation, ID, role, source encoding and opacity/paint. |
| CG-D03 | Initial display profile explicitly sRGB; source values retain encoding and provenance. Out-of-gamut, unsupported or licensed/unavailable colors are explicit states, never silently approximated. |
| CG-D04 | Ordered, keyed and matrix inputs express semantic structure. No total order on Color itself. A gradient is an explicit path through color coordinates, not a generic interval of Color. |
| CG-D05 | One immutable ColorSpec and passive resolved graphic scene; presets/layouts refine a common projection surface. No chart engine per vendor. |
| CG-D06 | Exact named catalog/role-schema versions; aliases, missing values, rights and provenance have explicit diagnostics. No network/render-time catalog lookup. |
| CG-D07 | Semantic role assignments and modes are caller data. A display of a Material-style or Carbon-style board is not design-system conformance, automatic generation or accessibility certification. |
| CG-D08 | Native static vector-first rendering; share typography/geometry/artwork components where compatibility is proven; no required JavaScript. |
| CG-D09 | No interactive palette picker/editor, arbitrary chart statistics, full ICC/spot-ink/spectral proofing or 3D gamut diagrams in v1. |

## 2. Primary ontology

Color itself is not a named swatch, a role, a source code or a device-output color. A CSS hex is an encoding of an sRGB value, not universal Color identity. An author may assign the same color to different named swatches, and the same lexical name can refer to different namespace/version entries. Preserve both records. Color equality and perceptual difference are not interchangeable. Do not automatically sort colors, guess names, or assign a nearest Pantone ID. Preserve an exact source coordinate system; do not strip alpha/metadata on import. PaintPreview separates Color from coverage/opacity and backdrop; an opaque physical spot reference has no RGB equivalence unless separately documented.

See [typed declaration contract](Declarations.md) for the concrete candidate data types and profile-specific inputs, [catalogue](../Catalogue/R0/profiles.json) for the model/family/profile classification, and [catalogue policy](Color-Catalogues.md) for source handling.

## 3. Native pipeline

```text
Caller-supplied values, immutable catalogs and role schemas
 -> decode / type-check / validate exact references
 -> resolve actual colors and explicit previews (or unavailable states)
 -> normalize ColorRequest to ColorSpec
 -> validate profile input and semantic order/relationships
 -> derive gradient samples or hue coordinates if qualified
 -> resolve frame, measured labels, layout and output-color policy
 -> immutable resolved scene + diagnostics + provenance receipt
 -> SVG / native / shared artwork adapter
```

No automatic fetch, profile installation or hidden conversion. A documented source encoding and output profile are part of the receipt. An sRGB renderer cannot imply it reproduces a physical ink or arbitrary wider gamut. Unsupported conversions fail or render an explicitly marked available preview according to author policy; source values remain unchanged. Preserve source/label identity in resolved scene metadata and textual alternatives, not only colored pixels. Measurement, font shaping, ordering, line/shape geometry and renderer adapters should be reused from shared graphics infrastructure once qualified rather than reimplemented per specimen.

The scene uses typed rectangles, paths, line work, labels and explicit gradient paint or bounded discrete approximation with a recorded model. Do not delegate an unsupported gradient model to whatever browser or PDF renderer happens to do. Layouts (card, strip, grids, tables, circles) are presentation policies over the same color-domain values. Multiple child graphics can be laid out by a containing document; not a new general page editor.

## 4. Proposed package boundaries

Illustrative SwiftPM targets, open until existing shared Color/Paint and layout/graphics dependency compatibility has been reviewed:

| Target responsibility | Scope |
| --- | --- |
| ColorGraphicsCore | Lightweight typed declarations, swatch/catalog/role metadata, bounded typed errors; use shared foundational color representation via adapter. |
| ColorGraphicsCatalog | Versioned read-only catalog resolution and project-local catalogs/role schemas; optional standard/resource integration, no required commercial data. |
| ColorGraphics | Profile selection, normalized spec, explicit projection/gradient policy, scene layout and label construction. |
| ColorGraphicsSVG | Render the resolved scene; downstream PDF/PNG via qualified shared artwork path. |

A small native implementation may consolidate these targets if separation does not justify added package overhead. No committed Package.swift or source modules in CG-R0. Keep native core independent of AppKit/SwiftUI and consumer editor state where feasible; determine platform/toolchain support from tests. The package uses the existing Apache-2.0 project license; specific vendor sources require separate rights review even if their schema is publicly described.

## 5. Profile selection

One semantic model, **color-design**, eight families and ten profiles. [Catalogue R0](../Catalogue/R0/README.md) establishes stable candidate identifiers aligned with the master classification. Simple/Advanced/Showcase are evidence tiers, not additional data models or profiles. A landscape or square Swatch is the same profile. A color harmony is a wheel annotation/generation result, not a new fundamental family. A project-specific brand sheet can embed palette and role board in one page but the contained projections retain their own contracts.

An explicit reference can be shown textually without a digital preview. Missing values are not white, gray, transparent, zero, or a guessed color. Use an unmistakable unavailable marker with text; this also applies to absent grid cells and absent role assignments. Visual-only swatches must provide selectable/accessible metadata in qualified exports where supported; no visual conformance claim without evidence.

## 6. Success

First implementation gate: render an original named static Swatch, ordered palette, ColorTable and aligned role assignment board with deterministic text/geometry and source metadata, without any commercial catalog dependency. Add theme matrix, gradients, direct grid, tone scale and HSL hue-wheel in bounded waves. Exact catalog resources and wider-color conversion can follow. See [qualification plan](Qualification.md).

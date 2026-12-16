# CG-R0 — Color catalogues and design-system resource policy

2026-12-16 · Design intake only. Public source descriptions are bibliographic references, not admitted color resources, data locks or automatically redistributable assets. No vendor palettes, licensed commercial libraries, algorithms or components are included.

## 1. Identity and resolution

Namespace + exact edition + entry ID (and material/process conditions if applicable) locates a catalog entry. Friendly name is display metadata. Color catalog reference and digital representation are different records; a user's brand namespace does not collide with CSS or a vendor catalog. Preserve separate source code/profile and resolved value. Aliases may resolve to the same value without changing name identity. Immutable snapshot/manifest should include source authority, exact upstream version, hash, importer version, license/rights disposition, raw encoding, entry keys and coverage, normalized records, exclusions and resolution receipt. No hardcoded "latest" version; an update is a reviewed lock change, not automatic alteration of existing artwork.

| Resource class | Candidate source | Proposed use |
| --- | --- | --- |
| First-party author input | Local swatches, palettes, role schemas and mode bindings | Always first-class; no catalog dependency, explicit IDs and provenance. |
| Standard digital named colors | CSS Color named colors, sRGB hexadecimal and RGB/HSL notation | First finite standard-catalog candidate; pin specification revision, qualify extraction/table/encoding and rights. |
| Visualization palettes | ColorBrewer | Named qualitative, sequential and diverging collections; preserve original cardinality and order. Explicit color-to-data scales remain external. |
| Tonal palettes | Tailwind CSS, Open Color | Named hue families and indexed steps; extract only admitted pinned source, preserve source encoding (Tailwind current docs include OKLCH) and distinguish conversion from approximation. |
| Semantic role schemas | Material Design 3 | Versioned groups and role names such as primary, secondary, tertiary, error, surface and outline, containers and on-role pairings. Visualize caller-resolved assignments without duplicating vendor UI or promising conformity. |
| Algorithmic generation | Material Color Utilities | Optional independent version-pinned HCT/tonal scheme generation later after source/license/algorithm audit. Not needed to render supplied roles; do not make approximate HSL generation appear to be official Material behavior. |
| Multi-theme token system | IBM Carbon | Role schema and stable semantic token identities across themes; versioned mappings from tokens to concrete color values, caller-supplied or admitted. |
| Interchange | Design Tokens Community Group Format and Color Modules (2025.10) | Candidate import/export adapter; typed color values and token references, bounded alias resolution, exact supported versions. Community Group report, not W3C Recommendation; no conformance claim without tests. |
| Commercial physical/process catalog | Pantone and similar systems including potential RAL providers | Exact external reference + conditions, separately qualified preview if supplied by authorized data source. No bulk proprietary library in repository/runtime by default. Review actual terms before any integration/redistribution. |

Pantone-like designations should retain exact catalog edition, entry and substrate/process designation where meaningful (e.g. coated/uncoated). A screen sRGB approximation and a process CMYK build are not complete physical ink identities; reference missing preview remains a named unavailable swatch, not guessed nearest color. No unlicensed data retrieval or redistribution. Example corpus uses only synthetic author colors/fictional catalog ID, not actual commercial catalog values.

## 2. Distribution

Initially code + author/input values only. Evaluate an optional compact finite standards resource target after CSS table lock, field mapping and rights review. Additional versioned palette/schema packs can be independent and selected by integrator or bound as local data in a consuming application; no requirement that default package ship every named color. Keep resolution offline and read-only; any user-authorized acquisition or entitlement belongs outside render path. A package checkout may contain admitted resource manifests but no raw archives unless specifically approved and justified. Do not fetch a vendor CDN from SwiftPM build or when rendering a document.

## 3. Source reference ledger

The following sources inform candidate design, not an exact data inventory. Source editions, revisions, field coverage, transformation behavior, licenses and output are not yet qualified. Where a system's docs change, re-review and pin exact source before implementation.

- [CSS Color Module Level 4](https://www.w3.org/TR/css-color-4/) — named colors/explicit color encodings.
- [ColorBrewer scheme types](https://colorbrewer2.org/learnmore/schemes.html) — qualitative, sequential and diverging palettes.
- [Tailwind colors](https://tailwindcss.com/docs/colors) — named families and tone indices.
- [Open Color](https://yeun.github.io/open-color/) — candidate palette source, exact release/rights pending.
- [Material Design 3 color roles](https://m3.material.io/styles/color/the-color-system/) and [Material Color Utilities](https://github.com/material-foundation/material-color-utilities) — roles vs generators; pin separately.
- [IBM Carbon color tokens](https://www.carbondesignsystem.com/building-blocks/foundations/color/overview) — semantic token roles and themes.
- [Design Tokens Color Module 2025.10](https://www.designtokens.org/TR/2025.10/color/) and [Format Module](https://www.designtokens.org/tr/2025.10/format/) — candidate interchange.
- [Pantone Connect license options](https://support.pantone.com/en/which-pantone-connect-license-is-best-for-me) and [color data](https://support.pantone.com/en/finding-cmyk-values-in-pantone-connect) — commercial reference context; not a redistribution license.

No license compatibility or rights are presumed for catalog data simply because an official documentation website is public.

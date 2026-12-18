# Swift-Color-Graphics

Native, offline-first static Color Graphics for documents, design guidelines, brand presentations and publications.

**Status: CG-R1 design completion baseline (2026-12-16).** This repository contains a conceptual architecture and illustrative input catalogue, not an implemented Swift package, renderer, color management system or admitted data distribution.

Color is the subject of the visualization: swatches, palettes, continuous gradients and sampled gradients, direct color grids, explicit tone scales, hue wheels, color tables, semantic color-role boards and theme matrices, image palette boards, explicit color-proportion strips, digital hue spectra, contrast pair matrices and optional color-vision previews. Unlike a statistical color scale, the input already identifies colors or explicit color relations. Use one compositional renderer, not one engine per visualization or color vendor.

## Start here

- [Architecture](Design/Architecture.md) — ontology, product boundaries, native pipeline and ownership.
- [Inputs and declaration surface](Design/Declarations.md) — typed values, references, profile-specific inputs and request properties.
- [Catalogues and design systems](Design/Color-Catalogues.md) — CSS, open palettes, named role schemas, project-local and licensed catalogs; source/version/rights policy.
- [CG-R1 completion and external precedent review](Design/Completion-R1.md) · [extended derived input contracts](Design/Derived-Inputs-R1.md).
- [Active R1 specimen catalogue](Catalogue/R1/README.md) · [machine-readable profiles](Catalogue/R1/profiles.json) — one semantic model, 12 families, 15 conceptual profiles.
- [R1 example catalogue](Examples/Catalog/R1/README.md) · [45 illustrative declarations](Examples/Catalog/R1/specimens.json) — Simple, Advanced and Showcase for every profile; three tiny synthetic pixel fixtures.
- [R1 implementation waves](Design/Qualification-R1.md) · [metadata and reference validation receipt](Reports/CG-R1/validation.json).
- Historical baseline: [R0 profiles](Catalogue/R0/profiles.json), [R0 declarations](Examples/Catalog/specimens.json), [R0 qualification](Design/Qualification.md). R0 preserved unchanged.

Validate catalogue structure and the bounded declared-input checks (Python 3, standard library only):

```sh
python3 tools/validate_catalog_r1.py
```

This does not build Swift, render SVG, verify physical color fidelity, certify accessibility or admit any external palette/catalogue. The bounded R1 checker additionally runs R0 and checks exact histogram/population reference counts on tiny synthetic fixtures, not a production image quantizer. All specimen colors, images and role schemas in the examples are original fictional author inputs. Actual design-system specifications, licenses, exact source versions and any optional integration remain to be qualified.

## Scope

Static vector-first reference graphics; no interactive picker, CSS/design editor, general dashboard, spectral/spot-ink calculation, gamut-volume visualization or full ICC proofing engine. Initial digital presentation uses an explicitly tagged sRGB profile; preserving source color identity and diagnosing unresolved or unsupported colors is more important than silently approximating them. Color and Paint remain separate; no new foundational color identity is established here.

License: Apache 2.0 (see [LICENSE](LICENSE)). External systems are documentary references only; no third-party commercial color libraries, palettes or generator code are bundled.

## Swift package

`ColorGraphics` is the Swift package of this engine. Like every engine it sits above
[Swift-DiagramKit](https://github.com/ThorFuchs/Swift-DiagramKit):

```
Swift-Fonts → Swift-Typography ─┐
              Swift-Color ──────┴→ Swift-DesignTokens → Swift-DiagramKit → engines → Swift-Diagrams
```

The package is a scaffold so far; the engine code follows.

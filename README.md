# Swift-Color-Graphics

Native, offline-first static Color Graphics for documents, design guidelines, brand presentations and publications.

**Status: CG-R0 design baseline (2026-12-16).** This repository contains a conceptual architecture and illustrative input catalogue, not an implemented Swift package, renderer, color management system or admitted data distribution.

Color is the subject of the visualization: swatches, palettes, continuous gradients and sampled gradients, direct color grids, explicit tone scales, hue wheels, color tables, semantic color-role boards and theme matrices. Unlike a statistical color scale, the input already identifies colors or explicit color relations. Use one compositional renderer, not one engine per visualization or color vendor.

## Start here

- [Architecture](Design/Architecture.md) — ontology, product boundaries, native pipeline and ownership.
- [Inputs and declaration surface](Design/Declarations.md) — typed values, references, profile-specific inputs and request properties.
- [Catalogues and design systems](Design/Color-Catalogues.md) — CSS, open palettes, named role schemas, project-local and licensed catalogs; source/version/rights policy.
- [R0 specimen catalogue](Catalogue/R0/README.md) · [machine-readable profiles](Catalogue/R0/profiles.json) — one semantic model, eight families, ten conceptual profiles.
- [Example catalogue](Examples/Catalog/README.md) · [30 illustrative declarations](Examples/Catalog/specimens.json) — Simple, Advanced and Showcase for each profile.
- [Qualification and implementation waves](Design/Qualification.md) · [metadata validation receipt](Reports/CG-R0/validation.json).

Validate catalogue structure and the bounded declared-input checks (Python 3, standard library only):

```sh
python3 tools/validate_catalog.py
```

This does not build Swift, render SVG, verify physical color fidelity, certify accessibility or admit any external palette/catalogue. All specimen colors and role schemas in the examples are original fictional author inputs. Actual design-system specifications, licenses, exact source versions and any optional integration remain to be qualified.

## Scope

Static vector-first reference graphics; no interactive picker, CSS/design editor, general dashboard, spectral/spot-ink calculation, gamut-volume visualization or full ICC proofing engine. Initial digital presentation uses an explicitly tagged sRGB profile; preserving source color identity and diagnosing unresolved or unsupported colors is more important than silently approximating them. Color and Paint remain separate; no new foundational color identity is established here.

License: Apache 2.0 (see [LICENSE](LICENSE)). External systems are documentary references only; no third-party commercial color libraries, palettes or generator code are bundled.

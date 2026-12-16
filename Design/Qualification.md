# CG-R0 — Implementation waves and qualification

Date: 2026-12-16 · Draft engineering plan. All waves after CG-R0 remain unimplemented; CG-R0 validates metadata and selected input consistency only.

| Wave | Deliverables | Evidence gate |
| --- | --- | --- |
| CG01 Foundation | Audit shared Color/Paint/layout/artwork owners; choose minimal SwiftPM boundaries, typed ColorRequest/ColorSpec, swatch/reference/ordered collection/role models, explicit sRGB codec and diagnostics. | Compile/test supported Swift platforms; independent endpoint/channel/hex and opacity/backdrop vectors, ID uniqueness and missing/reference failures; no new canonical equality claim. |
| CG02 Core projections | Native Swatch, Palette, ColorTable, RoleBoard and ThemeMatrix, common measured layout/scene and SVG adapter. | Actual Simple/Advanced/Showcase renders for each admitted profile. Stable ordering and identity, groups, repeated values, unavailable swatch, required/optional role, mode alignment, alias cycles, textual metadata, deterministic scene/SVG and visual inspection. |
| CG03 Color path and coordinates | GradientBar, GradientSamples, DirectColorGrid, ToneScale and HSL HueWheel. | Explicit color interpolation models vs independent numeric vectors; exact sample count/stops; cell/index/missing integrity; neutral handling, wraparound and marker geometry; qualified vector gradience or recorded finite approximation. |
| CG04 Catalogue and role schemas | Exact CSS named colors intake, project-local catalogs; selected open palette/role schemas; optional DTCG import/export after rights and source qualification. | Pinned manifests and source hashes, namespace/ID/version coverage, deterministic import, source color profiles and reproducible previews, missing resource/rights diagnostics; no full commercial catalog by default. |
| CG05 Rendering qualification / integration | Measured fonts and output units, native/SVG/PDF pathway where feasible, accessibility metadata and bounded resource use, registry/gallery integration only after contracts admitted. | Builds/tests on declared support matrix, deterministic SVG and declared raster tolerances across profiles, visual atlas, real consumer builds, malformed input/resource-limit tests, release notes and notices. |

## Required design and validation distinctions

1. **Declared specimen:** input request stored and syntax/bounded metadata checked.
2. **Resolved specimen:** actual implementation validates source, input, projection/layout and returns deterministic scene.
3. **Rendered specimen:** scene exported with explicit output color and font policy.
4. **Qualified specimen:** independent numeric/semantic assertions and visual review pass; source/version/rights and actual platform matrix documented. No promotion on screenshot appearance alone.

CG-R0 catalog contains 30 original illustrative input cases, all three tiers of ten profiles. The validator checks profile/family coverage, identity uniqueness, decoded example components, closed reference sets, role aliases and required bindings, explicit ordering, grid dimensions, gradient stops and finite sample-count/position contract, wheel/neutral options, frame and basic property names. It is not a full schema evaluator, Swift API, actual color math, contrast evaluator, color management proof or renderer. Incomplete role/example reference cases deliberately declare annotated missing-state behavior, not a PASS of unavailable data.

Negative fixtures for future executable work: nonfinite/out-of-range components; duplicate ID/unknown version; ambiguous name and unresolved catalog; unavailable proprietary data; missing/differently encoded preview; wrong geometry/layout units; explicit alias cycle; invalid role/version or mixed schema across themes; required missing strict vs annotate; ragged grid; duplicate tone keys; no implicit color sort; invalid stops/interpolation/sample count or positions; achromatic hue and seam; unsupported output/gamut; out-of-bounds labels; no unbounded recursion/large inputs; no renderer-side networking. Bound frame, collection size, sample count, alias chain, output complexity and memory before production admission.

## Deliberate deferrals

No interactive palette editor, color picker, 3D gamut diagrams, spectral/physical ink simulation, camera/device calibration, complete ICC profile implementation, or universal color naming. No automatic perceptual harmony or official Material color generation in baseline. A pair preview is not an accessibility certificate; if contrast metrics are added, qualify compositing, profile, formula, context, thresholds and reporting independently. Do not add a package dependency or third-party color dataset without exact compatibility and license/rights review.

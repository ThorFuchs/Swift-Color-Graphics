# CG-R0 — Candidate declaration surface

Date: 2026-12-16 · Draft. Native types and wire names below are proposed, not frozen or implemented. The [example corpus](../Examples/Catalog/specimens.json) is documentation input, not a contract-tested renderer.

## 1. Values and bound inputs

| Type | Properties / semantics |
| --- | --- |
| Color | tagged coordinate representation; first admitted candidate sRGB, exactly three finite components in [0,1]. Preserve raw source encoding/provenance independently. Other spaces require explicit qualified conversion; do not define foundational equality here. |
| Swatch | scoped unique id, optional name, literal Color or exact CatalogRef, optional separately identified preview, source/provenance metadata. Literal identity independent of name; duplicate values allowed. |
| CatalogRef | namespace, exact edition, entryID, optional conditions (substrate/process). If unavailable, keep reference and explicit resolution state; do not fabricate preview. |
| ColorCatalog | namespace/edition, authority, entries, version/source lock, rights, resolution status. Caller-bound offline data. |
| PaintPreview | Color + opacity in [0,1] + backdrop; not Color itself. Separate feature for later qualification. |
| Palette | ordered sequence of swatch references, or keyed records plus declared ordering; optional groups covering list. Repeated values are permitted. |
| Gradient | strict increasing stops including 0 and 1, each a resolved swatch; source domain [0,1]; explicit interpolation srgb-encoded or srgb-linear initially. No hidden interpolation or silently replaced source color. |
| ColorGrid | rectangular cell matrix of swatch refs or explicit missing; row and column keys. Display supplied colors directly. |
| ToneScale | family ID, ordered unique index/value records, declared index meaning. Color itself is not ordinal. |
| HueWheel | finite swatch references, optional relations with named endpoints and annotation, declared coordinate system. |
| RoleSchema | ID/version/authority; unique role IDs, labels, groups, required flag; optional foreground/background pair relations. |
| RoleBindings | mode ID + exact schema ID/version; role to swatch reference or alias to another role in the same mode. Explicit missing semantics, bounded resolution and cycles fail. |
| ColorRequest | schemaVersion, profile ID, tagged input, frame, profile-specific parameters, runtime-bound swatches/catalogs and schema/modes. |
| ColorSpec | Complete resolved and validated form with any effective defaults; profile semantics stable regardless of layout. |
| ResolvedColorGraphic | immutable resolved scene, per-element IDs/metadata, source/renderer version/output encoding, diagnostics and receipt. |

The initial example envelope contains named swatches, roleSchemas and roleModes once plus many requests referencing them. It is an illustrative fixture container, not the public input package format; a caller may bind its own records or provide one native value. Colors are supplied as normalized sRGB components and original hex where applicable. Exact source reference vs preview state is separate; in examples fictional unresolved catalog entries have no literal or preview value. Production validation and canonical codec versioning are future work.

## 2. Request surface

```json
{
  "schemaVersion": 1,
  "profile": "color-swatch",
  "input": { "kind": "swatch", "swatch": "ocean" },
  "frame": { "width": 320, "height": 240, "unit": "pt", "padding": 24 },
  "parameters": { "labelFields": ["name", "hex"] }
}
```

Shared frame: positive finite width/height, unit pt or px, nonnegative padding leaving positive content area. Labels select textual metadata; absent encoded coordinates, name or ID remain explicit, never substitute imprecise data. Widths/fonts/strokes in frame units, not geographic/physical ink dimensions. A future native builder and document language resolve into the same validated request, not alternative semantics. No arbitrary expressions or network references.

| Profile | Tagged input kind | Profile-specific inputs / parameters |
| --- | --- | --- |
| color-swatch | swatch | swatch ID; labelFields, chipShape, optional qualified opacityPreview |
| color-palette | palette | ordered swatches, optional covering groups; layout strip/grid/groups, labelFields, explicit order/key context |
| color-gradient-bar | gradient | domain, stops, interpolation; orientation, showStops, parameterTicks |
| color-gradient-samples | gradient (same path) | sampleCount >=2, sampleRule uniformEndpoints or explicit ordered positions in [0,1], labelFields/orientation |
| direct-color-grid | grid | cells, rowKeys, columnKeys, missingCellStyle, labelFields; missing is not white/transparency |
| color-tone-scale | toneScale | family, indexMeaning, ordered steps; orientation/index labels |
| color-hue-wheel | hueWheel | swatches, optional endpoint relations; model hsl-srgb, radialPolicy constantRing/saturation, neutralPolicy center/separateList, hueGuide, labelFields |
| color-table | colorTable | ordered swatch IDs; explicit columns, pageSize, optional explicit sorting/order |
| color-role-board | roleBoard | schemaID, modeID; missingPolicy strict/annotate, group/role order, showPairs, labelFields |
| color-theme-matrix | themeMatrix | schemaID and ordered modeIDs; same schema version for every mode, role order, missingPolicy, labelFields |

Common renderer concerns: scale the frame, preserve actual swatch color, use contrasting boundary/optional unknown marker, typography/layout tokens, explicit output profile and text metadata. Unknown fields/enum, duplicate IDs and invalid dimensions should be rejected by future parser; CG-R0 validator only covers bounded declared examples, not public schema conformance.

## 3. Gradient and coordinate projection semantics

A continuous bar and discrete samples are separate profiles. Same stops/path, different semantic output. For uniform endpoints, count n yields exactly n positions i/(n-1). Explicit positions ordered and unique, count agrees. Linear-light interpolation decodes sRGB transfer functions, interpolates in linear components, encodes to sRGB; encoded interpolation is a different deliberate path. No assumption of equal perceptual steps or valid interpolation through unrelated spaces. Exact stops and numeric tolerances require executable qualification before render admission. The v1 finite profile does not admit multiple same-position stops/discontinuity, arbitrary custom code or implicit hue-path choices.

Initially hue wheel uses HSL coordinate transformation of admitted sRGB colors, not perceptual uniformity or a physically complete gamut. Hue determines angle; radius constant ring or declared saturation. Undefined/achromatic hue requires explicit center or separate list; never project neutral to red. Stable IDs identify optional annotation endpoints. Complementary/analogous/triadic/tetradic generation, if implemented later, must be an explicit algorithm using a named coordinate model and output policy, not magically inferred from proximity. A guide wheel can be generated within the declared HSL coordinate model, not treated as an externally sourced swatch palette.

## 4. Role-based design systems

A role schema describes what named colors mean; it does not prescribe one brand value. A role board renders a group's explicit assignments; a theme matrix aligns the same IDs in multiple modes. Role aliases refer to another declared role inside a selected mode; resolve deterministically, detect cycles and missing targets. Unknown role is error. Missing required role is error in strict mode and a labeled unavailable state in annotate mode. Missing optional role remains visible or omitted only by explicit presentation policy. Foreground/background pair relationships refer to declared role IDs; static pair previews are not proof of contrast or design-system conformity.

Illustrative input:
```json
{
  "id": "brand-light",
  "schemaID": "brand",
  "schemaVersion": 1,
  "bindings": {
    "primary": { "swatch": "ocean" },
    "onPrimary": { "swatch": "white" },
    "secondary": { "swatch": "forest" },
    "accent": { "aliasRole": "secondary" }
  }
}
```

This fragment is illustrative (not complete for the full brand schema). The 30 requests include full and explicitly incomplete bindings. Actual Material/Carbon role schemas must be imported under exact version/rights/mapping constraints; the fictional author-defined schema is not a claim of compatibility.

## 5. Native usage intent (not compile-ready)

```swift
let request = ColorRequest(
    profile: .colorSwatch,
    input: .swatch(id: "ocean"),
    frame: .init(width: 320, height: 240, unit: .pt, padding: 24),
    labels: [.name, .hex]
)
let resolved = try engine.resolve(request, in: boundColorContext)
let svg = try svgRenderer.render(resolved.scene)
```

Versioned inputs and runtime context remain separate. Resolved graphics cannot overwrite source swatches. Diagnostics include unknown/incompatible reference, unavailable preview, invalid component range, unsupported conversion/output, missing/duplicate role, alias cycle, invalid gradient/count/positions, unequal grid rows, undefined hue policy and unsupported presentation combination. Export receipts retain canonical input/renderer/layout/encoding versions and font profile where applicable. No raster or SVG fixture counts are claimed by this design.

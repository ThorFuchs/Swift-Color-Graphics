# Colour catalogues (CG04)

A catalogue is finite, versioned, offline data that a caller binds into a `ColorContext` (`catalogs`). A swatch's `catalogRef` (namespace, edition, entry) resolves only against the catalogue with exactly that namespace and edition; another edition is never substituted (`catalog-edition-mismatch` warning, drawn as unavailable). An entry the bound catalogue lacks is an error (`unknown-catalog-entry`).

## Wire form

```json
{
  "namespace": "css-named-color", "edition": "css-color-4",
  "title": "…", "authority": "W3C",
  "entryKind": "definition",
  "lock": {"importer": "…", "sources": [{"name": "…", "version": "8.8.4", "integrity": "sha512-…", "use": "names"}]},
  "rights": {"disposition": "admitted", "license": "…", "note": "…"},
  "exclusions": [{"entryID": "transparent", "reason": "not an opaque colour"}],
  "entries": [{"entryID": "aliceblue", "hex": "#F0F8FF"}]
}
```

- `entryKind`: `definition` when the value *is* the entry (drawn as a colour, measured by contrast) or `preview` when it only previews a physical or external colour (dashed PREVIEW chip, no contrast ratio).
- `lock.sources`: at least one, each with an exact version (never `latest`) and an integrity (`missing-provenance` otherwise).
- `rights.disposition`: `admitted` or `referenceOnly`; a reference-only catalogue carries identities only, no values (`rights-not-admitted`).
- Entries carry `hex` or `color` (`{"space": "srgb", "components": […]}`) or nothing; IDs are unique.

## Built in: `css-named-color` / `css-color-4`

148 CSS Color 4 named colours (`transparent`, `currentcolor` and system colours excluded; `gray`/`grey` and the other spelling pairs stay separate entries with equal values). Imported deterministically by `tools/import_css_named_colors.py` from two pinned npm tarballs: names from W3C webref `@webref/css` 8.8.4 (`<named-color>` of css-color-4), values from `color-name` 2.1.1 (MIT). The importer fails if the two name sets differ. `css-named-color/manifest.json` locks the resulting file by SHA-256; `tools/check_catalog_locks.py` (CI) verifies it. Use `ColorCatalog.cssNamedColors()` or the CLI flag `--bind css-named-color`.

Commercial catalogues (Pantone, RAL and similar) are not included. Bind your own licensed data as a `preview` catalogue under its terms.

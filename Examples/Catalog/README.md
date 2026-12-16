# CG-R0 — First declaration specimens

All 30 specimens are original synthetic data in [specimens.json](specimens.json). The corpus contains 21 swatches (20 literal sRGB entries, one fictional catalog reference without preview), two author-defined role schemas, six role-mode bindings, and ten conceptual profiles × three tiers. Same profile IDs as [R0 taxonomy](../../Catalogue/R0/profiles.json).

| Profile | Simple | Advanced | Showcase |
| --- | --- | --- | --- |
| Color Swatch | Single named digital color. | Same appearance as Ocean but distinct identity/name. | Unresolved fictional catalog designation displayed without invented color. |
| Color Palette | Four ordered brand colors. | Two different names with the same color kept as separate entries. | Grouped fictional brand guide. |
| Gradient Bar | Continuous two-stop encoded sRGB path. | Three stops with explicit linear-light interpolation. | Vertical multistop authored gradient, not a statistical color scale. |
| Gradient Samples | Five uniform samples including both endpoints. | Explicit non-uniform sample coordinates. | Nine samples of a documented multistop path. |
| Direct Color Grid | Two-by-two already assigned colors. | Explicit missing cell differs from black or white. | Brand family grid with row/column semantics, not an intensity heatmap. |
| Tone Scale | Explicitly named three-step family. | Uneven index keys and supplied colors; do not infer equally spaced luminance. | Vertical editorial tone strip. |
| Hue Wheel | Hue-only ring with supplied colors. | Achromatic colors explicitly occupy neutral center/list. | Author-supplied relationship annotation, not an automatic harmony assertion. |
| Color Table | Named color metadata. | Identity preserved despite equal digital colors; unresolved catalog reference has no preview. | Longer fictional brand inventory and explicit row order. |
| Color Role Board | Small role schema with explicit binding and pair relation. | Incomplete role binding: absent roles explicitly shown, not silently defaulted. | Original brand-system sheet with groups, alias and foreground/background previews. |
| Color Theme Matrix | Two modes aligned by stable role ID. | Three themes on shared author-defined schema. Optional accent may be absent. | Compare known complete and explicitly incomplete assignments; no fabricated roles. |

This is an illustrative specimen *declaration* corpus; no generated SVG/PDF/PNG and no Gallery-ready catalog manifest or renderer exists. The fixture envelope shares immutable swatch/role definitions by ID to minimize repetition; later native/wire surface can resolve the same values. No vendor assets or licensed colors have been included. Color roles and values are fictional and not official Material/Carbon/UI or accessibility-certified schemes.

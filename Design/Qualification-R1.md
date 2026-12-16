# CG-R1 — Implementation plan extension

2026-12-16 · Adds completion profiles to the [R0 wave plan](Qualification.md) without rewriting that historical scope. No Swift build, rendered artifact, photo decoding, external catalog admission, proprietary data or metric/CVD model qualification in this wave.

| Wave | R1 refinement | Additional gate |
| --- | --- | --- |
| CG01 | Unchanged shared Color/Paint/layout audit and typed foundation; add bound image/ref and derived-result boundary types without committing general color management. | Finite typed values, immutable source/analysis identity and explicit unresolved diagnostics. |
| CG02 | R0 swatch/palette/table/role board/theme matrix. | Original R0 gates. |
| CG02B | Color Proportion Strip, measured vs prescribed shares. | Verify denominator, total/residual, counts/labels and precise lengths; reject inconsistent input, no renormalization. |
| CG03 | R0 continuous/discrete gradients, grid, tone, wheel plus Hue Spectrum. | HSL interval direction, seam/full vs partial endpoints, exact discrete count, continuous approximation policy, powerless hue, arc vs strip semantics. |
| CG03B | Image Palette Board; bounded image/pixel input, exact RGB8 histogram and source+swatches scene. Median-cut candidate after first real-image review. | Synthetic exact count/tie/truncation/alpha/crop vectors; decoded-photo profile/orientation/limits; deterministic representative and sampling receipts; compare real illustrative images (licensed/user-authorized) after input qualification. No score/population conflation. |
| CG03C | Contrast matrix/pair cards; named opaque sRGB relative-luminance metric with explicit criterion. | Independent equal/black-white vectors, precision and applicable context; text labels, unknown states; no accessibility/medical assurance. |
| CG04 | R0 source/catalogue and role schema admission; add explicit DTCG context resolver candidate. | Versioned schema/context/alias/rights and deterministic import. |
| CG05 | R0 renderer integration and quality gates; Color-Vision Preview explicitly optional after model/rights/numerical review. | All declared support/render fixtures, font/scene and error bounds; additional source-preserved simulation mode, severity, output gamut/unsupported diagnostics. No medical assessment or blanket certification. |

First high-value scope: CG02 + CG02B, CG03 Hue Spectrum and CG03B exact histogram board. Median-cut reduction is a realistic second image-analysis slice but not accepted until measured and visually useful. CG03C and optional CG05 simulation remain gated by verified metrics/algorithms. No mandatory OpenCV, Python/JS or heavy image ML dependency in runtime; evaluate shared image decoding/native Swift only after profile/cost witnesses. Advanced colorimetry and gamut science remain deferred. No actual user image is accessed by R1.

Validation receipt runs R0 validator and additive R1 metadata checks, confirms literal preservation of all existing families/profiles/swatches/schemas/modes/requests, checks declared synthetic pixel fixtures and exact histogram reference counts, crop/alpha, deterministic tie sorting, share denominators and measured residual, sweep sampling/end rules, contrast/vision request consistency. This is a bounded independent documentation reference check only, **not an implementation of the Swift image-quantization, contrast or vision engines**, nor a render. Full source and render qualification later.

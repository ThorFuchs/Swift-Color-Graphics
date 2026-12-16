# CG-R1 — Extended specimen declarations

[specimens.json](specimens.json) contains 45 illustrative requests for the [R1 taxonomy](../../../Catalogue/R1/profiles.json): the 30 examples from [CG-R0](../specimens.json) unchanged plus the following 15 original inputs. The corpus adds three small synthetic RGBA8 raster fixtures. No stock imagery, commercial color library, uploaded personal image or generated SVG/PDF/PNG is included.

| New profile | Simple | Advanced | Showcase |
| --- | --- | --- | --- |
| Image Palette Board | Four-color synthetic image; exact histogram, all pixels represented, palette below source. | Transparent pixels excluded; cap palette to two most frequent exact colors and report remainder. | Source crop, candidate median-cut quantizer, representative palette; cover display crop explicitly matches analyzed area. |
| Color Proportion Strip | Illustrative brand design target 60/30/10, not universal guidance or a measurement. | Explicit measured image population; omitted residual remains visible. | Explicit target allocation with unassigned capacity, not silently normalized to 100%. |
| Hue Spectrum / Rainbow | Seven swatches over an explicit partial hue interval; digital hue order, not a physical spectrum. | Full turn hue ring sampled at twelve positions; no duplicated seam endpoint. | Continuous digital rainbow arc across a declared partial hue interval, not a wavelength diagram. |
| Contrast Pair Matrix | One opaque foreground/background pair preview; numeric ratio only after metric qualification. | Explicit normal-text criterion for qualified ratios; not full WCAG compliance. | Cross-check light/dark palette pairs with explicitly selected large-text criterion. |
| Color-Vision Preview | Original against one modeled simulated mode; optional deferred algorithm. | Original with three distinct candidate simulated modes; no safety claim. | Severity levels explicitly identified rather than categorical labels implying all observers are identical. |

The synthetic pixels are exact design fixtures for a future image decoder/quantizer path. The Python validator can check the declared histogram/population contract on these supplied pixels; it does not decode photo files, run the proposed median-cut quantizer, render or claim visual/metric/CVD qualification. Missing/omitted colors remain explicit. All samples, role assignments and reference policies are synthetic. Contrast and simulation requests are conceptual, never accessibility certification nor medical assessment.

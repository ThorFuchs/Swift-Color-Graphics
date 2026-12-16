"""CG-R1 additive metadata and tiny synthetic histogram reference checks; NOT renderer."""
import json
import math
import re
import subprocess
import sys
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
def read(path):
    def no_dupes(pairs):
        obj={}
        for k,v in pairs:
            assert k not in obj
            obj[k]=v
        return obj
    def reject(s): raise ValueError(s)
    return json.loads((ROOT/path).read_text(encoding="utf-8"), object_pairs_hook=no_dupes, parse_constant=reject)
def unique(rows,key="id"):
    result={r[key]:r for r in rows}
    assert len(result)==len(rows)
    return result
def num(x): return type(x) in (int,float) and math.isfinite(x)
def check_refs(xs, choices):
    assert isinstance(xs,list) and xs and all(x in choices for x in xs)
def pixels_for(image,region,alpha,sampling):
    assert sampling=={"kind":"allPixels"}
    assert alpha["kind"]=="excludeTransparent" and type(alpha["minimumAlpha"]) is int and 0<=alpha["minimumAlpha"]<=255
    if region["kind"]=="fullImage":
        selected=[s for row in image["pixels"] for s in row]
    else:
        assert region["kind"]=="pixelRect"
        x,y,w,h=[region[k] for k in ("x","y","width","height")]
        assert all(type(v) is int for v in (x,y,w,h))
        assert x>=0 and y>=0 and w>0 and h>0 and x+w<=image["width"] and y+h<=image["height"]
        selected=[s for row in image["pixels"][y:y+h] for s in row[x:x+w]]
    eligible=[s[:7] for s in selected if int(s[7:9],16)>0 and int(s[7:9],16)>=alpha["minimumAlpha"]]
    return eligible,len(selected)-len(eligible)

r0=subprocess.run([sys.executable,str(ROOT/"tools/validate_catalog.py")],check=True,capture_output=True,text=True)
base0=json.loads(r0.stdout)
c0,c1=[read(f"Catalogue/{v}/profiles.json") for v in ("R0","R1")]
s0,s1=[read(p) for p in ("Examples/Catalog/specimens.json","Examples/Catalog/R1/specimens.json")]
assert c1["version"]=="CG-R1" and c1["model"]==c0["model"]
assert c1["schemaVersion"]==s1["schemaVersion"]==1
for key in ("families","profiles"):
    assert c1[key][:len(c0[key])]==c0[key]
for key in ("swatches","roleSchemas","roleModes","specimens"):
    assert s1[key][:len(s0[key])]==s0[key]
    if key!="specimens": assert s1[key]==s0[key]
families=unique(c1["families"])
profiles=unique(c1["profiles"])
specimens=unique(s1["specimens"])
assert len(families)==12 and len(profiles)==15 and {p["familyID"] for p in profiles.values()}==set(families)
assert all(p["status"]=="design-profile-not-admitted" and p["requiredChecks"] for p in profiles.values())
tiers=("simple","advanced","showcase")
assert set(specimens)=={f"{p}.{tier}" for p in profiles for tier in tiers} and len(specimens)==45
assert all(e["request"]["profile"]+"."+e["tier"]==e["id"] for e in specimens.values())
swatches=unique(s1["swatches"])
rgb={id:"#"+"".join(f"{round(c*255):02X}" for c in s["color"]["components"]) for id,s in swatches.items() if "color" in s}
images=unique(s1["images"])
assert len(images)==3
for im in images.values():
    assert im["kind"]=="syntheticRGBA8" and im["encoding"]=="srgb-rgba8-hex"
    assert type(im["width"]) is int and type(im["height"]) is int and im["width"]>0 and im["height"]>0
    assert im["width"]*im["height"]<=1000
    assert len(im["pixels"])==im["height"]
    for row in im["pixels"]:
        assert len(row)==im["width"] and all(re.fullmatch(r"#[0-9A-F]{8}",p) for p in row)

exact_checks=0
eligibility_checks=0
weight_checks=0
for e in s1["specimens"][len(s0["specimens"]):]:
    r=e["request"]; p=profiles[r["profile"]]; par=r["parameters"]; inp=r["input"]
    assert r["schemaVersion"]==1 and inp["kind"]==p["inputKind"]
    assert set(par)<=set(p["parameters"])
    f=r["frame"]
    assert f["unit"] in ("px","pt") and all(num(f[k]) for k in ("width","height","padding"))
    assert f["padding"]>=0 and min(f["width"],f["height"])>2*f["padding"]
    if inp["kind"]=="imagePalette":
        x=inp["extraction"]
        assert inp["imageID"] in images and x["algorithm"] in ("histogramRGB8","medianCutRGB8")
        assert x["algorithmVersion"]=="candidate-1" and x["workingSpace"]=="srgb" and x["ranking"]=="population"
        assert type(x["maxColors"]) is int and 1<=x["maxColors"]<=32
        eligible,excluded=pixels_for(images[inp["imageID"]],x["region"],x["alphaPolicy"],x["sampling"])
        assert eligible
        expected=e["expectedReference"]
        assert expected["eligibleCount"]==len(eligible) and expected["excludedCount"]==excluded
        eligibility_checks+=1
        assert par["layout"] in ("imageAbove","imageBeside") and par["aspectPolicy"] in ("fit","analyzedCrop")
        if x["algorithm"]=="histogramRGB8":
            # Independent reference, only on tiny author-supplied pixels. Not a production quantizer.
            counts=Counter(eligible)
            ordered=sorted(counts.items(), key=lambda item:(-item[1],item[0]))
            chosen=ordered[:x["maxColors"]]
            assert expected["kind"]=="exactHistogramSynthetic"
            assert expected["colors"]==[{"rgb8":c,"count":n} for c,n in chosen]
            assert expected["residualCount"]==len(eligible)-sum(n for _,n in chosen)
            exact_checks+=1
        else:
            assert expected["kind"]=="eligiblePixelsOnly" and expected["quantization"]=="not-executed"
    elif inp["kind"]=="colorProportion":
        assert type(inp["denominator"]) is int and inp["denominator"]>0
        assert type(inp["residual"]) is int and inp["residual"]>=0
        entries=unique(inp["entries"],"swatch")
        assert all(v["swatch"] in swatches and type(v["weight"]) is int and v["weight"]>=0 for v in entries.values())
        assert sum(v["weight"] for v in entries.values())+inp["residual"]==inp["denominator"]
        assert par["orientation"] in ("horizontal","vertical") and (par["showResidual"] or inp["residual"]==0)
        basis=inp["basis"]
        assert basis["kind"] in ("authorTarget","imagePopulation")
        if basis["kind"]=="imagePopulation":
            assert basis["algorithm"]=="histogramRGB8" and basis["algorithmVersion"]=="candidate-1" and basis["workingSpace"]=="srgb"
            eligible,_=pixels_for(images[basis["imageID"]],basis["region"],basis["alphaPolicy"],basis["sampling"])
            counts=Counter(eligible)
            assert len(eligible)==inp["denominator"]
            keys=[rgb[id] for id in entries]
            assert len(keys)==len(set(keys))
            assert all(counts[rgb[id]]==v["weight"] for id,v in entries.items())
            weight_checks+=1
    elif inp["kind"]=="hueSpectrum":
        assert inp["model"]=="hsl-srgb" and num(inp["startHue"]) and 0<=inp["startHue"]<360
        span=inp["spanDegrees"]
        assert num(span) and 0<abs(span)<=360 and all(num(inp[k]) and 0<=inp[k]<=1 for k in ("saturation","lightness"))
        sample=inp["sampling"]
        assert sample["kind"] in ("continuous","discrete") and sample["endPolicy"] in ("includeBoth","excludeFinal")
        if sample["kind"]=="discrete":
            assert type(sample["count"]) is int and 2<=sample["count"]<=256
            assert sample["endPolicy"]==("excludeFinal" if abs(span)==360 else "includeBoth")
        else: assert "count" not in sample
        assert par["layout"] in ("swatchStrip","ring","rainbowArc","continuousStrip")
    elif inp["kind"]=="contrastMatrix":
        check_refs(inp["foregrounds"],rgb);check_refs(inp["backgrounds"],rgb)
        m=inp["metric"]
        assert m=={"id":"wcag22-relative-luminance-contrast","version":"candidate-1","workingSpace":"srgb","compositing":{"kind":"opaqueOnly"}}
        c=inp["criterion"]
        assert c["kind"] in ("none","wcag22-text")
        if c["kind"]=="wcag22-text": assert c["level"]=="AA" and c["textSizeClass"] in ("normal","large")
        assert par["showCriterion"]==(c["kind"]!="none")
        assert par["layout"] in ("pairCards","matrix")
    elif inp["kind"]=="visionPreview":
        check_refs(inp["swatches"],rgb)
        m=inp["model"]
        assert m["id"]=="machado-oliveira-fernandes-2009" and m["revision"]=="reference-paper-2009"
        assert m["workingSpace"]=="srgb" and m["outputPolicy"]=="qualified-preview-only"
        assert inp["modes"][0]=={"kind":"original"} and sum(x["kind"]=="original" for x in inp["modes"])==1
        for mode in inp["modes"][1:]:
            assert mode["kind"] in ("protan","deutan","tritan") and num(mode["severity"]) and 0<mode["severity"]<=1
        assert par["showMode"] and par["layout"]=="rows"
    else: raise AssertionError(inp["kind"])
assert (exact_checks,eligibility_checks,weight_checks)==(2,3,1)
print(json.dumps({
    "status":"PASS_R1_METADATA_AND_SYNTHETIC_HISTOGRAM_REFERENCE_ONLY",
    "r0_validated":base0["status"],
    "r0_profiles_preserved":len(c0["profiles"]),
    "r0_specimens_preserved":len(s0["specimens"]),
    "semantic_models":1,"families":len(families),"profiles":len(profiles),
    "declaration_specimens":len(specimens),"tiers":dict(Counter(e["tier"] for e in specimens.values())),
    "synthetic_raster_fixtures":len(images),"histogram_reference_checks":exact_checks,
    "pixel_eligibility_checks":eligibility_checks,"measured_share_reference_checks":weight_checks,
    "median_cut_executions":0,"contrast_metric_executions":0,"vision_model_executions":0,
    "rendered_artifacts":0,"swift_builds":0,"external_catalogs_admitted":0
},indent=2))

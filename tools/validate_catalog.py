"""Bounded CG-R0 documentation/fixture consistency check; no renderer or public schema."""
import json
import math
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
def read(path):
    def no_dupes(pairs):
        obj = {}
        for k, v in pairs:
            assert k not in obj, f"duplicate JSON key {k}"
            obj[k] = v
        return obj
    def reject_constant(s):
        raise ValueError(f"nonfinite JSON value {s}")
    return json.loads((ROOT / path).read_text(encoding="utf-8"),
                      object_pairs_hook=no_dupes, parse_constant=reject_constant)
def unique(rows, key="id"):
    result = {r[key]: r for r in rows}
    assert len(result)==len(rows), f"nonunique {key}"
    return result
def nonempty_string(x): return isinstance(x,str) and bool(x.strip())
def number(x): return type(x) in (int,float) and math.isfinite(x)
def check_refs(xs, choices):
    assert isinstance(xs,list) and xs and all(x in choices for x in xs)
def ordered_positions(xs, endpoints=False):
    assert len(xs)>=2 and all(number(x) and 0<=x<=1 for x in xs)
    assert all(a<b for a,b in zip(xs,xs[1:]))
    if endpoints: assert xs[0]==0 and xs[-1]==1

catalog = read("Catalogue/R0/profiles.json")
corpus = read("Examples/Catalog/specimens.json")
assert catalog["schemaVersion"]==corpus["schemaVersion"]==1
assert catalog["version"]=="CG-R0"
assert catalog["model"]["id"]=="color-design"
families=unique(catalog["families"])
profiles=unique(catalog["profiles"])
assert len(families)==8 and len(profiles)==10
assert {p["familyID"] for p in profiles.values()}==set(families)
assert all(p["status"]=="design-profile-not-admitted" and p["requiredChecks"] for p in profiles.values())
swatches=unique(corpus["swatches"])
assert len(swatches)==21
literal=set()
for k,s in swatches.items():
    assert nonempty_string(k) and nonempty_string(s["name"])
    assert ("color" in s) != ("catalogRef" in s)
    assert s["source"]["kind"]=="author"
    if "color" in s:
        v=s["color"]
        assert v["space"]=="srgb" and len(v["components"])==3
        assert all(number(x) and 0<=x<=1 for x in v["components"])
        hexv=s["source"]["text"]
        assert s["source"]["encoding"]=="hex-srgb" and len(hexv)==7 and hexv[0]=="#"
        assert all(abs(int(hexv[i:i+2],16)/255-c)<1e-12
                   for i,c in zip((1,3,5),v["components"]))
        literal.add(k)
    else:
        assert all(nonempty_string(s["catalogRef"][p]) for p in ("namespace","edition","entryID"))
        assert s["resolution"]=="unavailable" and "previewColor" not in s
assert len(literal)==20
# Same digital value, distinct scoped IDs/name: never deduplicate these.
assert swatches["ocean"]["color"]==swatches["ocean-alt"]["color"]
assert swatches["ocean"]["name"]!=swatches["ocean-alt"]["name"]

schemas=unique(corpus["roleSchemas"])
roles={}
for k,s in schemas.items():
    assert s["version"]==1
    roles[k]=unique(s["roles"])
    assert all(type(r["required"]) is bool and nonempty_string(r["group"]) for r in roles[k].values())
    for pair in s["pairs"]:
        assert pair["foreground"] in roles[k] and pair["background"] in roles[k]
modes=unique(corpus["roleModes"])
def resolve_role(mode,key,seen=()):
    assert key not in seen, f"alias cycle {mode['id']}"
    value=mode["bindings"].get(key)
    if value is None: return None
    if "swatch" in value:
        assert set(value)=={"swatch"} and value["swatch"] in swatches
        return value["swatch"]
    assert set(value)=={"aliasRole"} and value["aliasRole"] in roles[mode["schemaID"]]
    return resolve_role(mode,value["aliasRole"],seen+(key,))
for m in modes.values():
    assert m["schemaID"] in schemas and m["schemaVersion"]==schemas[m["schemaID"]]["version"]
    assert set(m["bindings"])<=set(roles[m["schemaID"]])
    for role in m["bindings"]: resolve_role(m,role)

specimens=unique(corpus["specimens"])
tiers=("simple","advanced","showcase")
expected={f"{p}.{tier}" for p in profiles for tier in tiers}
assert set(specimens)==expected and len(specimens)==30
for e in specimens.values():
    r=e["request"]
    p=profiles[r["profile"]]
    assert e["id"]==p["id"]+"."+e["tier"] and nonempty_string(e["description"])
    assert r["schemaVersion"]==1
    f=r["frame"]
    assert f["unit"] in ("px","pt") and all(number(f[k]) for k in ("width","height","padding"))
    assert f["padding"]>=0 and min(f["width"],f["height"])>2*f["padding"]
    par=r["parameters"]
    assert set(par)<=set(p["parameters"]), (e["id"],set(par)-set(p["parameters"]))
    inp=r["input"]
    k=inp["kind"]
    assert k==p["inputKind"]
    if k=="swatch":
        assert inp["swatch"] in swatches
    elif k in ("palette","hueWheel","colorTable"):
        check_refs(inp["swatches"], literal if k=="hueWheel" else swatches)
        if k=="palette" and "groups" in inp:
            unique(inp["groups"])
            groups=[x for g in inp["groups"] for x in g["swatches"]]
            assert groups==inp["swatches"]
        if k=="hueWheel":
            assert par["model"]=="hsl-srgb" and par["radialPolicy"] in ("constantRing","saturation")
            assert par["neutralPolicy"] in ("center","separateList")
            for rel in inp.get("relations",[]):
                assert rel["from"] in inp["swatches"] and rel["to"] in inp["swatches"]
                assert nonempty_string(rel["label"])
    elif k=="gradient":
        assert inp["domain"]==[0,1] and inp["interpolation"] in ("srgb-encoded","srgb-linear")
        ordered_positions([s["position"] for s in inp["stops"]],endpoints=True)
        check_refs([s["swatch"] for s in inp["stops"]],literal)
        if p["id"]=="color-gradient-samples":
            count=par["sampleCount"]
            assert type(count) is int and 2<=count<=256
            rule=par["sampleRule"]
            assert rule["kind"] in ("uniformEndpoints","explicit")
            if rule["kind"]=="explicit":
                assert len(rule["positions"])==count
                ordered_positions(rule["positions"])
            else:
                assert set(rule)=={"kind"}
    elif k=="grid":
        assert len(inp["cells"])==len(inp["rowKeys"])>0
        assert len(set(inp["rowKeys"]))==len(inp["rowKeys"])
        assert len(set(inp["columnKeys"]))==len(inp["columnKeys"])>0
        for row in inp["cells"]:
            assert len(row)==len(inp["columnKeys"])
            assert all(v is None or v in swatches for v in row)
        if any(v is None for row in inp["cells"] for v in row):
            assert par["missingCellStyle"]=="explicitHatch"
    elif k=="toneScale":
        assert nonempty_string(inp["family"]) and nonempty_string(inp["indexMeaning"])
        unique(inp["steps"],"index")
        check_refs([i["swatch"] for i in inp["steps"]],swatches)
    elif k in ("roleBoard","themeMatrix"):
        schema=inp["schemaID"]
        assert schema in schemas
        selected=[inp["modeID"]] if k=="roleBoard" else inp["modeIDs"]
        check_refs(selected,modes)
        assert len(set(selected))==len(selected)
        assert par["missingPolicy"] in ("strict","annotate")
        for mid in selected:
            m=modes[mid]
            assert m["schemaID"]==schema
            missing=[i for i,role in roles[schema].items() if role["required"] and resolve_role(m,i) is None]
            assert not missing or par["missingPolicy"]=="annotate", (mid,missing)
        if "groupOrder" in par:
            assert set(par["groupOrder"])=={r["group"] for r in roles[schema].values()}
    else:
        raise AssertionError(k)

print(json.dumps({
    "status":"PASS_METADATA_AND_BOUNDED_INPUT_CHECKS_ONLY",
    "semantic_models":1,
    "families":len(families),
    "profiles":len(profiles),
    "declaration_specimens":len(specimens),
    "tiers":dict(Counter(e["tier"] for e in specimens.values())),
    "swatches":len(swatches),
    "literal_srgb_swatches":len(literal),
    "unavailable_catalog_references":len(swatches)-len(literal),
    "role_schemas":len(schemas),
    "role_modes":len(modes),
    "rendered_artifacts":0,
    "swift_builds":0,
    "external_catalogs_admitted":0
},indent=2))

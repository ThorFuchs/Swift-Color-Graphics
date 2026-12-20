#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0
"""Deterministic import of the CSS Color 4 named colours (CG04).

Names come from W3C webref (@webref/css, the <named-color> syntax of
css-color-4); values from the color-name package. Both tarballs are pinned
by npm integrity and checked before use. The import fails if the two name
sets differ, so neither source can add or drop a colour silently.

    python3 tools/import_css_named_colors.py WEBREF.tgz COLOR-NAME.tgz

writes Sources/ColorGraphicsCore/Resources/css-named-color.json and
Catalogs/css-named-color/manifest.json.
"""
import base64, hashlib, json, re, sys, tarfile
from pathlib import Path

IMPORTER = "import_css_named_colors.py 1"
WEBREF = ("@webref/css", "8.8.4", "sha512-LPQjIPnD+ThecXKrFfebxj3nwRyCGo1u/ktvqrXu3UzBnyrYG8+dhdvp2cx43XE/K+n5rkC7zHbpWDm49GQZjw==")
COLOR_NAME = ("color-name", "2.1.1", "sha512-p2FdgwVx1a9yWBHP2wI0VgShkDpgN4kZISkxdNipGBJWpa5G6b04OINlVWCyJj0JmfvcPrgqt95E9k8yvaOJFg==")
ROOT = Path(__file__).resolve().parent.parent


def integrity(path):
    return "sha512-" + base64.b64encode(hashlib.sha512(Path(path).read_bytes()).digest()).decode()


def member(path, name):
    with tarfile.open(path) as t:
        return t.extractfile(name).read().decode("utf-8")


def main(webref_tgz, color_name_tgz):
    for (pkg, version, pinned), path in ((WEBREF, webref_tgz), (COLOR_NAME, color_name_tgz)):
        if integrity(path) != pinned:
            sys.exit(f"{pkg}@{version}: integrity mismatch for {path}")
    css = json.loads(member(webref_tgz, "package/css.json"))
    named = [t for t in css["types"] if t["name"] == "named-color" and "css-color-4" in t.get("href", "")]
    if len(named) != 1:
        sys.exit("expected exactly one <named-color> type from css-color-4")
    names = [n.strip() for n in named[0]["syntax"].split("|")]
    # The syntax lists transparent; it is no opaque colour and is excluded below.
    if "transparent" in names:
        names.remove("transparent")
    source = member(color_name_tgz, "package/index.js")
    values = {m[0]: tuple(int(v) for v in m[1:]) for m in re.findall(r"^\s*(\w+):\s*\[(\d+),\s*(\d+),\s*(\d+)\]", source, re.M)}
    if sorted(names) != sorted(values):
        sys.exit(f"name sets differ: {sorted(set(names) ^ set(values))}")
    entries = [{"entryID": n, "hex": "#%02X%02X%02X" % values[n]} for n in sorted(names)]
    catalog = {
        "namespace": "css-named-color",
        "edition": "css-color-4",
        "title": "CSS Color Module Level 4 named colours",
        "authority": "W3C",
        "entryKind": "definition",
        "lock": {
            "importer": IMPORTER,
            "sources": [
                {"name": WEBREF[0], "version": WEBREF[1], "integrity": WEBREF[2], "use": "names (<named-color>, css-color-4)"},
                {"name": COLOR_NAME[0], "version": COLOR_NAME[1], "integrity": COLOR_NAME[2], "use": "sRGB values"},
            ],
        },
        "rights": {
            "disposition": "admitted",
            "license": "W3C Software and Document License (names and values as specified); color-name MIT",
            "note": "Names and sRGB values of a public web standard; no vendor or commercial catalogue data.",
        },
        "exclusions": [
            {"entryID": "transparent", "reason": "not an opaque colour"},
            {"entryID": "currentcolor", "reason": "a keyword, not a colour"},
            {"entryID": "system-colors", "reason": "user-agent dependent (<system-color>)"},
        ],
        "entries": entries,
    }
    text = json.dumps(catalog, indent=1, ensure_ascii=False) + "\n"
    out = ROOT / "Sources/ColorGraphicsCore/Resources/css-named-color.json"
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(text, encoding="utf-8")
    manifest = {
        "namespace": catalog["namespace"], "edition": catalog["edition"], "importer": IMPORTER,
        "sources": catalog["lock"]["sources"], "rights": catalog["rights"],
        "entryCount": len(entries), "file": str(out.relative_to(ROOT)),
        "sha256": hashlib.sha256(text.encode("utf-8")).hexdigest(),
    }
    (ROOT / "Catalogs/css-named-color/manifest.json").write_text(json.dumps(manifest, indent=1) + "\n", encoding="utf-8")
    print(f"{len(entries)} entries, sha256 {manifest['sha256']}")


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    main(sys.argv[1], sys.argv[2])

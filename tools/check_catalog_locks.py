#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0
"""Checks every Catalogs/*/manifest.json against the file it locks:
SHA-256, entry count, namespace, edition and pinned sources (CG04)."""
import hashlib, json, sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
failures = 0
for manifest_path in sorted((ROOT / "Catalogs").glob("*/manifest.json")):
    m = json.loads(manifest_path.read_text(encoding="utf-8"))
    data = (ROOT / m["file"]).read_bytes()
    catalog = json.loads(data)
    problems = []
    if hashlib.sha256(data).hexdigest() != m["sha256"]:
        problems.append("sha256 differs; re-run the importer and review")
    if len(catalog["entries"]) != m["entryCount"]:
        problems.append("entry count differs")
    for key in ("namespace", "edition"):
        if catalog[key] != m[key]:
            problems.append(f"{key} differs")
    if catalog["lock"]["sources"] != m["sources"]:
        problems.append("pinned sources differ")
    if any(s["version"] in ("", "latest") for s in m["sources"]):
        problems.append("a source is not pinned to an exact version")
    ids = [e["entryID"] for e in catalog["entries"]]
    if len(ids) != len(set(ids)):
        problems.append("duplicate entry IDs")
    status = "ok" if not problems else "; ".join(problems)
    print(f"{m['namespace']}@{m['edition']}: {len(ids)} entries, {status}")
    failures += bool(problems)
sys.exit(1 if failures else 0)

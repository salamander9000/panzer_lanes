#!/usr/bin/env python3
"""Merge the village kit parts' manifest_part.json files into data/view/village_kit.json (view-only, read by nobody yet:
the layout / view team wires it in). Run from the worktree root: python3 assets/source/world/village/build_manifest.py
Deterministic: parts and assets sorted by id."""
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))))
HERE = os.path.dirname(os.path.abspath(__file__))
PARTS = ["houses", "farm", "yard"]
SKIP_FITS = ("attach",)  # tank attachments (vt_dozer_blade): not map props, and DataDB's `fit` schema has no `attach` (a sim-side decision: allow it, then drop this filter)
TOWN_PART = os.path.join(os.path.dirname(HERE), "town", "manifest_part.json")  # round 3: the town kit (`vt_*`, glbs in assets/models/world/town/); merged when it exists
OUT = os.path.join(ROOT, "data", "view", "village_kit.json")

NOTE = (
	"Village kit r2 (task village-kit-r2, view-only manifest; no game code reads it yet). Normandy village props built by our own "
	"headless Blender builders in assets/source/world/village/<part>/ (README there), glbs in res://assets/models/world/village/. "
	"Contract (same as the world kit, assets/source/world/README.md): metres, origin = footprint centre on the ground, X = width / "
	"segment length, main facade faces +Z, every intact mesh inside footprint_m x height_m (what you see is what blocks; the sim box "
	"is the collider, glbs carry none). fit stretch: scale per axis to the obstacle box (keep within +-15 %); tile: repeat segment_m "
	"along X. Breakable houses (breakable house): broken.xn / broken.xp = the broken glb with the remnant strip at the -X / +X gable "
	"end, same footprint / height as the intact glb, drawn with the house's transform; remnant_box = the sim remnant in local nominal "
	"coordinates (center [x, z], size [x, z], height_m; scale height with the map height_m / height_m). Breakable walls: broken.tile = "
	"low rubble tile (<= 0.45 m) on the span's box. kit_props_entry = the entry for world.json map.kit.props; look_suggested = how "
	"the asset could join world.json map.kit.looks. Round 3: the `vt_*` town kit (parts town_*) lives in res://assets/models/world/town/ (use each asset's own `glb` / `broken` paths, not `dir`). Usage: /data/art/work/panzer_lanes/village_r2/kit_contract.md and the README."
)


def main() -> int:
	assets = []
	missing = []
	for part in PARTS:
		p = os.path.join(HERE, part, "manifest_part.json")
		if not os.path.exists(p):
			missing.append(part)
			continue
		with open(p) as f:
			d = json.load(f)
		items = d["assets"] if isinstance(d, dict) else d
		for a in items:
			a = dict(a)
			a.setdefault("part", part)
			if "free_drive_m" in a:   # the houses part names it free_drive_m; one key for the layout team
				a.setdefault("free_drive_width_m", a.pop("free_drive_m"))
			assets.append(a)
	if os.path.exists(TOWN_PART):
		with open(TOWN_PART) as f:
			d = json.load(f)
		for a in (d["assets"] if isinstance(d, dict) else d):
			a = dict(a)
			a.setdefault("part", "town")
			if "free_drive_m" in a:
				a.setdefault("free_drive_width_m", a.pop("free_drive_m"))
			assets.append(a)
	else:
		missing.append("town")
	skipped = [a["id"] for a in assets if a.get("fit") in SKIP_FITS]
	assets = [a for a in assets if a.get("fit") not in SKIP_FITS]
	if skipped:
		print("note: left out of the map kit manifest (fit %s is not a map-kit fit; the validator's schema knows stretch / scatter / tile): %s" % ("/".join(SKIP_FITS), ", ".join(skipped)))
	assets.sort(key=lambda a: (PARTS.index(a["part"]) if a["part"] in PARTS else 98 if str(a["part"]).startswith("town") else 99, a["id"]))
	ids = [a["id"] for a in assets]
	if len(ids) != len(set(ids)):
		print("ERROR duplicate ids", file=sys.stderr)
		return 1
	bad = []
	for a in assets:
		glb = a.get("glb", "")
		path = os.path.join(ROOT, glb.replace("res://", "")) if glb else ""
		if not glb or not os.path.exists(path):
			bad.append("%s: glb missing %s" % (a["id"], glb))
		br = a.get("broken") or {}
		for k, v in br.items():
			bdir = os.path.dirname(os.path.join(ROOT, glb.replace("res://", ""))) if glb else os.path.join(ROOT, "assets", "models", "world", "village")  # a broken glb lies next to its intact one
			bp = os.path.join(bdir, v + ".glb")
			if not os.path.exists(bp):
				bad.append("%s: broken %s missing %s" % (a["id"], k, v))
	out = {
		"id": "village_kit",
		"source": "estimated",
		"note": NOTE,
		"dir": "res://assets/models/world/village/",
		"contract_version": 1,
		"assets": assets,
	}
	with open(OUT, "w") as f:
		json.dump(out, f, indent=2, ensure_ascii=False)
		f.write("\n")
	print("wrote %s: %d assets; parts missing: %s" % (OUT, len(assets), missing or "none"))
	for b in bad:
		print("WARN " + b)
	return 1 if bad else 0


if __name__ == "__main__":
	sys.exit(main())

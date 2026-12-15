#!/usr/bin/env python3
"""Scratch map for the village route-drive loop (task island-villages round 2; own work, writes only under out/, never data/maps).

    python3 tools/maps/village_scratch.py [--out out/v]          # writes out/v_data/ (a copy of data/ with maps/lanes_03.json swapped) and out/v_plan.json
    tools/route_drive.sh --data out/v_data --map lanes_03 --routes out/v_plan.json --only village_n_main_flank_w,... --png --out out/rd_v

Takes the committed data/maps/lanes_03.json and design/proposals/maps/lanes_03.plan.json, drops every `vil_*` obstacle / ground decal and the `village_<tag>_*` drive routes
and puts the CURRENT `lanes_03_villages.py` villages in instead (same ids and route naming as the generator: `village_<tag>_<route id>`). The entries must stay where
the committed map connects them (their link roads are kept), so this is the fast loop for geometry inside the pocket only (about 20 s per iteration).
"""

import argparse
import json
import shutil
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import lanes_03 as L  # noqa: E402
import lanes_03_villages as VL  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]


def main():
	ap = argparse.ArgumentParser()
	ap.add_argument("--out", default="out/v")
	a = ap.parse_args()
	out = ROOT / a.out
	data = Path(str(out) + "_data")
	if data.exists():
		shutil.rmtree(data)
	shutil.copytree(ROOT / "data", data)
	m = json.loads((ROOT / "data" / "maps" / "lanes_03.json").read_text())
	b = L.V2Builder("t", "t", (-450, -230), (450, 230), "scratch")
	b.tree_gap = 2.5
	infos = {}
	with b.asym():
		for tag in ("n", "s"):
			infos[tag] = VL.add_village(b, tag)
	res = b.result()
	m["obstacles"] = [o for o in m["obstacles"] if not o["id"].startswith("vil_")] + [o for o in res["obstacles"] if o["id"].startswith("vil_")]
	m["ground"] = [g for g in m["ground"] if not g["id"].startswith("vil_")] + [g for g in res["ground"] if g["id"].startswith("vil_")]
	(data / "maps" / "lanes_03.json").write_text(json.dumps(m))
	plan = json.loads((ROOT / "design" / "proposals" / "maps" / "lanes_03.plan.json").read_text())
	routes = [r for r in plan["drive_routes"] if not (r["id"].startswith("village_") and not r["id"].startswith("village_link_"))]
	for tag in ("n", "s"):
		for r in infos[tag]["drive_routes"]:
			routes.append({"id": "village_%s_%s" % (tag, r["id"]), "kind": "village", "points": r["points"], "width_m": r["width_m"], "pass": r.get("pass", True)})
	plan["drive_routes"] = routes
	Path(str(out) + "_plan.json").write_text(json.dumps(plan))
	print("wrote", data, str(out) + "_plan.json", "village routes:", [r["id"] for r in routes if r["id"].startswith("village_") and "link" not in r["id"]])


if __name__ == "__main__":
	main()

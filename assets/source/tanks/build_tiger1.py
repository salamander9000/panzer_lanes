"""panzer_lanes Tiger I (Pz.Kpfw. VI Tiger Ausf. E, Sd.Kfz. 181) builder: explicit-coordinate spec -> .glb.

    blender -b --factory-startup -P assets/source/tanks/build_tiger1.py -- \
        --spec assets/source/tanks/specs/tiger1.json --out assets/models/tanks/tiger1.glb [--blend x.blend] [--strict]
    blender -b --factory-startup -P assets/source/tanks/build_tiger1.py -- \
        --spec assets/source/tanks/specs/tiger1.json --variants assets/source/tanks/specs/tiger1_variants.json \
        --out assets/models/tanks/tiger1_variants.glb

A thin module over build_luchs.py (which imports build_pz4g.py / build_pz2.py): same spec format, part types, data
proposal, checks, variants build and determinism (B047 / B053); method and references in design/models/tiger1/README.md.
It adds only the Tiger running gear and runs build_luchs.main() with it:

- `build_wheels_tiger`: eight torsion-bar stations per side (`road_wheels.y`), each an 'A' or 'B' station
  (`road_wheels.left` / `right`: the arms lead on one side and trail on the other, so the two sides start with
  different rows), a station carrying the wheel rows of `station_rows[A|B]`; every row has its own `x`, `width` and
  `kind` (`full`: the lathe `profile` of a dished, rubber-tyred wheel with its hub; `simple`: tyre and flat face only, for
  the rows hidden behind the outer two) and optionally its own `segs`. An axle per station from the hull side to its innermost wheel.
- Sprocket and idler: build_luchs._spoked_ring (toothed / plain ring on spokes), with the ring at a per-side
  `ring_x` {L, R} (clear of that side's first / last station wheels); with `hub_segs` the hub lathe is drawn here at
  that segment count (the ring helper's own hub is fixed at 10).

Deterministic for both builds (B047). Node contract as build_tank.py: Hull > Turret > Gun > Muzzle, TrackL/R,
WheelsL/R; origin on the ground under the hull centre.
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_tank as bt  # noqa: E402
import build_pz4g as pz  # noqa: E402
import build_luchs as bl  # noqa: E402


def _wheel_profile(rw, row):
	rd = rw["rows"][row]
	kd = rw[rd["kind"]]
	prof = [tuple(p) for p in kd["profile"]]
	if rd["kind"] == "simple":  # tyre + flat face: the tread runs the row's full width
		prof[-1] = (prof[-1][0], rd["width"])
	return rd, kd, prof


def build_wheels_tiger(nodes, rg, side):
	wn = bt.Node("Wheels" + ("L" if side < 0 else "R"), grime=0.92)
	nodes[wn.name] = wn
	rw = rg["road_wheels"]
	pattern = rw["left" if side < 0 else "right"]
	for y, st in zip(rw["y"], pattern):
		inner = None
		for row in rw["station_rows"][st]:
			rd, kd, prof = _wheel_profile(rw, row)
			xo = side * (rd["x"] + rd["width"] / 2)
			pz.lathe_x(wn, prof, xo, side, y, rw["z"], rd.get("segs", kd["segs"]), kd["paints"], kd.get("cap0"), kd.get("cap1"))
			x_in = rd["x"] - rd["width"] / 2
			inner = x_in if inner is None else min(inner, x_in)
		if rw.get("axle_r"):  # 0 / absent: no axle stubs (hidden behind the inner row, never seen)
			pz.cyl(wn, (side * rg["hull_x"], y, rw["z"]), (side * (inner + 0.005), y, rw["z"]), rw["axle_r"], 6, "steel_dark", caps=False)
	key = "L" if side < 0 else "R"
	wc = rg["wheel_x"]
	for w in (dict(rg["sprocket"]), dict(rg["idler"])):
		w["r"] = w.get("ring_r", w["r"])  # the idler's `r` is the track wrap; its ring is `ring_r`
		w["ring_dx"] = w["ring_x"][key] - wc
		w["hub_out"] = w["ring_dx"] + 0.06
		hub = w["hub_profile"]
		if w.get("hub_segs"):  # the ring helper's hub is 10 segments: a hidden stub there, the hub drawn here
			w["hub_profile"] = [(0.001, 0.0), (0.001, 0.001)]
		bl._spoked_ring(wn, w, side, wc)
		if w.get("hub_segs"):
			pz.lathe_x(wn, [tuple(p) for p in hub], side * (wc + w["hub_out"]), side, w["y"], w["z"], w["hub_segs"], "base", "steel_dark", "base")
	return wn


bl.build_wheels_luchs = build_wheels_tiger  # the Luchs build steps with the Tiger running gear

if __name__ == "__main__":
	bl.main()

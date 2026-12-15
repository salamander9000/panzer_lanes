"""panzer_lanes garage-only Axis heavy pieces (designed by the game, ADR 0065 / 0017): explicit-coordinate spec -> .glb.

    blender -b --factory-startup -P assets/source/tanks/build_gx_heavy.py -- \
        --spec assets/source/tanks/specs/gx_ax_heavy1.json --out assets/models/tanks/gx_ax_heavy1.glb [--blend x.blend] [--strict]

Ids built with it (design/models/gx_axis_heavy/README.md): gx_ax_heavy1 (early heavy hull + turret), gx_ax_heavy2 (heavy
prototype hull + turret), gx_ax_heavy1_cm / gx_ax_heavy2_cm / gx_tiger1_cm (casemates on those hulls and on the Tiger
hull: `Hull` = the hull, `Turret` = the fixed superstructure with its gun mount, origin on the hull's ring point, `Gun` =
the casemate's own gun at the mount). Garage-only: no data/tanks file; the spec's own `data_proposal.tank` is the
stand-in data (the shape the CHECK lines compare against).

A thin module over build_luchs.py (which imports build_pz4g.py / build_pz2.py), all imported unchanged: same spec format,
part types, checks, determinism (B047 / B053) and node contract (Hull > Turret > Gun > Muzzle, TrackL/R, WheelsL/R;
origin on the ground under the hull centre). It only picks the running gear per spec (`running_gear.kind`):

- `torsion`: pz3_common.build_wheels_torsion (single tyred road wheels on trailing torsion arms, bump stops, dampers,
  return rollers on brackets, toothed two-ring sprocket, spoked idler), the Pz III spec format;
- `tiger` (default): build_tiger1.build_wheels_tiger (interleaved wheel rows per A / B station, spoked sprocket / idler).
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_luchs as bl  # noqa: E402
import build_tiger1 as bt1  # noqa: E402  (importing it points bl.build_wheels_luchs at the Tiger running gear)
import pz3_common as p3  # noqa: E402  (no side effects on import; only its running-gear function is used)


def build_wheels_gx(nodes, rg, side):
	if rg.get("kind") == "torsion":
		return p3.build_wheels_torsion(nodes, rg, side)
	return bt1.build_wheels_tiger(nodes, rg, side)


bl.build_wheels_luchs = build_wheels_gx

if __name__ == "__main__":
	bl.main()

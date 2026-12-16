"""panzer_lanes garage-only Axis heavy T4 pieces (designed by the game, ADR 0065 / 0067): explicit-coordinate spec -> .glb.

    blender -b --factory-startup -P assets/source/tanks/build_gx_t4_axis_heavy.py -- \
        --spec assets/source/tanks/specs/gx_ax_heavy4.json --out assets/models/tanks/gx_ax_heavy4.glb [--variants ...] [--strict]

Ids built with it (design/models/gx_t4_axis_heavy/README.md): gx_ax_heavy4 (+ _variants), gx_ax_heavy4_cm. A thin module over
build_gx_heavy.py (Tiger running gear over build_luchs.py), everything imported unchanged. The one addition: the camo projection
FOLDS instead of CLAMPING outside the palette's camo slot.

Why: build_tank.Palette.camo_uv maps the box-projection coordinates (a, b) in metres into the camo slot (`camo_slot_m` 6.4 x 4.8 m,
centred) and clamps anything outside it to the slot's edge pixel. A part farther than 3.2 m from the slot centre therefore gets
one constant colour along that axis: straight streaks instead of patches. The T1-T3 tanks barely leave the slot (tiger1 hull
+-3.15 m); the T4 pieces leave it on the nose / tail (hull +-3.7 m), the turret front (turret_camo_shift adds to a) and the whole
front half of the long guns (y up to 6.6-7.3 m). Here a coordinate beyond the slot is mirrored back into it (the same fold as the
pz4g kits' camo_scale in build_pz4g.build_variants), so the patches continue at the same size; inside +-3.15 / +-2.35 m nothing
changes. Optional spec key `camo_scale` (default 1.0, not used by these ids): coordinates multiplied before the fold (> 1 =
smaller patches).
"""
import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_gx_heavy  # noqa: E402,F401  (sets the Tiger running gear on build_luchs)
import build_luchs as bl  # noqa: E402
import build_tank as bt  # noqa: E402


def _spec_scale():
	argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
	if "--spec" not in argv:
		return 1.0
	path = argv[argv.index("--spec") + 1]
	with open(bt.repo_path(path) if not os.path.isabs(path) else path) as f:
		return float(json.load(f).get("camo_scale", 1.0))


def fold(x, half):
	"""x mirrored back into [-half, half] (identity inside)."""
	t = (x + half) % (4 * half)
	return (t if t < 2 * half else 4 * half - t) - half


_ORIG = bt.Palette.camo_uv
_K = _spec_scale()


def camo_uv_folded(self, pattern, a_m, b_m, edge=False):
	ha, hb = (m / 2 - 0.05 for m in self.cfg["camo_slot_m"])
	return _ORIG(self, pattern, fold(a_m * _K, ha), fold(b_m * _K, hb), edge)


bt.Palette.camo_uv = camo_uv_folded

if __name__ == "__main__":
	bl.main()

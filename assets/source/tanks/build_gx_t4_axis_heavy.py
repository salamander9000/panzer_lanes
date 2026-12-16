"""panzer_lanes garage-only Axis heavy T4 pieces (designed by the game, ADR 0065 / 0067): explicit-coordinate spec -> .glb.

    blender -b --factory-startup -P assets/source/tanks/build_gx_t4_axis_heavy.py -- \
        --spec assets/source/tanks/specs/gx_ax_heavy4.json --out assets/models/tanks/gx_ax_heavy4.glb [--variants ...] [--strict]

Ids built with it (design/models/gx_t4_axis_heavy/README.md): gx_ax_heavy4 (+ _variants), gx_ax_heavy4_cm. A thin module over
build_gx_heavy.py (Tiger running gear over build_luchs.py), everything imported unchanged. The one addition is the camo projection
(recipe /data/art/work/panzer_lanes/garage_t4/axis_camo_fix.md):

- build_tank.finalize box-projects every `base` face into the palette's camo slot in world metres (a, b = y, z-1.3 / x, z-1.3 /
  y, x by the face's main axis) and Palette.camo_uv CLAMPS outside the slot (+-3.2 / +-2.4 m): constant colour, streaks. The T4
  pieces leave the slot (hull +-3.7 m, long guns to 7.3 m, and `camo_scale` below makes the range larger still).
- Here coordinates are scaled by the spec's `camo_scale` (default 1.0; > 1 = smaller patches), shifted by `camo_offset_m`
  (default 0.0, along a, before the scale: places the fold lines) and FOLDED (mirrored) back into the slot instead of clamped.
- A fold is not linear, so a face crossing a fold line would interpolate its UVs straight across it (stretched patches, garage-t4
  final gate F1). Therefore every `base` face is first CUT at the fold planes that fall inside its node (bmesh.bisect_plane, no
  outline change), so every face lies on one side of every fold and its projection stays a pure scale.
"""
import json
import os
import sys

import bmesh
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_gx_heavy  # noqa: E402,F401  (sets the Tiger running gear on build_luchs)
import build_luchs as bl  # noqa: E402
import build_pz4g as pz  # noqa: E402
import build_tank as bt  # noqa: E402


def _spec_keys():
	argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
	if "--spec" not in argv:
		return 1.0, 0.0
	path = argv[argv.index("--spec") + 1]
	with open(path if os.path.isabs(path) else bt.repo_path(path)) as f:
		s = json.load(f)
	return float(s.get("camo_scale", 1.0)), float(s.get("camo_offset_m", 0.0))


K, OFF = _spec_keys()
MARGIN = 0.05  # metres kept off the slot edge (as the pz4g kits' fold)


def fold(x, half):
	"""x mirrored back into [-half, half] (identity inside)."""
	t = (x + half) % (4 * half)
	return (t if t < 2 * half else 4 * half - t) - half


def halves(pal):
	return [m / 2 - MARGIN for m in pal.cfg["camo_slot_m"]]


_ORIG_UV = bt.Palette.camo_uv
_ORIG_FINALIZE = bt.finalize


def camo_uv_folded(self, pattern, a_m, b_m, edge=False):
	ha, hb = halves(self)
	return _ORIG_UV(self, pattern, fold((a_m + OFF) * K, ha), fold(b_m * K, hb), edge)


def _fold_lines(lo, hi, half, shift, k):
	"""World coordinates c in (lo, hi) where (c + shift) * k = +-half, +-3 half, ... (the fold lines)."""
	out = set()
	lim = max(abs(lo), abs(hi)) + abs(shift) + 1.0
	n = 0
	while (2 * n + 1) * half / k <= lim:
		for sg in (1.0, -1.0):
			c = sg * (2 * n + 1) * half / k - shift
			if lo < c < hi:
				out.add(round(c, 6))
		n += 1
	return sorted(out)


def cut_at_folds(node, pal):
	"""Bisect the node's `base` faces at every fold plane inside their extent (world frame = build frame + node.world)."""
	bm = node.bm
	base_id = bt.PAINTS.index("base") if "base" in bt.PAINTS else None
	if base_id is None:
		return 0
	ha, hb = halves(pal)
	w = node.world
	faces = [f for f in bm.faces if f.material_index == base_id]
	if not faces:
		return 0
	vs = {v for f in faces for v in f.verts}
	lo = [min(v.co[i] + w[i] for v in vs) for i in range(3)]
	hi = [max(v.co[i] + w[i] for v in vs) for i in range(3)]
	planes = []
	planes += [(1, c) for c in _fold_lines(lo[1], hi[1], ha, OFF + node.camo_shift, K)]   # a = y (side / top faces)
	planes += [(0, c) for c in _fold_lines(lo[0], hi[0], ha, OFF + node.camo_shift, K)]   # a = x (front / rear faces)
	planes += [(0, c) for c in _fold_lines(lo[0], hi[0], hb, 0.0, K)]                     # b = x (top faces)
	planes += [(2, c) for c in _fold_lines(lo[2], hi[2], hb, -1.3, K)]                    # b = z - 1.3 (side / front faces)
	n = 0
	for axis, c in sorted(set(planes)):
		faces = [f for f in bm.faces if f.material_index == base_id]
		geom = list({e for f in faces for e in f.edges}) + list({v for f in faces for v in f.verts}) + faces
		no = Vector((0, 0, 0))
		no[axis] = 1.0
		co = Vector((0, 0, 0))
		co[axis] = c - w[axis]
		bmesh.ops.bisect_plane(bm, geom=geom, dist=1e-5, plane_co=co, plane_no=no)
		n += 1
	pz.canonical_order(bm)
	return n


def finalize_cut(node, pal, paint_cfg, shading, mats):
	if paint_cfg.get("camo") and not node.explicit_uv:
		cut_at_folds(node, pal)
	return _ORIG_FINALIZE(node, pal, paint_cfg, shading, mats)


bt.Palette.camo_uv = camo_uv_folded
bt.finalize = finalize_cut

if __name__ == "__main__":
	bl.main()

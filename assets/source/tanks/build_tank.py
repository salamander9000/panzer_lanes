"""panzer_lanes tank builder: one spec JSON (+ the tank's data file) -> one .glb.

Run headless (deterministic: same spec + data + palette -> same mesh and textures):

    blender -b --factory-startup -P assets/source/tanks/build_tank.py -- \
        --spec assets/source/tanks/specs/pz4h.json --out assets/models/tanks/pz4h.glb [--detail high|low]
        [--shading soft|crisp|faceted] [--blend /data/art/work/.../x.blend]

Everything is built from primitives in this file (lofts, lathes, prisms, walls). Blender axes: +Y forward,
+X right, +Z up, origin on the ground under the hull centre; the glTF exporter turns +Y into -Z, so the front is
Godot -Z. Node contract (art_style.md): Hull (root) > Turret (pivot on the ring) > Gun (pivot on the trunnion) >
Muzzle (empty at the muzzle tip); TrackL/TrackR (material tank_track, V along the belt) and WheelsL/WheelsR (or
one node per wheel) under Hull. Spec keys: assets/source/tanks/README.md.
"""
import argparse
import json
import math
import os
import re
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from export_clean import foreign_props_stripped  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
TEX_DIR = os.path.join(REPO, "assets", "textures", "tanks")


# ----------------------------------------------------------------------------------------------- spec + data

def repo_path(p):
	return p if os.path.isabs(p) else os.path.join(REPO, p)


def load_json(p):
	with open(repo_path(p), "r", encoding="utf-8") as f:
		return json.load(f)


def resolve(v, data):
	"""Drops '_doc' style keys and replaces "data:<dotted.path>" strings with the value from the data file."""
	if isinstance(v, dict):
		return {k: resolve(x, data) for k, x in v.items() if not k.startswith("_")}
	if isinstance(v, list):
		return [resolve(x, data) for x in v]
	if isinstance(v, str) and v.startswith("data:"):
		cur = data
		for k in v[5:].split("."):
			cur = cur[k]
		if isinstance(cur, str):  # e.g. "80 @ 12 (14 in some)" -> 12
			m = re.search(r"@\s*([-0-9.]+)", cur)
			if not m:
				raise ValueError("cannot read a slope from %s = %r" % (v, cur))
			return float(m.group(1))
		return cur
	return v


# ----------------------------------------------------------------------------------------------- palette

class Palette:
	def __init__(self, cfg):
		self.cfg = cfg
		self.size = cfg["size"]
		self.sw = cfg["swatch_px"]
		self.cols = self.size // self.sw
		self.swatches = cfg["swatches"]
		self.patterns = cfg["camo_patterns"]
		self.edge = cfg.get("edge_wear")  # worn-paint twin of every swatch and camo slot (bevel faces)
		if self.edge:
			used = {sw["index"] for sw in self.swatches.values()}
			off = self.edge["swatch_index_offset"]
			clash = sorted(i + off for i in used if i + off in used or i + off >= self.cols * cfg["swatch_rows"])
			if clash:
				raise ValueError("edge_wear.swatch_index_offset puts edge swatches on used / missing cells %s" % clash)
			sw_, sh_ = cfg["camo_slot_px"]
			for pat in self.patterns.values():  # the worn twins must not overlap a camo slot in use
				ax, ay = self.slot_origin(pat["slot"])
				for q in self.patterns.values():
					bx, by, bw, bh = self.edge_slot(q["slot"])
					if ax < bx + bw and bx < ax + sw_ and ay < by + bh and by < ay + sh_:
						raise ValueError("edge_wear twin of slot %d overlaps camo slot %d" % (q["slot"], pat["slot"]))

	def srgb(self, name):
		return np.array(self.swatches[name]["srgb"], dtype=np.float64) / 255.0

	def worn(self, c):
		"""Edge-wear tone of colour(s) c (sRGB 0-1): lifted, then mixed towards the worn-paint colour."""
		e = self.edge
		t = np.array(e["toward_srgb"], dtype=np.float64) / 255.0
		return np.clip(np.clip(c * e["lift"], 0.0, 1.0) * (1.0 - e["mix"]) + t * e["mix"], 0.0, 1.0)

	def swatch_uv(self, name, edge=False):
		i = self.swatches[name]["index"]
		if edge and self.edge:
			i += self.edge["swatch_index_offset"]
		px = (i % self.cols) * self.sw + self.sw * 0.5
		py = (i // self.cols) * self.sw + self.sw * 0.5
		return (px / self.size, 1.0 - py / self.size)

	def slot_origin(self, slot):
		w, h = self.cfg["camo_slot_px"]
		x0, y0 = self.cfg["camo_slots_origin_px"]
		per_row = self.size // w
		return x0 + (slot % per_row) * w, y0 + (slot // per_row) * h

	def edge_slot(self, slot):
		"""Origin and size of the (smaller) worn twin of camo slot `slot`."""
		w, h = self.edge["camo_slot_px"]
		x0, y0 = self.edge["camo_origin_px"]
		k = self.edge["camo_slots_per_row"]
		return x0 + (slot % k) * w, y0 + (slot // k) * h, w, h

	def camo_uv(self, pattern, a_m, b_m, edge=False):
		wm, hm = self.cfg["camo_slot_m"]
		if edge and self.edge:
			x0, y0, w, h = self.edge_slot(self.patterns[pattern]["slot"])
		else:
			w, h = self.cfg["camo_slot_px"]
			x0, y0 = self.slot_origin(self.patterns[pattern]["slot"])
		px = min(max((a_m + wm / 2) / wm * w, 2.0), w - 2.0) + x0
		py = min(max((b_m + hm / 2) / hm * h, 2.0), h - 2.0) + y0
		return (px / self.size, 1.0 - py / self.size)

	# --- image generation (deterministic) ---
	def image(self):
		s = self.size
		img = np.full((s, s, 3), 0.5)
		for name, sw in self.swatches.items():
			i = sw["index"]
			x, y = (i % self.cols) * self.sw, (i // self.cols) * self.sw
			img[y:y + self.sw, x:x + self.sw] = self.srgb(name)
			if self.edge:
				j = i + self.edge["swatch_index_offset"]
				x, y = (j % self.cols) * self.sw, (j // self.cols) * self.sw
				img[y:y + self.sw, x:x + self.sw] = self.worn(self.srgb(name))
		for pid, pat in self.patterns.items():
			x0, y0 = self.slot_origin(pat["slot"])
			w, h = self.cfg["camo_slot_px"]
			img[y0:y0 + h, x0:x0 + w] = self._camo(pat, w, h)
			if self.edge:
				x0, y0, w, h = self.edge_slot(pat["slot"])
				img[y0:y0 + h, x0:x0 + w] = self.worn(self._camo(pat, w, h))
		return img

	def _camo(self, pat, w, h):
		wm, hm = self.cfg["camo_slot_m"]
		u = ((np.arange(w) + 0.5) / w - 0.5) * wm
		v = ((np.arange(h) + 0.5) / h - 0.5) * hm
		U, V = np.meshgrid(u, v)
		rng = np.random.default_rng(pat["seed"])
		ph = rng.uniform(0.0, 2.0 * math.pi, 8)
		tau = 2.0 * math.pi

		def sstep(a, b, x):
			t = np.clip((x - a) / (b - a), 0.0, 1.0)
			return t * t * (3.0 - 2.0 * t)

		if pat["kind"] == "patches":
			return self._patches(pat, U, V, ph, sstep)
		if pat["kind"] != "bands":
			raise ValueError("unknown camo kind " + pat["kind"])
		f1 = np.sin(tau * U / 1.9 + 1.2 * np.sin(tau * V / 2.3 + ph[0]) + ph[1]) \
			+ 0.45 * np.sin(tau * (U / 0.83 + V / 3.1) + ph[2])
		c1 = sstep(0.42, 0.62, f1)
		f2 = np.sin(tau * U / 1.35 + 1.5 * np.sin(tau * V / 1.7 + ph[3]) + ph[4]) \
			+ 0.4 * np.sin(tau * (U / 0.6 - V / 2.2) + ph[5])
		c2 = sstep(0.98, 1.16, f2) * (1.0 - c1)
		base = self.srgb(pat["base"])
		k1, k2 = self.srgb(pat["colours"][0]), self.srgb(pat["colours"][1])
		c0 = 1.0 - c1 - c2
		return c0[..., None] * base + c1[..., None] * k1 + c2[..., None] * k2

	def _patches(self, pat, U, V, ph, sstep):
		"""Few large soft patches; colours pulled towards the base by `strength` (low contrast)."""
		tau = 2.0 * math.pi
		k = pat.get("scale", 1.0)  # wavelength factor: < 1 = smaller patches
		f1 = np.sin(tau * U / (3.6 * k) + 1.1 * np.sin(tau * V / (2.9 * k) + ph[0]) + ph[1]) \
			+ 0.55 * np.sin(tau * (U / (2.5 * k) + V / (4.4 * k)) + ph[2])
		f2 = np.sin(tau * U / (2.7 * k) + 1.3 * np.sin(tau * V / (3.3 * k) + ph[3]) + ph[4]) \
			+ 0.5 * np.sin(tau * (U / (4.1 * k) - V / (2.6 * k)) + ph[5])
		cov = pat.get("coverage", [0.3, 0.15])
		t1 = float(np.quantile(f1, 1.0 - cov[0]))
		t2 = float(np.quantile(f2, 1.0 - cov[1] / max(1.0 - cov[0], 0.1)))
		e = pat.get("edge", 0.12)  # half width of the soft edge (in noise units): small = hard-edged
		c1 = sstep(t1 - e, t1 + e, f1)
		c2 = sstep(t2 - e, t2 + e, f2) * (1.0 - c1)
		s1, s2 = pat.get("strength", [1.0, 1.0])
		base = self.srgb(pat["base"])
		k1 = base + (self.srgb(pat["colours"][0]) - base) * s1
		k2 = base + (self.srgb(pat["colours"][1]) - base) * s2
		c0 = 1.0 - c1 - c2
		return c0[..., None] * base + c1[..., None] * k1 + c2[..., None] * k2

	def track_image(self):
		if self.cfg["track_texture"].get("kind") == "links":
			return self._track_links(self.cfg["track_texture"])
		tw, th = self.cfg["track_texture"]["size_px"]
		base = self.srgb(self.cfg["track_texture"]["base"])
		img = np.tile(base, (th, tw, 1))
		img[0:3, :] *= 0.55          # gap between links
		img[9:15, :] *= 1.28         # grouser bar, worn bright
		img[17:27, 13:19] *= 0.7     # guide horn
		img[:, 0:2] *= 0.8           # link edges
		img[:, tw - 2:tw] *= 0.8
		return np.clip(img, 0.0, 1.0)

	@staticmethod
	def _periodic_noise(w, h, cw, ch, seed):
		"""Tileable value noise (h x w, [0, 1]) on a cw x ch lattice that wraps at the image borders."""
		rng = np.random.default_rng(seed)
		lat = rng.uniform(0.0, 1.0, (ch, cw))
		y = (np.arange(h) + 0.5) / h * ch
		x = (np.arange(w) + 0.5) / w * cw
		y0, x0 = np.floor(y).astype(int), np.floor(x).astype(int)
		fy, fx = y - y0, x - x0
		fy, fx = fy * fy * (3 - 2 * fy), fx * fx * (3 - 2 * fx)
		a = lat[y0[:, None] % ch, x0[None, :] % cw]
		b = lat[y0[:, None] % ch, (x0[None, :] + 1) % cw]
		c = lat[(y0[:, None] + 1) % ch, x0[None, :] % cw]
		d = lat[(y0[:, None] + 1) % ch, (x0[None, :] + 1) % cw]
		top = a + (b - a) * fx[None, :]
		bot = c + (d - c) * fx[None, :]
		return top + (bot - top) * fy[:, None]

	def _track_links(self, t):
		"""Generic link tile (one link per tile, rows = V along the belt, columns = U across the track): dark gap
		with the pin, link plate with a raised grouser bar (worn bright top edge, shadow behind), two dark
		recesses either side of the centre guide, darker edge connectors, tileable dirt. Works for steel and
		rubber-block tracks alike (one shared track.png). Fractions of the tile in palette.json track_texture."""
		w, h = t["size_px"]
		base = self.srgb(t["base"])
		v = (np.arange(h) + 0.5) / h
		u = (np.arange(w) + 0.5) / w
		V, U = np.meshgrid(v, u, indexing="ij")
		k = np.ones((h, w))

		def band(x, a, b):
			return (x >= a) & (x < b)
		g0, g1 = t["gap_v"]
		gap = band(V, g0, g1)
		k[gap] *= t["gap_k"]
		pv = (g0 + g1) / 2
		pin = band(V, pv - t["pin_w"] / 2, pv + t["pin_w"] / 2)
		ends = (U < t["end_u"]) | (U > 1.0 - t["end_u"])
		k[pin & ends] = t["pin_end_k"]          # pin ends / end connectors at the edges
		k[pin & ~ends] = t["pin_k"]             # the pin itself, seen through the gap
		e0, e1 = t["edge_u"]
		k[~gap & (band(U, e0, e1) | band(1.0 - U, e0, e1))] *= t["edge_k"]
		gr0, gr1 = t["grouser_v"]
		hl = t["grouser_highlight_v"]
		k[band(V, gr0, gr0 + hl) & ~ends] *= t["grouser_top_k"]       # worn leading edge of the bar
		k[band(V, gr0 + hl, gr1) & ~ends] *= t["grouser_k"]
		k[band(V, gr1, gr1 + t["shadow_v"]) & ~ends] *= t["shadow_k"]  # shadow behind the bar
		for u0, u1 in t["recess_u"]:
			r = band(U, u0, u1) & band(V, *t["recess_v"])
			k[r] *= t["recess_k"]
		c0, c1 = t["guide_u"]
		k[band(U, c0, c1) & ~gap] *= t["guide_k"]
		# dirt: tileable noise darkening, plus a mud tint that collects in gaps and recesses
		n1 = self._periodic_noise(w, h, 8, 8, t["seed"])
		n2 = self._periodic_noise(w, h, 21, 21, t["seed"] + 1)
		n = 0.6 * n1 + 0.4 * n2
		k *= 1.0 - t["dirt_dark"] + 2 * t["dirt_dark"] * n
		img = base[None, None, :] * k[..., None]
		low = np.clip((1.0 - k) * 1.6, 0.0, 1.0)  # recesses / gaps hold more dirt than worn tops
		mud = np.clip(t["mud_amount"] * (0.4 + 0.6 * low) * (0.5 + n), 0.0, 1.0)
		mud[k > 1.25] *= 0.3
		mc = self.srgb(t["mud"])
		img = img * (1 - mud[..., None]) + mc[None, None, :] * (0.55 + 0.45 * n[..., None]) * mud[..., None]
		return np.clip(img, 0.0, 1.0)


def save_png(arr, name, path):
	h, w, _ = arr.shape
	rgba = np.ones((h, w, 4), dtype=np.float32)
	rgba[..., :3] = arr[::-1]  # Blender pixels start at the bottom row
	img = bpy.data.images.get(name) or bpy.data.images.new(name, w, h, alpha=False)
	img.pixels.foreach_set(rgba.ravel())
	os.makedirs(os.path.dirname(path), exist_ok=True)
	img.filepath_raw = path
	img.file_format = "PNG"
	img.save()
	return img


# ----------------------------------------------------------------------------------------------- geometry

PAINTS = []  # global paint list; face.material_index = index in here until finalize


def pid(name):
	if name not in PAINTS:
		PAINTS.append(name)
	return PAINTS.index(name)


def axis_frame(origin, direction):
	"""Matrix whose local Z runs along direction (no mirroring)."""
	z = Vector(direction).normalized()
	ref = Vector((0, 0, 1)) if abs(z.z) < 0.9 else Vector((1, 0, 0))
	x = ref.cross(z).normalized()
	y = z.cross(x)
	m = Matrix((x, y, z)).transposed().to_4x4()
	m.translation = Vector(origin)
	return m


def frame(origin, x, y, z):
	m = Matrix((Vector(x), Vector(y), Vector(z))).transposed().to_4x4()
	m.translation = Vector(origin)
	return m


def rect(sx, sy):
	return [(-sx / 2, -sy / 2), (sx / 2, -sy / 2), (sx / 2, sy / 2), (-sx / 2, sy / 2)]


def circle(r, n, phase=0.5):
	return [(r * math.cos(2 * math.pi * (i + phase) / n), r * math.sin(2 * math.pi * (i + phase) / n)) for i in range(n)]


def inset(poly, d):
	"""Offset every edge of a CCW polygon inward by d[i] (edge i = poly[i] -> poly[i+1])."""
	n = len(poly)
	lines = []
	for i in range(n):
		p, q = Vector(poly[i]), Vector(poly[(i + 1) % n])
		t = (q - p).normalized()
		nrm = Vector((-t.y, t.x))
		lines.append((p + nrm * d[i], t))
	out = []
	for i in range(n):
		(p1, t1), (p2, t2) = lines[i - 1], lines[i]
		den = t1.x * t2.y - t1.y * t2.x
		s = ((p2 - p1).x * t2.y - (p2 - p1).y * t2.x) / den
		out.append(tuple(p1 + t1 * s))
	return out


class Node:
	"""One output object. Geometry is added in the node's build frame; `world` = build frame origin in the
	rest pose (for the camo projection); `origin` = the object origin inside the build frame."""

	def __init__(self, name, world=(0, 0, 0), origin=(0, 0, 0), grime=1.0, camo_shift=0.0, material="tank_palette"):
		self.name = name
		self.bm = bmesh.new()
		self.uv = self.bm.loops.layers.uv.verify()
		self.bm.faces.layers.int.new("edge")  # bevel-face tag (adding a layer later would invalidate face refs)
		self.world = Vector(world)
		self.origin = Vector(origin)
		self.grime = grime
		self.camo_shift = camo_shift
		self.material = material
		self.explicit_uv = set()

	# --- primitives (each returns its faces) ---
	def loft(self, rings, m=Matrix(), paints="base", cap0=None, cap1=None, closed=True):
		vs = [[self.bm.verts.new(m @ Vector((p[0], p[1], z))) for p in poly] for poly, z in rings]
		flip = m.to_3x3().determinant() < 0
		faces = []

		def face(vl, paint):
			f = self.bm.faces.new(vl[::-1] if flip else vl)
			f.material_index = pid(paint)
			faces.append(f)

		n = len(vs[0])
		for r in range(len(vs) - 1):
			paint = paints[r] if isinstance(paints, list) else paints
			for i in range(n if closed else n - 1):
				j = (i + 1) % n
				face([vs[r][i], vs[r][j], vs[r + 1][j], vs[r + 1][i]], paint)
		if cap0:
			face(vs[0][::-1], cap0)
		if cap1:
			face(vs[-1], cap1)
		return faces

	def box(self, center, size, paint="base", m=None, bevel=0.0, segs=1):
		mm = (m if m is not None else Matrix()) @ Matrix.Translation(Vector(center))
		f = self.loft([(rect(size[0], size[1]), -size[2] / 2), (rect(size[0], size[1]), size[2] / 2)], mm, paint, paint, paint)
		return self.bevel(f, bevel, segs)

	def box_minmax(self, lo, hi, paint="base", bevel=0.0, segs=1):
		c = [(a + b) / 2 for a, b in zip(lo, hi)]
		s = [b - a for a, b in zip(lo, hi)]
		return self.box(c, s, paint, bevel=bevel, segs=segs)

	def frustum(self, poly, z0, h, slopes, paint="base", cap0="base", cap1="base", m=Matrix(), bevel=0.0):
		top = inset(poly, [h * math.tan(math.radians(s)) for s in slopes])
		return self.bevel(self.loft([(poly, z0), (top, z0 + h)], m, paint, cap0, cap1), bevel)

	def lathe(self, profile, m, segs, paints="base", cap0=None, cap1=None, phase=0.5):
		"""profile: [(radius, axial)] along local Z of m."""
		return self.loft([(circle(r, segs, phase), a) for r, a in profile], m, paints, cap0, cap1)

	def cyl(self, p0, p1, r, segs, paint="base", caps=True, r1=None):
		d = Vector(p1) - Vector(p0)
		m = axis_frame(p0, d)
		return self.lathe([(r, 0.0), (r1 if r1 is not None else r, d.length)], m, segs, paint,
						  paint if caps else None, paint if caps else None)

	def prism_yz(self, profile, x0, x1, paint="base", cap="base", bevel=0.0):
		"""Side-profile polygon [(y, z)] (CCW seen from +X) extruded from x0 to x1."""
		m = frame((0, 0, 0), (0, 1, 0), (0, 0, 1), (1, 0, 0))
		return self.bevel(self.loft([(profile, x0), (profile, x1)], m, paint, cap, cap), bevel)

	def prism(self, poly, depth, m, paint="base", cap="base", bevel=0.0):
		return self.bevel(self.loft([(poly, 0.0), (poly, depth)], m, paint, cap, cap), bevel)

	def wall(self, pts, z0, z1, t, paint="base", m=Matrix(), bevel=0.0):
		"""Open polyline in plan [(x, y)] -> plate of thickness t from z0 to z1 (mitred corners)."""
		n = len(pts)
		P = [Vector(p) for p in pts]
		outer, inner = [], []
		for i in range(n):
			ts = []
			if i > 0:
				ts.append((P[i] - P[i - 1]).normalized())
			if i < n - 1:
				ts.append((P[i + 1] - P[i]).normalized())
			nn = [Vector((-t_.y, t_.x)) for t_ in ts]
			k = (nn[0] + nn[-1]).normalized()
			scale = 1.0 / max(k.dot(nn[0]), 0.3)
			outer.append(P[i] + k * (t / 2 * scale))
			inner.append(P[i] - k * (t / 2 * scale))
		ring = [tuple(v) for v in outer] + [tuple(v) for v in reversed(inner)]
		faces = self.loft([(ring, z0), (ring, z1)], m, paint, paint, paint)
		bmesh.ops.recalc_face_normals(self.bm, faces=faces)
		return self.bevel(faces, bevel)

	def flat(self, poly, m, paint):
		vs = [self.bm.verts.new(m @ Vector((p[0], p[1], 0.0))) for p in poly]
		f = self.bm.faces.new(vs)
		f.material_index = pid(paint)
		return [f]

	def bevel(self, faces, w, segs=1, angle=30.0):
		if w <= 0 or not faces:
			return faces
		edges = set()
		for f in faces:
			for e in f.edges:
				if e.is_manifold and e.calc_face_angle(0.0) > math.radians(angle):
					edges.add(e)
		if not edges:
			return faces
		res = bmesh.ops.bevel(self.bm, geom=list(edges), offset=w, offset_type="OFFSET", segments=segs,
							  profile=0.5, affect="EDGES", clamp_overlap=True, material=-1)
		lay = self.edge_layer()
		for f in res.get("faces", []):  # tag bevel faces: finalize() gives the convex ones the worn-edge tone
			f[lay] = 1
		return [f for f in faces if f.is_valid] + list(res.get("faces", []))

	def edge_layer(self):
		"""Face int layer 'edge' (1 = bevel face). Copied by bmesh duplicate, so repeated / mirrored parts keep it."""
		return self.bm.faces.layers.int["edge"]

	def convex(self, pts, paint="base", dissolve_deg=0.5):
		"""Convex hull of explicit points; coplanar triangles merged back into flat n-gon plates."""
		vs = [self.bm.verts.new(Vector(p)) for p in pts]
		res = bmesh.ops.convex_hull(self.bm, input=vs, use_existing_faces=False)
		junk = [g for g in res["geom_interior"] + res["geom_unused"] if isinstance(g, bmesh.types.BMVert)]
		if junk:
			bmesh.ops.delete(self.bm, geom=junk, context="VERTS")
		faces = [g for g in res["geom"] if isinstance(g, bmesh.types.BMFace) and g.is_valid]
		edges = list({e for f in faces for e in f.edges})
		verts = list({v for f in faces for v in f.verts})
		bmesh.ops.dissolve_limit(self.bm, angle_limit=math.radians(dissolve_deg), use_dissolve_boundaries=False,
									   verts=verts, edges=edges, delimit=set())
		faces = list({f for v in verts if v.is_valid for f in v.link_faces})
		for f in faces:
			f.material_index = pid(paint)
		bmesh.ops.recalc_face_normals(self.bm, faces=faces)
		return faces


# ----------------------------------------------------------------------------------------------- the builder

class TankBuilder:
	def __init__(self, spec, data, pal, detail):
		self.s = spec
		self.d = data
		self.pal = pal
		self.lod = detail
		self.det = spec["detail_levels"][detail]
		self.details = {d["part"]: d for d in spec["details"] if d.get("lod", "both") == "both" or d["lod"] == detail}
		self.bev = self.det["bevel"]
		self.bev_s = 0.012 if self.det["bevel_small"] else 0.0
		h = spec["hull"]
		self.L, self.W, self.roof = h["length"], h["width"], h["roof_z"]
		self.hw = self.W / 2
		self.tw = spec["running_gear"]["track"]["width"]
		self.lw = h.get("lower_width", self.W - 2 * self.tw) / 2
		self.tc = self.hw - self.tw / 2  # track centre x
		self.nodes = {}

	def has(self, part):
		return part in self.details

	# ------------------------------------------------------------------ hull
	def hull_profile(self):
		h = self.s["hull"]
		belly = h["belly_z"]
		pts = [(0.0, belly)]
		for p in h["front_plates"]:
			y, z = pts[-1]
			lean = -1.0 if p.get("lean") == "out" else 1.0
			pts.append((y - lean * p["rise"] * math.tan(math.radians(p["slope_deg"])), z + p["rise"]))
		shift = self.L / 2 - max(y for y, _ in pts)
		front = [(y + shift, z) for y, z in pts]
		deck = self.roof - h["engine_deck_drop"]
		rpts = [(0.0, belly)]
		for p in h["rear_plates"]:
			y, z = rpts[-1]
			rise = deck - z if p["rise"] == "to_deck" else p["rise"]
			rpts.append((y + rise * math.tan(math.radians(p["slope_deg"])), z + rise))
		shift = -self.L / 2 + h["rear_overhang"] - min(y for y, _ in rpts)
		rear = [(y + shift, z) for y, z in rpts]
		return front, rear, deck

	def rear_y_at(self, z):
		_, rear, _ = self.hull_profile()
		for (y0, z0), (y1, z1) in zip(rear, rear[1:]):
			if z0 <= z <= z1:
				return y0 + (y1 - y0) * (z - z0) / (z1 - z0)
		return rear[-1][0]

	def build_hull(self):
		hn = Node("Hull")
		self.nodes["Hull"] = hn
		h = self.s["hull"]
		front, rear, deck = self.hull_profile()
		self.front, self.rear, self.deck = front, rear, deck
		ss = h["superstructure"]
		sr = ss["rear_y"]
		g_top = front[-1]
		# lower hull: CCW seen from +X (y right, z up)
		prof = [rear[0]] + front + [(sr, g_top[1]), (sr, deck)] + list(reversed(rear[1:]))
		hn.prism_yz(prof, -self.lw, self.lw, bevel=self.bev)
		# superstructure (sponsons over the tracks)
		fz = h["fender_z"]
		fs = math.tan(math.radians(ss["front_slope_deg"]))
		y_front = g_top[0] + (g_top[1] - fz) * fs
		self.super_front = lambda z: g_top[0] - (z - g_top[1]) * fs
		poly = [(-self.hw, sr), (self.hw, sr), (self.hw, y_front), (-self.hw, y_front)]
		hn.frustum(poly, fz, self.roof - fz, [0, ss["side_slope_deg"], ss["front_slope_deg"], ss["side_slope_deg"]],
				   bevel=self.bev)
		# fenders
		fd = self.s["fenders"]
		for sx in (-1, 1):
			x0, x1 = sorted((sx * self.lw, sx * self.hw))
			hn.box_minmax((x0, y_front - 0.1, fz - 0.03), (x1, fd["front_y"], fz), bevel=self.bev_s)
			hn.box_minmax((x0, fd["rear_y"], fz - 0.03), (x1, sr + 0.05, fz), bevel=self.bev_s)
			fl, drop = fd["front_flap"]
			hn.prism_yz([(fd["front_y"] - 0.02, fz - 0.03), (fd["front_y"] + fl, fz - drop - 0.03),
						 (fd["front_y"] + fl, fz - drop), (fd["front_y"] - 0.02, fz)], x0, x1)
		self.build_skirts(hn)
		self.build_hull_details(hn)
		self.build_running_gear(hn)

	def plate_frame(self, a, b, t, x=0.0):
		"""Frame on the hull-profile segment a->b (y, z points): X = world X, Z = outward normal,
		origin at fraction t along the segment."""
		dy, dz = b[0] - a[0], b[1] - a[1]
		ln = math.hypot(dy, dz)
		n = Vector((0, dz / ln, -dy / ln))
		if n.y < 0 and n.z < 0:
			n = -n
		yv = n.cross(Vector((1, 0, 0)))
		o = Vector((x, a[0] + dy * t, a[1] + dz * t))
		return frame(o, (1, 0, 0), yv, n)

	def build_skirts(self, hn):
		sk = self.s["skirts"]["hull"]
		n = sk["plates"]
		gap = sk["plate_gap"]
		ln = (sk["front_y"] - sk["rear_y"] - gap * (n - 1)) / n
		z0, z1 = sk["z"]
		x_in = self.hw + sk["gap"]
		self.skirt_x = x_in + sk["thickness"]
		self.skirt_plates = []
		for side in (-1, 1):
			for i in range(n):
				if [side, i] in sk.get("missing_plates", []):
					continue
				yf = sk["front_y"] - i * (ln + gap)
				yr = yf - ln
				if i == 0:
					prof = [(yr, z0), (yf - 0.28, z0), (yf, z0 + 0.32), (yf, z1), (yr, z1)]
				elif i == n - 1:
					prof = [(yr + 0.12, z0), (yf, z0), (yf, z1), (yr, z1), (yr, z0 + 0.12)]
				else:
					prof = [(yr, z0), (yf, z0), (yf, z1), (yr, z1)]
				x0, x1 = sorted((side * x_in, side * self.skirt_x))
				hn.prism_yz(prof, x0, x1, bevel=self.bev_s)
				self.skirt_plates.append((side, i, (yf + yr) / 2))
			# rail on top
			x0, x1 = sorted((side * (self.hw + 0.04), side * x_in))
			hn.box_minmax((x0, sk["rear_y"] + 0.05, z1 - 0.07), (x1, sk["front_y"] - 0.05, z1 - 0.02))
			if self.has("skirt_brackets"):
				for y in (1.85, 0.6, -0.7, -2.0):
					x0, x1 = sorted((side * (self.hw - 0.02), side * (self.hw + 0.05)))
					hn.box_minmax((x0, y - 0.03, z1 - 0.14), (x1, y + 0.03, z1 - 0.04))

	def build_hull_details(self, hn):
		front, rear, deck = self.front, self.rear, self.deck
		fz = self.s["hull"]["fender_z"]
		ss = self.s["hull"]["superstructure"]
		lean = math.radians(ss["front_slope_deg"])
		def fp(x, z):
			y = self.super_front(z)
			n = Vector((0, math.cos(lean), math.sin(lean)))
			yv = n.cross(Vector((1, 0, 0)))
			return frame((x, y, z), (1, 0, 0), yv, n)

		if self.has("driver_visor"):
			hn.box((0, 0, 0.03), (0.40, 0.17, 0.08), m=fp(-0.58, 1.40), bevel=self.bev_s)
			hn.box((0, 0, 0.075), (0.26, 0.035, 0.02), "glass", m=fp(-0.58, 1.40))
		if self.has("hull_mg_ball"):
			m = fp(0.56, 1.38)
			hn.lathe([(0.15, -0.02), (0.15, 0.05), (0.12, 0.11), (0.07, 0.13)], m, self.det["small_segs"] + 2,
					 cap1="base")
			if self.lod == "high":
				hn.cyl(m @ Vector((0, 0, 0.12)), m @ Vector((0, 0, 0.36)), 0.02, 6, "steel_dark")
		if self.has("roof_hatches"):
			for x in (-0.56, 0.56):
				hn.box((x, 1.98, self.roof + 0.02), (0.50, 0.44, 0.04), bevel=self.bev_s)
				if self.lod == "high":
					hn.box((x, 2.21, self.roof + 0.03), (0.30, 0.05, 0.05), "steel_dark")
		gl0, gl1 = front[-2], front[-1]
		if self.has("glacis_hatches"):
			for x in (-0.44, 0.44):
				hn.box((0, 0, 0.015), (0.62, 0.30, 0.035), m=self.plate_frame(gl0, gl1, 0.5, x), bevel=self.bev_s)
		if self.has("spare_tracks_nose"):
			d = self.details["spare_tracks_nose"]
			n0, n1 = front[-3], front[-2]
			cols, rows = d["cols"], d["rows"]
			lw, lh = 0.40, 0.15
			for r in range(rows):
				for c in range(cols):
					x = (c - (cols - 1) / 2) * (lw + 0.03)
					t = 0.5 + (r - (rows - 1) / 2) * (lh + 0.02) / math.dist(n0, n1)
					hn.box((0, 0, 0.022), (lw, lh, 0.045), "track_steel", m=self.plate_frame(n0, n1, t, x),
						   bevel=self.bev_s)
			if self.lod == "high":
				hn.box((0, 0, 0.05), (cols * (lw + 0.03), 0.04, 0.03), "steel_dark",
					   m=self.plate_frame(n0, n1, 0.5, 0.0))
		if self.has("headlight"):
			p = Vector((-1.16, self.super_front(fz) + 0.12, fz + 0.10))
			hn.box_minmax((p.x - 0.03, p.y - 0.04, fz), (p.x + 0.03, p.y + 0.04, fz + 0.04), "steel_dark")
			m = axis_frame(p, (0, 1, 0))
			hn.lathe([(0.075, -0.06), (0.085, 0.06), (0.07, 0.08)], m, 8, ["base", "base"], cap0="base", cap1="glass")
		if self.has("tow_hooks"):
			lf0, lf1 = front[0], front[1]
			for x in (-0.82, 0.82):
				hn.box((0, 0, 0.06), (0.10, 0.16, 0.12), "base", m=self.plate_frame(lf0, lf1, 0.6, x))
		if self.has("engine_deck_hatches"):
			for x in (-0.48, 0.48):
				hn.box((x, -1.55, deck + 0.018), (0.82, 0.74, 0.036), bevel=self.bev_s)
				hn.box((x, -2.42, deck + 0.012), (0.78, 0.36, 0.024), "grille")
		if self.has("muffler"):
			z = 0.86
			r = 0.16
			y = self.rear_y_at(z) - r - 0.02
			y = max(y, -self.L / 2 + r)
			hn.cyl((-0.42, y, z), (0.62, y, z), r, self.det["small_segs"] + 2, "rust")
			hn.cyl((0.42, y, z + r - 0.02), (0.42, y + 0.02, z + r + 0.22), 0.045, 6, "steel_dark")
			hn.cyl((-0.70, y + 0.06, z + 0.02), (-1.0, y + 0.06, z + 0.02), 0.085, 6, "rust")
			# muffler brackets
			for x in (-0.25, 0.45):
				hn.box_minmax((x - 0.03, y, z - 0.03), (x + 0.03, self.rear_y_at(z) + 0.05, z + 0.03), "steel_dark")
		if self.has("jack_rear"):
			z = 1.30
			hn.box((-0.62, self.rear_y_at(z) - 0.07, z), (0.30, 0.12, 0.22), "base", bevel=self.bev_s)
		if self.has("tools_fenders"):
			fz2 = fz
			# left fender: shovel, crowbar, axe
			hn.box_minmax((-1.40, -2.50, fz2), (-1.33, -1.20, fz2 + 0.04), "wood")
			hn.box_minmax((-1.42, -1.20, fz2), (-1.30, -0.95, fz2 + 0.025), "metal_worn")
			hn.box_minmax((-1.27, -2.70, fz2), (-1.22, -1.20, fz2 + 0.04), "steel_dark")
			hn.box_minmax((-1.20, -2.10, fz2), (-1.14, -1.40, fz2 + 0.04), "wood")
			# right fender: extinguisher, wire cutter, track jack
			hn.cyl((1.25, -1.10, fz2 + 0.08), (1.25, -1.70, fz2 + 0.08), 0.08, 8, "base")
			hn.box_minmax((1.15, -2.70, fz2), (1.40, -2.10, fz2 + 0.14), "base", bevel=self.bev_s)
			hn.box_minmax((1.30, -2.05, fz2), (1.38, -1.80, fz2 + 0.05), "steel_dark")
		if self.has("antenna"):
			d = self.details["antenna"]
			p0 = Vector((1.18, -0.98, fz))
			hn.box_minmax((p0.x - 0.05, p0.y - 0.05, fz), (p0.x + 0.05, p0.y + 0.05, fz + 0.12), "steel_dark")
			tip = p0 + Vector((0.0, -0.17, d["length"]))
			hn.cyl(p0 + Vector((0, 0, 0.1)), tip, 0.012, 4, "steel_dark", r1=0.006)

	# ------------------------------------------------------------------ running gear
	def track_outline(self, rg):
		"""Convex loop (y, z) of the track's inner surface around sprocket, idler, wheels and rollers, CCW
		seen from +X, evenly resampled. Returns points, cumulative lengths, perimeter."""
		t = rg["track"]["thickness"]
		circles = []
		sp, idl, rw, rr = rg["sprocket"], rg["idler"], rg["road_wheels"], rg["return_rollers"]
		circles.append((sp["y"], sp["z"], sp["diameter"] / 2 * 0.9))
		circles.append((idl["y"], idl["z"], idl["diameter"] / 2))
		for y, z, r in self.wheel_list(rg):
			circles.append((y, z, r))
		for y, z in self.roller_list(rg):
			circles.append((y, z, rr["diameter"] / 2))
		pts = []
		for cy, cz, r in circles:
			for i in range(64):
				a = 2 * math.pi * i / 64
				pts.append((round(cy + r * math.cos(a), 6), round(cz + r * math.sin(a), 6)))
		pts = sorted(set(pts))

		def cross(o, a, b):
			return (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0])

		lower, upper = [], []
		for p in pts:
			while len(lower) >= 2 and cross(lower[-2], lower[-1], p) <= 0:
				lower.pop()
			lower.append(p)
		for p in reversed(pts):
			while len(upper) >= 2 and cross(upper[-2], upper[-1], p) <= 0:
				upper.pop()
			upper.append(p)
		hull = lower[:-1] + upper[:-1]  # CCW
		# start at the rear end of the bottom run so the seam hides behind the idler
		segl = [math.dist(hull[i], hull[(i + 1) % len(hull)]) for i in range(len(hull))]
		per = sum(segl)
		n = self.det["track_points"]
		out = []
		acc, k = 0.0, 0
		for j in range(n):
			target = per * j / n
			while acc + segl[k] < target:
				acc += segl[k]
				k += 1
			f = (target - acc) / segl[k]
			a, b = hull[k], hull[(k + 1) % len(hull)]
			out.append((a[0] + (b[0] - a[0]) * f, a[1] + (b[1] - a[1]) * f))
		return out, per, t

	def wheel_list(self, rg):
		rw = rg["road_wheels"]
		r = rw["diameter"] / 2
		z = r + rg["track"]["thickness"]
		if rw["arrangement"] == "bogie_pairs":
			ys = [c + s * rw["pair_spacing"] / 2 for c in rw["bogie_y"] for s in (1, -1)]
		elif rw["arrangement"] == "list":
			ys = rw["y"]
		else:
			raise ValueError("road_wheels.arrangement %r not built yet (interleaved: planned)" % rw["arrangement"])
		return [(y, z, r) for y in ys]

	def roller_list(self, rg):
		rr = rg["return_rollers"]
		sp, idl = rg["sprocket"], rg["idler"]
		a = (sp["y"], sp["z"] + sp["diameter"] / 2 * 0.9)
		b = (idl["y"], idl["z"] + idl["diameter"] / 2)
		out = []
		for y in rr["y"]:
			if rr["z"] == "auto":
				zl = a[1] + (b[1] - a[1]) * (y - a[0]) / (b[0] - a[0])
				out.append((y, zl - rr["diameter"] / 2 + 0.012))
			else:
				out.append((y, rr["z"]))
		return out

	def build_running_gear(self, hn):
		rg = self.s["running_gear"]
		per_wheel = rg.get("wheels_split", "side") == "per_wheel"
		outline, per, t = self.track_outline(rg)
		links = max(1, round(per / rg["track"]["link_pitch"]))
		self.link_pitch = per / links
		n = len(outline)
		# outward normals (CCW loop -> outward = right of the direction)
		nrm = []
		for i in range(n):
			a, b = Vector(outline[i - 1]), Vector(outline[(i + 1) % n])
			d = (b - a).normalized()
			nrm.append(Vector((d.y, -d.x)))
		for side, nm in ((-1, "TrackL"), (1, "TrackR")):
			tn = Node(nm, material="tank_track")
			self.nodes[nm] = tn
			xa, xb = side * (self.hw - self.tw), side * self.hw
			ring = []
			for i in range(n):
				p = Vector(outline[i])
				o = p + nrm[i] * t
				ring.append((
					tn.bm.verts.new((xa, o.x, o.y)), tn.bm.verts.new((xb, o.x, o.y)),
					tn.bm.verts.new((xb, p.x, p.y)), tn.bm.verts.new((xa, p.x, p.y))))
			# per-vertex arc length (V = s / pitch, one link per texture tile)
			s_acc = [per * i / n for i in range(n)] + [per]
			uvs_u = [0.0, 1.0, 1.0, 0.0]
			faces = []
			for i in range(n):
				j = (i + 1) % n
				vi, vj = s_acc[i] / self.link_pitch, s_acc[i + 1] / self.link_pitch
				for k in range(4):
					k2 = (k + 1) % 4
					f = tn.bm.faces.new((ring[i][k], ring[j][k], ring[j][k2], ring[i][k2]))
					f.material_index = pid("track_tex")
					faces.append(f)
					if k in (0, 2):  # outer (0-1) and inner (2-3) surfaces span the width
						u0, u1 = uvs_u[k], uvs_u[k2]
					else:            # side faces: a thin column at the edge of the tile
						u0, u1 = 0.0, 0.06
					for loop, uv in zip(f.loops, ((u0, vi), (u0, vj), (u1, vj), (u1, vi))):
						loop[tn.uv].uv = uv
			bmesh.ops.recalc_face_normals(tn.bm, faces=faces)
			tn.explicit_uv = True

			# wheels: road wheels, rollers, sprocket, idler
			wn_side = None
			if not per_wheel:
				wn_side = Node("Wheels" + ("L" if side < 0 else "R"), grime=0.9)
				self.nodes[wn_side.name] = wn_side
			idx = [0]

			def wnode(kind, y, z):
				if wn_side:
					return wn_side
				name = "Wheels%s_%s%d" % ("L" if side < 0 else "R", kind, idx[0])
				idx[0] += 1
				nd = Node(name, origin=(side * self.tc, y, z), grime=0.9)
				self.nodes[name] = nd
				return nd

			out_dir = Vector((side, 0, 0))
			rw = rg["road_wheels"]
			w = rw["width"]
			segs = self.det["wheel_segs"]
			for y, z, r in self.wheel_list(rg):
				nd = wnode("road", y, z)
				m = axis_frame((side * self.tc, y, z), out_dir)
				if self.lod == "high":
					nd.lathe([(r, -w / 2), (r, w / 2 - 0.02), (r - 0.04, w / 2), (0.11, w / 2 - 0.015),
							  (0.075, w / 2 + 0.04)],
							 m, segs, ["rubber", "rubber", "base", "base"], cap1="base")
				else:
					nd.lathe([(r, -w / 2), (r, w / 2), (0.09, w / 2 + 0.03)], m, segs, ["rubber", "base"], cap1="base")
			# bogies (static, on the hull)
			if rw["arrangement"] == "bogie_pairs":
				for c in rw["bogie_y"]:
					x0, x1 = sorted((side * (self.lw - 0.02), side * (self.tc - 0.02)))
					zc = rw["diameter"] / 2 + rg["track"]["thickness"]
					hn.box_minmax((x0, c - 0.12, zc - 0.05), (x1, c + 0.12, zc + 0.22), "base", bevel=self.bev_s)
					x0, x1 = sorted((side * (self.lw), side * (self.tc + 0.06)))
					hn.box_minmax((x0, c - 0.30, zc + rw["diameter"] / 2 + 0.03), (x1, c + 0.30, zc + rw["diameter"] / 2 + 0.10),
								  "steel_dark")
			rr = rg["return_rollers"]
			for y, z in self.roller_list(rg):
				nd = wnode("roller", y, z)
				m = axis_frame((side * self.tc, y, z), out_dir)
				r = rr["diameter"] / 2
				bx0, bx1 = sorted((side * (self.lw - 0.02), side * (self.tc - rr["width"] / 2)))
				hn.box_minmax((bx0, y - 0.04, z - 0.04), (bx1, y + 0.04, z + 0.04), "steel_dark")
				nd.lathe([(r, -rr["width"] / 2), (r, rr["width"] / 2), (0.05, rr["width"] / 2 + 0.03)], m,
						 self.det["small_segs"], ["rubber", "base"], cap1="base")
			sp = rg["sprocket"]
			nd = wnode("sprocket", sp["y"], sp["z"])
			m = axis_frame((side * self.tc, sp["y"], sp["z"]), out_dir)
			rs = sp["diameter"] / 2
			nt = sp["teeth"] if self.lod == "high" else sp["teeth"] // 2
			star = []
			for i in range(nt * 2):
				a = math.pi * i / nt
				rr_ = rs if i % 2 == 0 else rs * 0.86
				star.append((rr_ * math.cos(a), rr_ * math.sin(a)))
			discs = (-0.07, 0.07) if self.lod == "high" else (0.0,)
			for a0 in discs:
				dm = m @ Matrix.Translation((0, 0, a0 - 0.03))
				nd.prism(star, 0.06, dm, "base", "base")
			nd.lathe([(rs * 0.72, -0.12), (rs * 0.72, 0.12), (0.17, 0.17), (0.10, 0.24)], m, segs,
					 ["base", "base", "base"], cap1="steel_dark")
			idl = rg["idler"]
			nd = wnode("idler", idl["y"], idl["z"])
			m = axis_frame((side * self.tc, idl["y"], idl["z"]), out_dir)
			ri = idl["diameter"] / 2
			if self.lod == "high":
				nd.lathe([(ri, -0.13), (ri, 0.11), (ri - 0.05, 0.13), (ri - 0.07, 0.06), (0.13, 0.06), (0.10, 0.17)],
						 m, segs, ["base", "base", "base", "grille", "base"], cap1="steel_dark")
			else:
				nd.lathe([(ri, -0.13), (ri, 0.12), (0.10, 0.16)], m, segs, ["base", "base"], cap1="steel_dark")

	# ------------------------------------------------------------------ turret
	def build_turret(self):
		t = self.s["turret"]
		if t["shape"] != "box_faceted":
			raise ValueError("turret.shape %r not built yet (cast_round: planned for the M4)" % t["shape"])
		self.turret_world = Vector((t["pivot_x"], t["pivot_y"], t["ring_z"]))
		tn = Node("Turret", world=self.turret_world, camo_shift=1.7)
		self.nodes["Turret"] = tn
		fy, fh, cy = t["front_y"], t["front_half_width"], t["cheek_y"]
		hw = t["width"] / 2
		ry = fy - t["length"]
		rc = t["rear_chamfer"]
		sl = t["slopes"]
		poly = [(-hw + rc, ry), (hw - rc, ry), (hw, ry + rc), (hw, cy), (fh, fy), (-fh, fy), (-hw, cy), (-hw, ry + rc)]
		slopes = [sl["rear"], sl["rear"], sl["side"], sl["cheek"], sl["front"], sl["cheek"], sl["side"], sl["rear"]]
		h = t["height"]
		tn.frustum(poly, 0.0, h, slopes, bevel=self.bev)
		self.turret_top = inset(poly, [h * math.tan(math.radians(s)) for s in slopes])
		# ring collar
		tn.lathe([(0.80, -0.03), (0.80, 0.02)], Matrix(), 16 if self.lod == "high" else 10, "base")
		# cupola
		c = t["cupola"]
		ch = c["height"]
		m = Matrix.Translation((c["x"], c["y"], 0.0))
		r = c["radius"]
		segs = self.det["small_segs"] * 2
		prof = [(r + 0.03, h - 0.02), (r + 0.03, h + 0.08), (r, h + 0.10), (r, h + 0.14), (r, h + 0.20),
				(r, h + 0.25), (r - 0.04, h + 0.28), (r - 0.11, h + ch)]
		paints = ["base", "base", "base", "glass", "base", "base", "base"]
		if self.lod == "low":
			prof = [(r + 0.03, h - 0.02), (r + 0.03, h + 0.10), (r, h + 0.14), (r, h + 0.20), (r, h + 0.25),
					(r - 0.11, h + ch)]
			paints = ["base", "base", "glass", "base", "base"]
		tn.lathe(prof, m, segs, paints, cap1="base")
		if self.lod == "high":
			tn.box((c["x"] + 0.0, c["y"] + 0.0, h + ch + 0.01), (0.06, 0.40, 0.03), "steel_dark")
		# side hatches (on the sloped sides)
		side_slope = math.radians(sl["side"])
		if t.get("side_hatches"):
			for sx in (-1, 1):
				z = 0.36
				x = sx * (hw - z * math.tan(side_slope))
				n = Vector((sx * math.cos(side_slope), 0, math.sin(side_slope)))
				fm = frame((x, -0.12, z), (0, sx * 1, 0), n.cross(Vector((0, sx, 0))), n)
				tn.box((0, 0, 0.012), (0.52, 0.46, 0.03), m=fm, bevel=self.bev_s)
		# stowage bin
		b = t["stowage_bin"]
		tn.box_minmax((-b["width"] / 2, ry - b["depth"], b["z"][0]), (b["width"] / 2, ry + 0.10, b["z"][1]),
					  bevel=self.bev * 1.5)
		if self.has("turret_vision_ports"):
			for sx in (-1, 1):
				a, bpt = Vector(poly[3] if sx > 0 else poly[6]), Vector(poly[4] if sx > 0 else poly[5])
				mid = (a + bpt) / 2
				tdir = (bpt - a).normalized()
				nrm = Vector((tdir.y, -tdir.x)) * (1 if sx > 0 else -1)
				if nrm.dot(mid) < 0:
					nrm = -nrm
				z = 0.40
				off = z * math.tan(math.radians(sl["cheek"]))
				o = Vector((mid.x - nrm.x * off, mid.y - nrm.y * off, z))
				n3 = Vector((nrm.x * math.cos(math.radians(sl["cheek"])), nrm.y * math.cos(math.radians(sl["cheek"])),
							 math.sin(math.radians(sl["cheek"]))))
				xv = Vector((tdir.x, tdir.y, 0))
				fm = frame(o, xv, n3.cross(xv), n3)
				tn.box((0, 0, 0.015), (0.18, 0.09, 0.04), "base", m=fm)
				tn.box((0, 0, 0.036), (0.12, 0.025, 0.01), "glass", m=fm)
		if self.has("turret_roof_vent"):
			tn.lathe([(0.10, h - 0.01), (0.10, h + 0.04), (0.07, h + 0.07)], Matrix.Translation((0.28, 0.30, 0)), 8,
					 ["base", "base"], cap1="base")
			tn.box((0.36, -0.35, h + 0.02), (0.16, 0.16, 0.04), "base")
		# turret skirt
		sk = self.s["skirts"]["turret"]
		z0, z1 = sk["z"]
		tn.wall(sk["points"], z0, z1, sk["thickness"], bevel=0.0)
		self.turret_skirt = sk
		if self.has("turret_skirt_brackets"):
			for (x, y) in ((1.0, -0.2), (1.0, -1.0), (-1.0, -0.2), (-1.0, -1.0)):
				x0, x1 = sorted((x * 0.72, x * 1.27))
				tn.box_minmax((x0, y - 0.03, z1 - 0.12), (x1, y + 0.03, z1 - 0.06), "steel_dark")
			tn.box_minmax((-0.05, ry - b["depth"] - 0.02, z1 - 0.12), (0.05, sk["points"][3][1] + 0.02, z1 - 0.06),
						  "steel_dark")
		return tn

	# ------------------------------------------------------------------ gun
	def build_gun(self):
		g = self.s["gun"]
		t = self.s["turret"]
		trunnion = Vector((0.0, g["trunnion_y"], g["muzzle_z"] - t["ring_z"]))
		self.gun_local = trunnion
		gn = Node("Gun", world=self.turret_world + trunnion, camo_shift=1.7)
		self.nodes["Gun"] = gn
		mt = g["mantlet"]
		front_at = t["front_y"] - trunnion.z * math.tan(math.radians(t["slopes"]["front"]))
		y0 = front_at - trunnion.y - 0.04
		gn.box_minmax((-mt["width"] / 2, y0, -mt["height"] / 2), (mt["width"] / 2, y0 + mt["depth"], mt["height"] / 2),
					  bevel=0.06 if self.lod == "high" else 0.05, segs=2 if self.lod == "high" else 1)
		yf = y0 + mt["depth"]
		self.muzzle_y = g["barrel_length"] - (g["trunnion_y"])
		L = self.muzzle_y
		cal = {"37": 0.6, "50": 0.75, "75": 1.0, "76": 1.03, "88": 1.17}[str(g["calibre_class"])]
		segs = self.det["barrel_segs"]
		m = axis_frame((0, 0, 0), (0, 1, 0))
		r0, r1 = 0.068 * cal, 0.054 * cal
		prof = [(0.105 * cal, yf - 0.02), (0.105 * cal, yf + 0.24), (0.08 * cal, yf + 0.28), (r0, yf + 0.32)]
		paints = ["base_plain", "base_plain", "base_plain"]
		if g["muzzle_brake"] == "double_baffle":
			bs = L - 0.36 * cal
			rb = 0.095 * cal
			prof += [(r1, bs), (rb - 0.015, bs + 0.01), (rb, bs + 0.03), (rb, bs + 0.11), (r1 + 0.01, bs + 0.13),
					 (r1 + 0.01, bs + 0.19), (rb, bs + 0.21), (rb, bs + 0.31), (rb - 0.02, L)]
			paints += ["base_plain"] * 9
		elif g["muzzle_brake"] in (None, "none"):
			prof += [(r1, L - 0.04), (r1 * 1.15, L)]
			paints += ["base_plain"] * 2
		else:
			raise ValueError("muzzle_brake %r not built yet" % g["muzzle_brake"])
		gn.lathe(prof, m, segs, paints, cap1="grille")
		if g.get("coax_mg"):
			gn.box((-0.20, yf + 0.02, 0.06), (0.09, 0.06, 0.09), "base")
			if self.lod == "high":
				gn.cyl((-0.20, yf + 0.04, 0.06), (-0.20, yf + 0.16, 0.06), 0.018, 6, "steel_dark")
				gn.box((0.20, yf + 0.01, 0.10), (0.08, 0.04, 0.06), "glass")
		return gn

	# ------------------------------------------------------------------ markings
	def markings(self):
		mk = self.s["paint"].get("markings", {})
		hn, tn = self.nodes["Hull"], self.nodes["Turret"]
		cr = mk.get("cross")
		if cr and "hull_skirt_sides" in cr["on"]:
			sk = self.s["skirts"]["hull"]
			mid = sk["plates"] // 2
			zc = sum(sk["z"]) / 2
			for side, i, yc in self.skirt_plates:
				if i != mid:
					continue
				x = side * (self.skirt_x + 0.004)
				u = Vector((0, side, 0))
				self.cross(hn, frame((x, yc, zc), u, (0, 0, 1), u.cross(Vector((0, 0, 1)))), cr["size"])
		num = mk.get("number")
		if num:
			sk = self.turret_skirt
			zc = sum(sk["z"]) / 2
			xs = sk["points"][1][0] + sk["thickness"] / 2 + 0.004
			if "turret_skirt_sides" in num["on"]:
				ycen = (sk["points"][1][1] + sk["points"][2][1]) / 2 + 0.1
				for side in (-1, 1):
					u = Vector((0, side, 0))
					self.number(tn, frame((side * xs, ycen, zc), u, (0, 0, 1), u.cross(Vector((0, 0, 1)))), num)
			if "turret_skirt_rear" in num["on"]:
				yr = sk["points"][3][1] - sk["thickness"] / 2 - 0.004
				u = Vector((1, 0, 0))
				self.number(tn, frame((0, yr, zc), u, (0, 0, 1), u.cross(Vector((0, 0, 1)))), num)

	# Markings are small bitmaps (one paint per cell, outline = 1-cell dilation of the fill) emitted as
	# non-overlapping quads, one run per row: crisp at any distance, no alpha, no z-fighting between layers.
	def bitmap_decal(self, node, m, rows, cell):
		"""rows: list of rows (top first) of paint names or None. Runs per row, merged down across rows."""
		hgt, wid = len(rows), len(rows[0])
		open_rects = {}  # (c0, c1, paint) -> top row
		done = []
		for r in range(hgt + 1):
			runs = set()
			if r < hgt:
				row, c = rows[r], 0
				while c < wid:
					e = c
					while e + 1 < wid and row[e + 1] == row[c]:
						e += 1
					if row[c]:
						runs.add((c, e + 1, row[c]))
					c = e + 1
			for k in list(open_rects):
				if k not in runs:
					done.append((k, open_rects.pop(k), r))
			for k in runs:
				open_rects.setdefault(k, r)
		for (c0, c1, p), r0, r1 in sorted(done, key=lambda d: (d[1], d[0][0])):
			x0, x1 = (c0 - wid / 2) * cell, (c1 - wid / 2) * cell
			y0, y1 = (hgt / 2 - r1) * cell, (hgt / 2 - r0) * cell
			node.flat([(x0, y0), (x1, y0), (x1, y1), (x0, y1)], m, p)

	@staticmethod
	def outline(fill, fill_paint, line_paint):
		h, w = len(fill) + 2, len(fill[0]) + 2
		f = [[False] * w for _ in range(h)]
		for r, row in enumerate(fill):
			for c, v in enumerate(row):
				f[r + 1][c + 1] = bool(v)
		out = []
		for r in range(h):
			row = []
			for c in range(w):
				if f[r][c]:
					row.append(fill_paint)
				elif any(f[rr][cc] for rr in range(max(r - 1, 0), min(r + 2, h)) for cc in range(max(c - 1, 0), min(c + 2, w))):
					row.append(line_paint)
				else:
					row.append(None)
			out.append(row)
		return out

	def cross(self, node, m, size):
		n = 13  # cells across, arm = 5 cells (Balkenkreuz: black cross, white outline)
		arm = 5
		lo = (n - arm) // 2
		fill = [[(lo <= r < lo + arm) or (lo <= c < lo + arm) for c in range(n)] for r in range(n)]
		self.bitmap_decal(node, m, self.outline(fill, "black", "white"), size / (n + 2))

	SEG = {"0": "abcdef", "1": "bc", "2": "abged", "3": "abgcd", "4": "fgbc", "5": "afgcd", "6": "afgedc",
		   "7": "abc", "8": "abcdefg", "9": "abcdfg"}
	# 8 x 14 cell digit: stroke 2 cells, counters 4 cells (stay open after the 1-cell outline); rows from the bottom
	SEG_CELLS = {"a": (range(12, 14), range(0, 8)), "d": (range(0, 2), range(0, 8)), "g": (range(6, 8), range(0, 8)),
				 "f": (range(6, 14), range(0, 2)), "e": (range(0, 8), range(0, 2)),
				 "b": (range(6, 14), range(6, 8)), "c": (range(0, 8), range(6, 8))}

	def number(self, node, m, num):
		text = num["text"]
		cols = []
		for ci, ch in enumerate(text):
			w = 2 if ch == "1" else 8
			glyph = [[False] * w for _ in range(14)]
			for sg in self.SEG[ch]:
				rr, cc = self.SEG_CELLS[sg]
				for r in rr:
					for c in cc:
						c2 = c - 6 if ch == "1" else c
						if 0 <= c2 < w:
							glyph[r][c2] = True
			if ci:
				cols.extend([[False] * 14 for _ in range(3)])
			cols.extend([[glyph[r][c] for r in range(14)] for c in range(w)])
		fill = [[cols[c][r] for c in range(len(cols))] for r in reversed(range(14))]  # top row first
		self.bitmap_decal(node, m, self.outline(fill, num["fill"], num["outline"]), num["height"] / 14)

	# ------------------------------------------------------------------ finalize
	def build(self):
		self.build_hull()
		self.build_turret()
		self.build_gun()
		self.markings()


def edge_faces(node, pal):
	"""Bevel faces (tagged by Node.bevel) on convex edges: they get the palette's worn-paint twin (edge_wear in
	palette.json) instead of the paint, a thin lighter line along every bevelled edge. Concave bevels (inside
	corners) keep the paint. Every tank built with Node.bevel gets this; no spec key needed (paint.edge_wear: false
	turns it off)."""
	if not pal.edge:
		return set()
	lay = node.bm.faces.layers.int.get("edge")
	if lay is None:
		return set()
	out = set()
	lim = math.radians(5.0)
	for f in node.bm.faces:
		if not f[lay]:
			continue
		if any(e.is_manifold and not e.is_convex and e.calc_face_angle(0.0) > lim for e in f.edges):
			continue
		out.add(f)
	return out


def _hash01(ix, iy, iz, seed):
	"""Integer lattice hash -> [0, 1) (deterministic on every platform: plain 32-bit integer maths)."""
	h = (ix * 73856093) ^ (iy * 19349663) ^ (iz * 83492791) ^ (seed * 2654435761)
	h &= 0xFFFFFFFF
	h ^= h >> 13
	h = (h * 1274126177) & 0xFFFFFFFF
	h ^= h >> 16
	return h / 4294967296.0


def value_noise(p, cell, seed):
	"""Smooth 3D value noise in [0, 1] of world point p (metres) on a lattice of `cell` metres."""
	x, y, z = p[0] / cell, p[1] / cell, p[2] / cell
	ix, iy, iz = math.floor(x), math.floor(y), math.floor(z)
	fx, fy, fz = x - ix, y - iy, z - iz
	sx, sy, sz = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy), fz * fz * (3 - 2 * fz)
	acc = 0.0
	for dx in (0, 1):
		wx = sx if dx else 1.0 - sx
		for dy in (0, 1):
			wy = sy if dy else 1.0 - sy
			for dz in (0, 1):
				wz = sz if dz else 1.0 - sz
				acc += wx * wy * wz * _hash01(ix + dx, iy + dy, iz + dz, seed)
	return acc


def _sstep(a, b, x):
	if b == a:
		return 1.0 if x >= b else 0.0
	t = min(max((x - a) / (b - a), 0.0), 1.0)
	return t * t * (3.0 - 2.0 * t)


def weathering_cfg(pal, paint_cfg):
	"""Merged weathering settings: palette.json `weathering` defaults, overridden by the spec's paint.weathering
	(a dict, or true for the defaults). None = off (vertex colour alpha stays 1.0)."""
	w = paint_cfg.get("weathering")
	if w is None or w is False:  # an empty dict (e.g. only a _doc key, dropped by resolve) = the defaults
		return None
	cfg = {k: v for k, v in pal.cfg.get("weathering", {}).items() if not k.startswith("_")}
	if isinstance(w, dict):
		for k, v in w.items():
			if k.startswith("_"):
				continue
			if isinstance(v, dict) and isinstance(cfg.get(k), dict):
				cfg[k] = dict(cfg[k], **v)
			else:
				cfg[k] = v
	return cfg


def weather_factor(node, cfg):
	"""Per-node mask factor: exact node name, then node.weather_as (e.g. a kit's attach node), then the name
	before the first '_' (Gun_kwk40_l48 -> Gun, Hull_m4a1 -> Hull), then `nodes.default` (1.0)."""
	nodes = cfg.get("nodes", {})
	for k in (node.name, getattr(node, "weather_as", None), node.name.split("_")[0]):
		if k and k in nodes:
			return float(nodes[k])
	return float(nodes.get("default", 1.0))


def weather_floor(node, cfg, paint):
	"""Minimum mask of a face: node_min[node name] (e.g. the tracks are muddy all round) and paint_min[paint name]
	(markings take part of the weathering instead of looking stuck on; a sooted exhaust)."""
	nm = cfg.get("node_min", {})
	f = 0.0
	for k in (node.name, getattr(node, "weather_as", None), node.name.split("_")[0]):
		if k and k in nm:
			f = float(nm[k])
			break
	return max(f, float(cfg.get("paint_min", {}).get(paint, 0.0)))


def weather_mask(cfg, p, nz, factor, floor=0.0):
	"""Dust / mud mask in [0, 1] (1 = fully weathered) at world point p (metres, z up) on a face whose world normal
	has z component nz. The mask says how much the shader weathers; it maps it to dust above / mud low down.
	  base:   `dust` everywhere
	  mud:    max of two height bands: `mud` below mud_z[0] fading to 0 at mud_z[1] (tyres, tracks, running
	          gear) and `mud_high` [amount, z_full, z_zero] (lower hull, nose, bottom of the glacis)
	  up:     `dust_up` on upward faces (nz from up_nz[0] to up_nz[1]), fading out between up_z[0] and up_z[1]
	          (fenders, deck, roofs; the turret roof less, through its node factor)
	  under:  `under` on downward faces (nz below -0.3) lower than under_z (fender undersides, sponson floors)
	  then:   max(sum * node factor, floor) (weather_floor), x breakup (1 - amount + 2 amount noise, two octaves
	          of integer-hash value noise, `breakup.cell` m), clamped to [0, `max`]."""
	z = p[2]
	m = cfg.get("dust", 0.0)
	mz = cfg.get("mud_z", [0.45, 1.1])
	mud = cfg.get("mud", 0.0) * (1.0 - _sstep(mz[0], mz[1], z))
	mh = cfg.get("mud_high")
	if mh:
		mud = max(mud, mh[0] * (1.0 - _sstep(mh[1], mh[2], z)))
	m += mud
	un = cfg.get("up_nz", [0.35, 0.95])
	uz = cfg.get("up_z", [1.9, 2.6])
	m += cfg.get("dust_up", 0.0) * _sstep(un[0], un[1], nz) * (1.0 - _sstep(uz[0], uz[1], z))
	dz = cfg.get("under_z", [0.9, 1.6])
	m += cfg.get("under", 0.0) * _sstep(0.3, 0.8, -nz) * (1.0 - _sstep(dz[0], dz[1], z))
	m = max(m * factor, floor)
	b = cfg.get("breakup", {})
	a = b.get("amount", 0.0)
	if a > 0:
		c = b.get("cell", 0.4)
		s_ = b.get("seed", 7)
		n = 0.65 * value_noise(p, c, s_) + 0.35 * value_noise(p, c * 0.37, s_ + 1)
		m *= 1.0 - a + 2.0 * a * n
	return min(max(m, 0.0), cfg.get("max", 1.0))


def finalize(node, pal, paint_cfg, shading, mats):
	bm = node.bm
	bm.normal_update()
	base = paint_cfg["base"]
	camo = paint_cfg.get("camo")
	worn = edge_faces(node, pal) if paint_cfg.get("edge_wear", True) else set()
	if not node.explicit_uv:
		for f in bm.faces:
			name = PAINTS[f.material_index]
			edge = f in worn
			if name == "base" and camo:
				n = f.normal
				ax = max(range(3), key=lambda i: abs(n[i]))
				for loop in f.loops:
					p = loop.vert.co + node.world
					if ax == 0:
						a, b = p.y, p.z - 1.3
					elif ax == 1:
						a, b = p.x, p.z - 1.3
					else:
						a, b = p.y, p.x
					loop[node.uv].uv = pal.camo_uv(camo, a + node.camo_shift, b, edge)
			else:
				sw = base if name in ("base", "base_plain") else name
				uv = pal.swatch_uv(sw, edge)
				for loop in f.loops:
					loop[node.uv].uv = uv
	face_paint = {f: PAINTS[f.material_index] for f in bm.faces}
	for f in bm.faces:
		f.material_index = 0
	# grime: darker low down (vertex colour, multiplied into the albedo)
	# weathering (opt-in, paint.weathering): dust / mud mask in the vertex colour ALPHA, alpha = 1 - mask
	# (1 = clean); the Godot tank shader mixes dust / mud by it. Without the key alpha stays 1.0.
	wc = weathering_cfg(pal, paint_cfg)
	wf = weather_factor(node, wc) if wc else 0.0
	col = bm.loops.layers.float_color.new("Col")
	for f in bm.faces:
		nz = f.normal.z
		fl = weather_floor(node, wc, face_paint[f]) if wc else 0.0
		for loop in f.loops:
			z = loop.vert.co.z + node.world.z
			g = 1.0 - 0.32 * min(max((1.3 - z) / 1.05, 0.0), 1.0)
			g *= node.grime
			a = 1.0
			if wc:
				a = 1.0 - weather_mask(wc, loop.vert.co + node.world, nz, wf, fl)
			loop[col] = (g, g, g, a)
	if node.origin.length > 0:
		bmesh.ops.translate(bm, verts=bm.verts, vec=-node.origin)
	me = bpy.data.meshes.new(node.name)
	bm.to_mesh(me)
	bm.free()
	me.materials.append(mats[node.material])
	if me.color_attributes:
		me.color_attributes.active_color = me.color_attributes["Col"]
	ob = bpy.data.objects.new(node.name, me)
	bpy.context.scene.collection.objects.link(ob)
	if shading == "faceted":
		me.shade_flat()
	else:
		me.shade_smooth()
		me.set_sharp_from_angle(angle=math.radians(40 if shading == "crisp" else 62))
		if shading == "soft":
			mod = ob.modifiers.new("wn", "WEIGHTED_NORMAL")
			mod.keep_sharp = True
			mod.mode = "FACE_AREA"
	return ob


def make_material(name, img, repeat):
	mat = bpy.data.materials.new(name)
	mat.use_nodes = True
	nt = mat.node_tree
	bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
	tex = nt.nodes.new("ShaderNodeTexImage")
	tex.image = img
	tex.interpolation = "Linear"
	tex.extension = "REPEAT" if repeat else "EXTEND"
	nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
	bsdf.inputs["Roughness"].default_value = 0.82
	bsdf.inputs["Metallic"].default_value = 0.0
	mat.use_backface_culling = True
	return mat


def main():
	args = parse_args()
	spec_raw = load_json(args.spec)
	data = load_json(spec_raw["data"])
	spec = resolve(spec_raw, data)
	pal = Palette(resolve(load_json(spec["palette"]), {}))
	detail = args.detail or "high"
	shading = args.shading or spec.get("shading", "soft")

	for ob in list(bpy.data.objects):
		bpy.data.objects.remove(ob)

	pal_img = save_png(pal.image(), "tank_palette", os.path.join(TEX_DIR, "palette.png"))
	trk_img = save_png(pal.track_image(), "tank_track", os.path.join(TEX_DIR, "track.png"))
	mats = {"tank_palette": make_material("tank_palette", pal_img, False),
			"tank_track": make_material("tank_track", trk_img, True)}

	tb = TankBuilder(spec, data, pal, detail)
	tb.build()

	obs = {nm: finalize(nd, pal, spec["paint"], shading, mats) for nm, nd in tb.nodes.items()}
	hull = obs["Hull"]
	for nm, ob in obs.items():
		if nm == "Hull":
			continue
		if nm == "Gun":
			ob.parent = obs["Turret"]
			ob.location = tb.gun_local
		elif nm == "Turret":
			ob.parent = hull
			ob.location = tb.turret_world
		else:
			ob.parent = hull
			ob.location = tb.nodes[nm].origin
	muzzle = bpy.data.objects.new("Muzzle", None)
	muzzle.empty_display_type = "PLAIN_AXES"
	muzzle.empty_display_size = 0.15
	bpy.context.scene.collection.objects.link(muzzle)
	muzzle.parent = obs["Gun"]
	muzzle.location = (0.0, tb.muzzle_y, 0.0)
	hull["tank_id"] = spec["id"]
	hull["detail"] = detail
	hull["track_link_pitch_m"] = round(tb.link_pitch, 5)
	hull["track_uv_note"] = "TrackL/TrackR: U across the track, V = belt length / link pitch (one link per texture tile); in Godot V grows in the direction the belt moves when driving forward"

	dg = bpy.context.evaluated_depsgraph_get()
	tris = {}
	for nm, ob in obs.items():
		ev = ob.evaluated_get(dg)
		me = ev.to_mesh()
		me.calc_loop_triangles()
		tris[nm] = len(me.loop_triangles)
		ev.to_mesh_clear()
	total = sum(tris.values())
	print("TRIS %s %s total=%d %s" % (spec["id"], detail, total, json.dumps(tris)))

	if args.blend:
		os.makedirs(os.path.dirname(args.blend), exist_ok=True)
		bpy.ops.wm.save_as_mainfile(filepath=args.blend)
	if args.out:
		out = repo_path(args.out)
		os.makedirs(os.path.dirname(out), exist_ok=True)
		props = bpy.ops.export_scene.gltf.get_rna_type().properties.keys()
		kw = dict(filepath=out, export_format="GLB", use_selection=False, export_apply=True, export_yup=True,
				  export_extras=True, export_vertex_color="NAME", export_vertex_color_name="Col", export_all_vertex_colors=False, export_cameras=False, export_lights=False,
				  export_animations=False, export_image_format="AUTO", export_materials="EXPORT")
		with foreign_props_stripped():  # B327: no mcp-for-blender props in the glb
			bpy.ops.export_scene.gltf(**{k: v for k, v in kw.items() if k in props})
		print("WROTE", out)


def parse_args():
	argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
	p = argparse.ArgumentParser(description="panzer_lanes tank builder")
	p.add_argument("--spec", required=True)
	p.add_argument("--out", default=None)
	p.add_argument("--detail", choices=["high", "low"], default=None)
	p.add_argument("--shading", choices=["soft", "crisp", "faceted"], default=None)
	p.add_argument("--blend", default=None)
	return p.parse_args(argv)


if __name__ == "__main__":
	main()

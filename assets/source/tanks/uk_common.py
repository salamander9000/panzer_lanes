"""Shared helpers for the British tank builders (build_matilda2.py, later build_crusader.py).

Same method and output as build_pz4g.py / build_m4_75.py (explicit-coordinate specs placed on blueprint views,
build_tank.py for palette, edge wear, grime, materials, track UVs and export). What lives here:

- The British paint scheme in ONE place: specs/uk_scheme.json. Spec paint names "uk:base", "uk:dark", "uk:worn"
  (and paint.base "uk:base") are replaced by the scheme's palette swatches before building (`apply_scheme`).
- Deterministic mesh order (the B047 fixes, the same as build_m4_75.py's, copied so the British builders do not
  depend on another tank's module): canonical convex hulls, bevel edges in a fixed order with the face normals
  updated first (so obox / box bevels apply, B053), verts / faces sorted by geometry before finalize.
- `build_part`: build_pz4g part types plus the worn-edge keys of build_m4_75 (`edge_paint`, `edge_break`) and the
  realism recipe's thin-part rule (no edge wear under 5 cm, `edge_wear: false`).
- Weathering (realism recipe, ADR 0035): opt-in `paint.weathering` in the spec, baked by build_tank.finalize into
  COLOR_0 alpha for every node (base and variants; Gun_* weather as "Gun"); exhausts / silencers in `exhaust_rust`.
- A track loop from an explicit circle list (`running_gear.loop_circles`: idler, jockey, road wheels, sprocket,
  skid points), so a track with skids and wheels of several sizes can use build_pz4g's track builder.
- Data checks that work before a data file exists ("CHECK skipped") and print measured vs data.
- Gun ids read from one mapping in the spec (`gun_ids`), so a renamed data id is one edit.
- The nation mark (`uk_scheme.json` `mark`: the Allied white star) as real geometry projected onto the hull /
  turret (`markings`; same star as build_m4_75.py's star_mesh, copied so the module stays independent).
"""
import json
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_tank as bt  # noqa: E402
from export_clean import foreign_props_stripped  # noqa: E402
import build_pz4g as pz  # noqa: E402  (part types, track builder, lathe_x / annulus_x)

TOL = 0.02
SCHEME_PATH = "assets/source/tanks/specs/uk_scheme.json"


# ----------------------------------------------------------------------------------------------- paint scheme

def load_scheme():
	return bt.load_json(SCHEME_PATH)


def apply_scheme(v, scheme):
	"""Replace every "uk:<role>" string (role = base / dark / worn) by the scheme's swatch name."""
	if isinstance(v, dict):
		return {k: apply_scheme(x, scheme) for k, x in v.items()}
	if isinstance(v, list):
		return [apply_scheme(x, scheme) for x in v]
	if isinstance(v, str) and v.startswith("uk:"):
		return scheme[v[3:]]
	return v


# ----------------------------------------------------------------------------------------------- determinism

def convex_canonical(self, pts, paint="base", dissolve_deg=0.5):
	"""Convex hull of explicit points rebuilt in a canonical order (B047)."""
	vs = [self.bm.verts.new(Vector(p)) for p in pts]
	res = bmesh.ops.convex_hull(self.bm, input=vs, use_existing_faces=False)
	junk = []
	for g in res["geom_interior"] + res["geom_unused"]:
		if isinstance(g, bmesh.types.BMVert) and g not in junk:
			junk.append(g)
	if junk:
		bmesh.ops.delete(self.bm, geom=junk, context="VERTS")
	faces = [g for g in res["geom"] if isinstance(g, bmesh.types.BMFace) and g.is_valid]
	edges = list({e for f in faces for e in f.edges})
	verts = list({v for f in faces for v in f.verts})
	bmesh.ops.dissolve_limit(self.bm, angle_limit=math.radians(dissolve_deg), use_dissolve_boundaries=False,
							 verts=verts, edges=edges, delimit=set())
	faces = list({f for v in verts if v.is_valid for f in v.link_faces})
	polys = []
	for f in faces:
		co = [tuple(round(c, 6) for c in v.co) for v in f.verts]
		k = co.index(min(co))
		polys.append(co[k:] + co[:k])
	polys.sort()
	bmesh.ops.delete(self.bm, geom=list({v for f in faces for v in f.verts}), context="VERTS")
	vmap = {co: self.bm.verts.new(co) for co in sorted({c for p in polys for c in p})}
	out = []
	for p in polys:
		f = self.bm.faces.new([vmap[c] for c in p])
		f.material_index = bt.pid(paint)
		out.append(f)
	self.bm.normal_update()
	return out


def bevel_sorted(self, faces, w, segs=1, angle=30.0, skip_dir=None):
	"""bt.Node.bevel with normals updated first (box / obox bevels apply) and edges in a fixed order (B047);
	`skip_dir` (part key `bevel_skip`, as build_pz4g.py): edges of the faces looking that way stay sharp."""
	if w <= 0 or not faces:
		return faces
	self.bm.normal_update()
	edges = set()
	hidden = set()
	if skip_dir is not None:
		sd = Vector(skip_dir).normalized()
		hidden = {e for f in faces if f.normal.dot(sd) > 0.7 for e in f.edges}
	for f in faces:
		for e in f.edges:
			if e.is_manifold and e not in hidden and e.calc_face_angle(0.0) > math.radians(angle):
				edges.add(e)
	if not edges:
		return faces
	key = lambda e: sorted(tuple(round(c, 6) for c in v.co) for v in e.verts)
	res = bmesh.ops.bevel(self.bm, geom=sorted(edges, key=key), offset=w, offset_type="OFFSET", segments=segs,
						  profile=0.5, affect="EDGES", clamp_overlap=True, material=-1)
	lay = self.edge_layer()
	for f in res.get("faces", []):
		f[lay] = 1
	return [f for f in faces if f.is_valid] + list(res.get("faces", []))


def canonical_order(bm):
	r = lambda v: tuple(round(c, 5) for c in v)
	fkey = {f: (r(f.calc_center_median()), tuple(r(v.co) for v in f.verts), f.material_index) for f in bm.faces}
	vk = {v: (r(v.co), sorted(fkey[f][:2] for f in v.link_faces)) for v in bm.verts}
	vrank = {v: i for i, v in enumerate(sorted(bm.verts, key=lambda v: vk[v]))}
	frank = {f: i for i, f in enumerate(sorted(bm.faces, key=lambda f: fkey[f]))}
	bm.verts.sort(key=lambda v: vrank[v])
	bm.faces.sort(key=lambda f: frank[f])
	bm.verts.index_update()
	bm.faces.index_update()


def deterministic():
	"""Patch the shared Node for this build process only (build_tank.py itself is unchanged)."""
	bt.Node.convex = convex_canonical
	bt.Node.bevel = bevel_sorted


# ----------------------------------------------------------------------------------------------- parts

EDGE_BREAK = [0.0]


THIN = 0.05  # realism recipe (art_style "Realism pass"): no edge wear on parts thinner than ~5 cm


def part_min_dim(p):
	"""Smallest extent of a spec part (m), for the thin-part rule; None when unknown."""
	t = p["type"]
	if t == "obox":
		return min(p["size"])
	if t == "box":
		return min(b - a for a, b in zip(p["min"], p["max"]))
	if t == "strip_x":
		return min(p["thickness"], abs(p["x"][1] - p["x"][0]))
	if t == "cyl":
		return 2 * max(p["r"], p.get("r1") or 0.0)
	if t in ("prism_x",):
		ys = [y for y, z in p["profile_yz"]]
		zs = [z for y, z in p["profile_yz"]]
		return min(abs(p["x"][1] - p["x"][0]), max(ys) - min(ys), max(zs) - min(zs))
	if t == "convex":
		pts = p["points"]
		return min(max(q[i] for q in pts) - min(q[i] for q in pts) for i in range(3))
	return None


def build_part(node, p):
	"""pz.build_part plus the British worn-edge and realism keys:
	- `edge_paint`: the part's convex bevel faces take that swatch instead of the pale edge-wear twin (castings);
	- `edge_break` (default spec paint.edge_break): a fixed pseudo-random share of bevel faces keeps the paint;
	- `edge_wear: false`, or automatically any part thinner than THIN (5 cm) unless `edge_wear: true`: its bevel faces
	  keep the paint (thin plates / fittings with a pale rim read as tape; realism recipe)."""
	brk = p.get("edge_break", EDGE_BREAK[0])
	md = part_min_dim(p)
	no_wear = p.get("edge_wear") is False or (p.get("edge_wear") is not True and md is not None and md < THIN)
	if not p.get("edge_paint") and not brk and not no_wear:
		return pz.build_part(node, p)
	before = set(node.bm.faces)
	pz.build_part(node, p)
	lay = node.edge_layer()
	lim = math.radians(5.0)
	new = [f for f in node.bm.faces if f not in before]
	if no_wear:
		for f in new:
			if f.is_valid:
				f[lay] = 0
		return
	if p.get("edge_paint"):
		for f in new:
			if not f[lay]:
				continue
			f[lay] = 0
			if not any(e.is_manifold and not e.is_convex and e.calc_face_angle(0.0) > lim for e in f.edges):
				f.material_index = bt.pid(p["edge_paint"])
	if brk:
		for f in new:
			if f.is_valid and f[lay]:
				c = f.calc_center_median()
				h = math.sin(round(c.x, 4) * 12.9898 + round(c.y, 4) * 78.233 + round(c.z, 4) * 37.719) * 43758.5453
				if h - math.floor(h) < brk:
					f[lay] = 0


# ----------------------------------------------------------------------------------------------- running gear

def track_loop_circles(rg):
	"""Convex loop (y, z) around the explicit circles of `rg["loop_circles"]` ([y, z, r] each: idler, jockey,
	road wheels, sprocket, skid points), evenly resampled; same contract as pz.track_loop."""
	circles = [tuple(c) for c in rg["loop_circles"]]
	pts = sorted({(round(cy + r * math.cos(2 * math.pi * i / 64), 6), round(cz + r * math.sin(2 * math.pi * i / 64), 6))
				  for cy, cz, r in circles for i in range(64)})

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
	hull = lower[:-1] + upper[:-1]
	segl = [math.dist(hull[i], hull[(i + 1) % len(hull)]) for i in range(len(hull))]
	per = sum(segl)

	def sample(n):
		out, acc, k = [], 0.0, 0
		for j in range(n):
			target = per * j / n
			while acc + segl[k] < target:
				acc += segl[k]
				k += 1
			f = (target - acc) / segl[k]
			a, b = hull[k], hull[(k + 1) % len(hull)]
			out.append((a[0] + (b[0] - a[0]) * f, a[1] + (b[1] - a[1]) * f))
		return out
	return sample, per


def build_track(nodes, rg, side):
	"""pz.build_track on the explicit-circle loop (the module-level track_loop is swapped for this call only)."""
	orig = pz.track_loop
	pz.track_loop = track_loop_circles
	try:
		return pz.build_track(nodes, rg, side)
	finally:
		pz.track_loop = orig


# ----------------------------------------------------------------------------------------------- nation mark

def star_mesh(node, bvh, c, u, up, size, sub, lift, paint="white"):
	"""Five-point star as real geometry (a fan of 10 triangles, split `sub` times so it can follow a curved casting);
	every vertex is moved onto the surface below (ray along -normal) and lifted `lift` off it. Same as
	build_m4_75.py's star_mesh."""
	c, u, up = Vector(c), Vector(u).normalized(), Vector(up).normalized()
	n = u.cross(up)
	R, ri = size / 2, size / 2 * 0.382
	ring = []
	for k in range(10):
		a = math.pi / 2 + k * math.pi / 5
		rr = R if k % 2 == 0 else ri
		ring.append((rr * math.cos(a), rr * math.sin(a)))
	tris = [((0.0, 0.0), ring[k], ring[(k + 1) % 10]) for k in range(10)]
	for _ in range(sub):
		nt = []
		for a, b, d in tris:
			ab = ((a[0] + b[0]) / 2, (a[1] + b[1]) / 2)
			bd = ((b[0] + d[0]) / 2, (b[1] + d[1]) / 2)
			da = ((d[0] + a[0]) / 2, (d[1] + a[1]) / 2)
			nt += [(a, ab, da), (ab, b, bd), (da, bd, d), (ab, bd, da)]
		tris = nt
	vmap = {}

	def vert(q):
		k = (round(q[0], 6), round(q[1], 6))
		if k not in vmap:
			p_ = c + u * q[0] + up * q[1]
			hit = bvh.ray_cast(p_ + n * 0.3, -n, 0.6)[0] if bvh is not None else None
			vmap[k] = node.bm.verts.new((hit if hit is not None else p_) + n * lift)
		return vmap[k]
	faces = []
	for t in tris:
		f = node.bm.faces.new([vert(q) for q in t])
		f.material_index = bt.pid(paint)
		faces.append(f)
	return faces


def markings(nodes, spec, scheme):
	"""Nation marks of the spec (`paint.markings.stars`: c, u, up, size, sub, node) in the scheme's style
	(`mark`: kind allied_star, paint, lift; null = no marks). Projected onto the node's surface as built."""
	mark = scheme.get("mark")
	stars = spec["paint"].get("markings", {}).get("stars", [])
	if not mark or not stars:
		return
	bvhs = {}
	for s in stars:
		nd = nodes[s.get("node", "Hull")]
		if nd.name not in bvhs:
			nd.bm.normal_update()
			bvhs[nd.name] = BVHTree.FromBMesh(nd.bm)
		star_mesh(nd, bvhs[nd.name], s["c"], s["u"], s["up"], s["size"], s.get("sub", 0), s.get("lift", mark.get("lift", 0.004)),
				  mark.get("paint", "white"))


# ----------------------------------------------------------------------------------------------- data checks

def load_data(spec, override=None):
	path = override or spec.get("data")
	if not path or not os.path.exists(bt.repo_path(path)):
		print("CHECK skipped: no %s" % path)
		return None
	return bt.load_json(path)


def measured_vs_data(spec, data, measured):
	"""Print the measured (drawing / model) value next to the data value for every key the data has.
	`measured`: {name: (value, dotted data path)}. Returns the names that differ by more than TOL."""
	out = []
	if data is None:
		for k, (v, _) in measured.items():
			print("CHECK %-16s blueprint/model %.3f data -      (no data file)" % (k, v))
		return out
	for k, (v, path) in measured.items():
		cur = data
		try:
			for p in path.split("."):
				cur = cur[p]
		except (KeyError, TypeError):
			print("CHECK %-16s blueprint/model %.3f data -      (no %s)" % (k, v, path))
			continue
		diff = v - float(cur)
		flag = "WARN" if abs(diff) > TOL else "ok"
		print("CHECK %-16s blueprint/model %.3f data %.3f diff %+.3f %s" % (k, v, float(cur), diff, flag))
		if flag == "WARN":
			out.append(k)
	return out


# ----------------------------------------------------------------------------------------------- finalize, export

def shade(ob, ao):
	"""Vertex-colour value multiplier along a node-local axis, or by face slope (`axis` nz)."""
	me = ob.data
	col = me.color_attributes["Col"]
	for poly in me.polygons:
		for li in poly.loop_indices:
			if ao.get("axis") == "nz":
				z = poly.normal.z
			else:
				z = me.vertices[me.loops[li].vertex_index].co["xyz".index(ao.get("axis", "z"))]
			t = min(max((z - ao["z0"]) / (ao["z1"] - ao["z0"]), 0.0), 1.0)
			k = ao["k0"] + (ao["k1"] - ao["k0"]) * t * t * (3 - 2 * t)
			c = col.data[li].color
			col.data[li].color = (c[0] * k, c[1] * k, c[2] * k, c[3])


def finalize_nodes(nodes, spec, pal, mats, role=None):
	obs = {}
	for nm, nd in nodes.items():
		canonical_order(nd.bm)
		pc = dict(spec["paint"])
		if nm in spec.get("node_camo", {}):
			pc["camo"] = spec["node_camo"][nm]
		obs[nm] = bt.finalize(nd, pal, pc, spec.get("shading", "soft"), mats)
	for ao in spec.get("vertex_shade", []):
		for nm, ob in obs.items():
			if (role or {}).get(nm, nm) == ao["node"]:
				shade(ob, ao)
	return obs


def tri_counts(obs):
	dg = bpy.context.evaluated_depsgraph_get()
	tris = {}
	for nm, ob in obs.items():
		me = ob.evaluated_get(dg).to_mesh()
		me.calc_loop_triangles()
		tris[nm] = len(me.loop_triangles)
		ob.evaluated_get(dg).to_mesh_clear()
	return tris


def export_glb(path):
	out = bt.repo_path(path)
	os.makedirs(os.path.dirname(out), exist_ok=True)
	props = bpy.ops.export_scene.gltf.get_rna_type().properties.keys()
	kw = dict(filepath=out, export_format="GLB", use_selection=False, export_apply=True, export_yup=True,
			  export_extras=True, export_vertex_color="NAME", export_vertex_color_name="Col", export_all_vertex_colors=False,
			  export_cameras=False, export_lights=False, export_animations=False, export_image_format="AUTO", export_materials="EXPORT")
	with foreign_props_stripped():  # B327: no mcp-for-blender props in the glb
		bpy.ops.export_scene.gltf(**{k: v for k, v in kw.items() if k in props})
	print("WROTE", out)


def setup(spec_path):
	"""Load spec (scheme applied), palette, textures and materials; clear the scene."""
	scheme = load_scheme()
	spec = apply_scheme(bt.load_json(spec_path), scheme)
	if spec["paint"].get("base") in (None, "scheme"):
		spec["paint"]["base"] = scheme["base"]
	if spec["paint"].get("camo") == "scheme":
		spec["paint"]["camo"] = scheme["camo"]
	pal = bt.Palette(bt.resolve(bt.load_json(spec["palette"]), {}))
	for ob in list(bpy.data.objects):
		bpy.data.objects.remove(ob)
	pal_img = bt.save_png(pal.image(), "tank_palette", os.path.join(bt.TEX_DIR, "palette.png"))
	trk_img = bt.save_png(pal.track_image(), "tank_track", os.path.join(bt.TEX_DIR, "track.png"))
	mats = {"tank_palette": bt.make_material("tank_palette", pal_img, False),
			"tank_track": bt.make_material("tank_track", trk_img, True)}
	EDGE_BREAK[0] = spec["paint"].get("edge_break", 0.0)
	deterministic()
	print("SCHEME %s: base %s, mark %s" % (scheme.get("scheme"), spec["paint"]["base"], (scheme.get("mark") or {}).get("kind")))
	spec["_scheme"] = scheme
	return spec, pal, mats

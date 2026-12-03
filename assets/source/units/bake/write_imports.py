"""Godot import settings of the group bakes (bake_group.py), the same as tools/tank_texture_imports.sh gives a tank:

    python3 assets/source/units/bake/write_imports.py [units_us units_de structures]
    godot --headless --path . --import

- assets/textures/<category>/<group>/<group>_{albedo,normal,orm}.png: VRAM compressed (BC7 albedo / ORM, BC5 normal),
  mipmaps, no size limit; normal flagged (OpenGL Y+, not inverted), ORM channel-packed (linear).
- assets/models/<category>/<id>.glb.import: material "<group>_body" -> res://assets/textures/<category>/<group>/<group>_body.tres
  (external), "team_marker" (TeamMarker) -> res://assets/textures/team_marker.tres (a white StandardMaterial3D: the
  runtime tint of unit_view.gd / map_view.gd set_structure_team gives the true team colour), units keep "tank_track"
  (half-track tracks). Everything else in the .import (import script, uid) stays.
- paint variants (<group>_super.json, `variant_of`): <group>_super_albedo.png in the base group's folder, as the albedo.
An existing PNG .import keeps its [remap] / [deps] header (the uid the .tres refer to).
"""
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", "..", ".."))

PARAMS = """[params]

compress/mode=2
compress/high_quality={hq}
compress/lossy_quality=0.7
compress/uastc_level=0
compress/rdo_quality_loss=0.0
compress/hdr_compression=1
compress/normal_map={nmap}
compress/channel_pack={pack}
mipmaps/generate=true
mipmaps/limit=-1
roughness/mode=0
roughness/src_normal=""
process/channel_remap/red=0
process/channel_remap/green=1
process/channel_remap/blue=2
process/channel_remap/alpha=3
process/fix_alpha_border=true
process/premult_alpha=false
process/normal_map_invert_y=false
process/hdr_as_srgb=false
process/hdr_clamp_exposure=false
process/size_limit=0
detect_3d/compress_to=1
"""


def group_config(group):
	for cat in ("units", "structures"):
		p = os.path.join(REPO, "assets", "source", cat, "bake", group + ".json")
		if os.path.exists(p):
			return json.load(open(p))
	raise SystemExit("no config for " + group)


def png_imports(cat, group, folder=None, kinds=("albedo", "normal", "orm")):
	for kind in kinds:
		rel = "assets/textures/%s/%s/%s_%s.png" % (cat, folder or group, group, kind)
		png = os.path.join(REPO, rel)
		if not os.path.exists(png):
			print("missing", rel)
			continue
		hq, nmap, pack = "true", 0, 0
		if kind == "normal":
			hq, nmap, pack = "false", 1, 1
		if kind == "orm":
			pack = 1
		imp = png + ".import"
		if os.path.exists(imp):
			header = open(imp).read().split("[params]")[0].rstrip() + "\n"
		else:
			header = '[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[deps]\n\nsource_file="res://%s"\n' % rel
		open(imp, "w").write(header + "\n" + PARAMS.format(hq=hq, nmap=nmap, pack=pack))
		print("wrote", rel + ".import")


def ext(path):
	return '"use_external/enabled": true,\n"use_external/fallback_path": "%s",\n"use_external/path": "%s"' % (path, path)


def glb_imports(cat, group, ids):
	body = "res://assets/textures/%s/%s/%s_body.tres" % (cat, group, group)
	mats = {group + "_body": body, "team_marker": "res://assets/textures/team_marker.tres"}
	if cat == "units":
		mats["tank_track"] = "res://assets/textures/tanks/tank_track.tres"
	sub = "_subresources={\n\"materials\": {\n" + ",\n".join('"%s": {\n%s\n}' % (k, ext(v)) for k, v in mats.items()) + "\n}\n}"
	for uid in ids:
		imp = os.path.join(REPO, "assets", "models", cat, uid + ".glb.import")
		lines = open(imp).read().split("\n")
		a = next(i for i, l in enumerate(lines) if l.startswith("_subresources="))
		b = next(i for i, l in enumerate(lines) if i > a and l.startswith("gltf/"))
		open(imp, "w").write("\n".join(lines[:a] + sub.split("\n") + lines[b:]))
		print("wrote", os.path.relpath(imp, REPO))


def main():
	groups = sys.argv[1:] or ["units_us", "units_de", "structures", "units_us_super", "units_de_super"]
	for g in groups:
		G = group_config(g)
		if "variant_of" in G:  # a paint variant (super waves): only its albedo, in the base group's folder; glbs untouched
			png_imports(group_config(G["variant_of"])["category"], g, G["variant_of"], ("albedo",))
			continue
		png_imports(G["category"], g)
		glb_imports(G["category"], g, G["ids"])


if __name__ == "__main__":
	main()

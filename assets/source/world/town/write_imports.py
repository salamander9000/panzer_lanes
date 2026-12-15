"""Writes the Godot .import files of the town glbs and atlas textures and the shared material of each part, then run
`godot --headless --path . --import`:

	python3 assets/source/world/town/write_imports.py

glbs (assets/models/world/town/vt_*): tangents on (normal map), LODs on, the glb material world_town_<part> mapped to
the shared external assets/textures/world/town/<part>/world_town_<part>.tres (one material for every instance of every
asset of the part, intact and broken; the roof_* / beam_* nodes use it too). No import script (no hidden nodes).
Textures: the village atlas import settings (albedo BC7 sRGB high quality, normal BC5 normal map, ORM BC7 linear),
copied from assets/textures/world/village/houses/*.png.import. An existing file keeps its [remap] / [deps] header (the
uid); only the [params] section is rewritten. The .tres is written only when missing.
"""
import importlib.util
import json
import os

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", "..", ".."))
_spec = importlib.util.spec_from_file_location(
	"village_houses_write_imports", os.path.join(REPO, "assets", "source", "world", "village", "houses", "write_imports.py"))
W = importlib.util.module_from_spec(_spec)  # the village houses' writer (PARAMS, write), read-only
_spec.loader.exec_module(W)

TRES = """[gd_resource type="ORMMaterial3D" format=3]

[ext_resource type="Texture2D" path="%(tex)s/%(mat)s_albedo.png" id="1"]
[ext_resource type="Texture2D" path="%(tex)s/%(mat)s_normal.png" id="2"]
[ext_resource type="Texture2D" path="%(tex)s/%(mat)s_orm.png" id="3"]

[resource]
resource_name = "%(mat)s"
albedo_texture = ExtResource("1")
orm_texture = ExtResource("3")
normal_enabled = true
normal_texture = ExtResource("2")
ao_enabled = true
ao_light_affect = 0.2
texture_filter = 5
"""


def main():
	src = os.path.join(REPO, "assets", "textures", "world", "village", "houses")
	for part in ("church", "buildings", "props"):
		spec = json.load(open(os.path.join(HERE, "specs", part + ".json")))
		mat = spec["atlas"]["material"]
		tex = "res://assets/textures/world/town/" + part
		tdir = os.path.join(REPO, "assets", "textures", "world", "town", part)
		os.makedirs(tdir, exist_ok=True)
		for pid, p in spec["props"].items():
			if pid.startswith("_"):
				continue
			ids = [pid] + ([pid + "_broken_xn", pid + "_broken_xp"] if ("rd" in p or "rd_xn" in p) else [])
			for aid in ids:
				res = "res://assets/models/world/town/%s.glb" % aid
				glb = os.path.join(REPO, "assets", "models", "world", "town", aid + ".glb")
				W.write(glb + ".import", '[remap]\n\nimporter="scene"\nimporter_version=1\ntype="PackedScene"\n\n[deps]\n\n'
						'source_file="%s"\n\n' % res, W.PARAMS % {"tex": tex, "mat": mat})
		for kind in ("albedo", "normal", "orm"):
			params = "[params]" + open(os.path.join(src, "world_village_houses_%s.png.import" % kind)).read().split("[params]")[1]
			png = os.path.join(tdir, "%s_%s.png" % (mat, kind))
			W.write(png + ".import", '[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[deps]\n\n'
					'source_file="%s/%s_%s.png"\n\n' % (tex, mat, kind), params)
		tres = os.path.join(tdir, mat + ".tres")
		if not os.path.exists(tres):
			with open(tres, "w") as f:
				f.write(TRES % {"tex": tex, "mat": mat})
			print("WROTE", tres)


if __name__ == "__main__":
	main()

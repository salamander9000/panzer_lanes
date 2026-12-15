"""Writes the Godot .import files of the farm glbs (assets/models/world/village/<id>.glb.import) and of the three atlas
textures, then run `godot --headless --path . --import`:

	python3 assets/source/world/village/farm/write_imports.py

glbs: tangents on (normal map), LODs on, the glb material world_village_farm mapped to the shared external
assets/textures/world/village/farm/world_village_farm.tres (one material for every instance of every farm prop); no
import script (the farm glbs have a single Body node). Textures: albedo BC7 high quality sRGB, normal BC5 (normal map,
OpenGL), ORM BC7 linear, mipmaps (same settings as the buildings kit). An existing file keeps its [remap] / [deps]
header (the uid); only the [params] section is rewritten.
"""
import json
import os

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", "..", "..", ".."))
TEX_RES = "res://assets/textures/world/village/farm"
NAME = "world_village_farm"

GLB_PARAMS = """[params]

nodes/root_type=""
nodes/root_name=""
nodes/root_script=null
mesh_library/use_node_names_as_mesh_names=false
array_mesh/deduplicate_surfaces=true
nodes/apply_root_scale=true
nodes/root_scale=1.0
nodes/import_as_skeleton_bones=false
nodes/use_name_suffixes=true
nodes/use_node_type_suffixes=true
meshes/ensure_tangents=true
meshes/generate_lods=true
meshes/create_shadow_meshes=true
meshes/light_baking=1
meshes/lightmap_texel_size=0.2
meshes/force_disable_compression=false
skins/use_named_skins=true
animation/import=true
animation/fps=30
animation/trimming=false
animation/remove_immutable_tracks=true
animation/import_rest_as_RESET=false
import_script/path=""
materials/extract=0
materials/extract_format=0
materials/extract_path=""
_subresources={
"materials": {
"%(name)s": {
"use_external/enabled": true,
"use_external/fallback_path": "%(tex)s/%(name)s.tres",
"use_external/path": "%(tex)s/%(name)s.tres"
}
}
}
gltf/naming_version=2
gltf/embedded_image_handling=0
gltf/texture_map_mode=1
"""

TEX_PARAMS = """[params]

compress/mode=2
compress/high_quality=%(hq)s
compress/lossy_quality=0.7
compress/uastc_level=0
compress/rdo_quality_loss=0.0
compress/hdr_compression=1
compress/normal_map=%(nm)d
compress/channel_pack=%(cp)d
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


def write(path, head_default, params):
	if os.path.exists(path):
		head = open(path).read().split("[params]")[0].rstrip() + "\n\n"
	else:
		head = head_default
	with open(path, "w") as f:
		f.write(head + params)
	print("WROTE", path)


def main():
	import build_farm as B
	spec = B.load_spec()
	gids = []
	for pid in B.prop_ids(spec):
		gids.append(pid)
		if spec["props"][pid].get("breakable"):
			gids += [pid + "_broken_xn", pid + "_broken_xp"]
	for gid in gids:
		res = "res://assets/models/world/village/%s.glb" % gid
		path = os.path.join(REPO, "assets", "models", "world", "village", gid + ".glb.import")
		write(path, '[remap]\n\nimporter="scene"\nimporter_version=1\ntype="PackedScene"\n\n[deps]\n\nsource_file="%s"\n\n'
			  % res, GLB_PARAMS % {"tex": TEX_RES, "name": NAME})
	for kind, hq, nm, cp in (("albedo", "true", 0, 0), ("normal", "false", 1, 1), ("orm", "true", 0, 1)):
		res = "%s/%s_%s.png" % (TEX_RES, NAME, kind)
		path = os.path.join(REPO, res.replace("res://", "")) + ".import"
		write(path, '[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[deps]\n\nsource_file="%s"\n\n' % res,
			  TEX_PARAMS % {"hq": hq, "nm": nm, "cp": cp})


if __name__ == "__main__":
	import sys
	sys.path.insert(0, HERE)
	main()

"""Writes the Godot .import files of the village-house glbs and atlas textures, then run
`godot --headless --path . --import`:

	python3 assets/source/world/village/houses/write_imports.py

glbs (assets/models/world/village/vk_house_*, vk_inn_*): tangents on (normal map), LODs on, the glb material
world_village_houses mapped to the shared external assets/textures/world/village/houses/world_village_houses.tres (one
material for every instance of every house, intact and broken). No import script (no hidden nodes in this part).
Textures: the same import settings as the buildings atlas (albedo BC7 sRGB high quality, normal BC5 normal map, ORM
BC7 linear), copied from assets/textures/world/buildings/*.png.import. An existing file keeps its [remap] / [deps]
header (the uid); only the [params] section is rewritten.
"""
import json
import os

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", "..", "..", ".."))
TEX = "res://assets/textures/world/village/houses"
MAT = "world_village_houses"

PARAMS = """[params]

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
"%(mat)s": {
"use_external/enabled": true,
"use_external/fallback_path": "%(tex)s/%(mat)s.tres",
"use_external/path": "%(tex)s/%(mat)s.tres"
}
}
}
gltf/naming_version=2
gltf/embedded_image_handling=0
gltf/texture_map_mode=1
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
	spec = json.load(open(os.path.join(HERE, "specs", "houses.json")))
	for pid in spec["props"]:
		if pid.startswith("_"):
			continue
		for aid in (pid, pid + "_broken_xn", pid + "_broken_xp"):
			res = "res://assets/models/world/village/%s.glb" % aid
			glb = os.path.join(REPO, "assets", "models", "world", "village", aid + ".glb")
			write(glb + ".import", '[remap]\n\nimporter="scene"\nimporter_version=1\ntype="PackedScene"\n\n[deps]\n\n'
					'source_file="%s"\n\n' % res, PARAMS % {"tex": TEX, "mat": MAT})
	src = os.path.join(REPO, "assets", "textures", "world", "buildings")
	for kind in ("albedo", "normal", "orm"):
		params = "[params]" + open(os.path.join(src, "world_buildings_%s.png.import" % kind)).read().split("[params]")[1]
		png = os.path.join(REPO, "assets", "textures", "world", "village", "houses", "%s_%s.png" % (MAT, kind))
		write(png + ".import", '[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[deps]\n\n'
				'source_file="%s/%s_%s.png"\n\n' % (TEX, MAT, kind), params)


if __name__ == "__main__":
	main()

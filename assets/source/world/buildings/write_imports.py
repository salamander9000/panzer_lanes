"""Writes the Godot .import files of the building glbs (assets/models/world/<id>.glb.import), then run
`godot --headless --path . --import`:

	python3 assets/source/world/buildings/write_imports.py

Every building: import script import_buildings.gd (hides Wreck), tangents on (normal map), LODs on, the glb materials
world_buildings / world_buildings_team mapped to the shared external .tres in assets/textures/world/buildings/ (one
material for every instance of every building). An existing file keeps its [remap] / [deps] header (the uid); only
the [params] section is rewritten.
"""
import json
import os

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", "..", ".."))
TEX = "res://assets/textures/world/buildings"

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
import_script/path="res://assets/source/world/buildings/import_buildings.gd"
materials/extract=0
materials/extract_format=0
materials/extract_path=""
_subresources={
"materials": {
"world_buildings": {
"use_external/enabled": true,
"use_external/fallback_path": "%(tex)s/world_buildings.tres",
"use_external/path": "%(tex)s/world_buildings.tres"
},
"world_buildings_team": {
"use_external/enabled": true,
"use_external/fallback_path": "%(tex)s/world_buildings_team.tres",
"use_external/path": "%(tex)s/world_buildings_team.tres"
}
}
}
gltf/naming_version=2
gltf/embedded_image_handling=0
gltf/texture_map_mode=1
"""


def main():
	spec = json.load(open(os.path.join(HERE, "specs", "buildings.json")))
	for pid in spec["props"]:
		if pid.startswith("_"):
			continue
		glb = os.path.join(REPO, "assets", "models", "world", pid + ".glb")
		path = glb + ".import"
		if os.path.exists(path):
			head = open(path).read().split("[params]")[0].rstrip() + "\n\n"
		else:
			head = ('[remap]\n\nimporter="scene"\nimporter_version=1\ntype="PackedScene"\n\n[deps]\n\n'
					'source_file="res://assets/models/world/%s.glb"\n\n' % pid)
		with open(path, "w") as f:
			f.write(head + PARAMS % {"tex": TEX})
		print("WROTE", path)


if __name__ == "__main__":
	main()

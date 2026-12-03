"""Write the Godot import settings and shared materials of the nature kit part (no Godot needed; run, then import).

    python3 assets/source/world/nature/write_imports.py
    godot --headless --path . --import

- assets/textures/world/nature/world_nature_{albedo,normal,orm}.png.import: VRAM compressed (BC7 albedo / ORM, BC5
  normal map, OpenGL Y+), mipmaps on, no size limit (as tools/tank_texture_imports.sh does for the tanks).
- assets/textures/world/nature/world_nature.tres and world_nature_canopy.tres: StandardMaterial3D on the shared atlas
  (albedo, normal, ORM: AO from R, roughness from G). The canopy material is a separate resource so the view can give
  it the fair-view fade (it may swap it for its own fade material that samples the same three textures).
- assets/models/world/<prop>.glb.import for every nature prop: materials world_nature / world_nature_canopy mapped to
  those .tres (use_external), tangents on (normal map), LODs on. Existing [remap] / [deps] headers (uids) are kept.
"""
import json
from pathlib import Path

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[3]
TEX = "assets/textures/world/nature"
SPEC = json.loads((HERE / "specs/nature.json").read_text())
PROPS = [k for k in SPEC["props"] if not k.startswith("_")]

TEX_PARAMS = """[params]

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
animation/import=false
animation/fps=30
animation/trimming=false
animation/remove_immutable_tracks=true
animation/import_rest_as_RESET=false
import_script/path=""
materials/extract=0
materials/extract_format=0
materials/extract_path=""
_subresources={{
"materials": {{
"world_nature": {{
"use_external/enabled": true,
"use_external/fallback_path": "res://{tex}/world_nature.tres",
"use_external/path": "res://{tex}/world_nature.tres"
}},
"world_nature_canopy": {{
"use_external/enabled": true,
"use_external/fallback_path": "res://{tex}/world_nature_canopy.tres",
"use_external/path": "res://{tex}/world_nature_canopy.tres"
}}
}}
}}
gltf/naming_version=2
gltf/embedded_image_handling=0
gltf/texture_map_mode=1
"""

MATERIAL = """[gd_resource type="StandardMaterial3D" load_steps=4 format=3]

[ext_resource type="Texture2D" path="res://{tex}/world_nature_albedo.png" id="1"]
[ext_resource type="Texture2D" path="res://{tex}/world_nature_normal.png" id="2"]
[ext_resource type="Texture2D" path="res://{tex}/world_nature_orm.png" id="3"]

[resource]
resource_name = "{name}"
albedo_texture = ExtResource("1")
roughness = 1.0
roughness_texture = ExtResource("3")
roughness_texture_channel = 1
normal_enabled = true
normal_texture = ExtResource("2")
ao_enabled = true
ao_light_affect = 0.0
ao_texture = ExtResource("3")
ao_texture_channel = 0
texture_filter = 5
"""


def header(path: Path, importer: str, typ: str, src: str) -> str:
	if path.exists():
		text = path.read_text()
		return text.split("[params]")[0].rstrip() + "\n\n"
	return '[remap]\n\nimporter="%s"\ntype="%s"\n\n[deps]\n\nsource_file="res://%s"\n\n' % (importer, typ, src)


def main() -> None:
	tex = REPO / TEX
	for kind, hq, nmap, pack in (("albedo", "true", 0, 0), ("normal", "false", 1, 1), ("orm", "true", 0, 1)):
		png = "%s/world_nature_%s.png" % (TEX, kind)
		imp = REPO / (png + ".import")
		imp.write_text(header(imp, "texture", "CompressedTexture2D", png) + TEX_PARAMS.format(hq=hq, nmap=nmap, pack=pack))
		print("wrote", imp.relative_to(REPO))
	for name in ("world_nature", "world_nature_canopy"):
		p = tex / (name + ".tres")
		p.write_text(MATERIAL.format(tex=TEX, name=name))
		print("wrote", p.relative_to(REPO))
	for pid in PROPS:
		glb = "assets/models/world/%s.glb" % pid
		imp = REPO / (glb + ".import")
		imp.write_text(header(imp, "scene", "PackedScene", glb) + GLB_PARAMS.format(tex=TEX))
		print("wrote", imp.relative_to(REPO))


if __name__ == "__main__":
	main()

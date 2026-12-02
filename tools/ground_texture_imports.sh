#!/usr/bin/env bash
# Writes the Godot .import files of the world ground / water textures with the project's settings, then imports them.
# Usage: tools/ground_texture_imports.sh
# For res://assets/textures/world/ground/*_albedo.png, *_normal.png, macro_noise.png and res://assets/textures/world/water/*.png:
#   all:       mipmaps on (the terrain shader samples with filter_linear_mipmap_anisotropic: without mipmaps the far ground shimmers)
#   albedo:    compress/mode 2 (VRAM compressed, BC7 on the 1080 Ti), high_quality on
#   normal:    compress/mode 2 + compress/normal_map 1 (BC5 / RG, Z rebuilt by the renderer), channel_pack 1, process/normal_map_invert_y off
#              (the textures are OpenGL, Y+, what Godot wants)
#   noise:     lossless (compress/mode 0): grey noise, linear data (macro_noise, water_noise), channel_pack 1
# The *_rough.png files are not imported on purpose: the terrain shader takes the roughness per layer from the data
# (world.json map.terrain.layers.<id>.roughness); the maps stay in the folder for a later look.
# An existing .import file keeps everything before its params section (the remap block with the uid, the deps block); only the params
# are rewritten. A new one gets a minimal header (Godot assigns uid and path on the import).
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-$(command -v godot || echo /data/godot/Godot_v4.7.2-stable_linux.x86_64)}"
write_import() {   # file kind
  local png="$1" kind="$2" mode=2 hq=false nmap=0 pack=0
  case "$kind" in
    albedo) hq=true ;;
    normal) nmap=1; pack=1 ;;
    noise) mode=0; pack=1 ;;
  esac
  local header
  if [[ -f "$png.import" ]]; then
    header="$(sed '/^\[params\]/,$d' "$png.import")"
  else
    header="$(printf '[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[deps]\n\nsource_file="res://%s"' "$png")"
  fi
  {
    printf '%s\n\n' "$header"
    cat <<EOF
[params]

compress/mode=$mode
compress/high_quality=$hq
compress/lossy_quality=0.7
compress/uastc_level=0
compress/rdo_quality_loss=0.0
compress/hdr_compression=1
compress/normal_map=$nmap
compress/channel_pack=$pack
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
EOF
  } > "$png.import.tmp"
  mv "$png.import.tmp" "$png.import"
  echo "wrote $png.import"
}
shopt -s nullglob
for f in assets/textures/world/ground/*_albedo.png; do write_import "$f" albedo; done
for f in assets/textures/world/ground/*_normal.png assets/textures/world/water/water_normal.png; do write_import "$f" normal; done
for f in assets/textures/world/ground/macro_noise.png assets/textures/world/water/water_noise.png; do write_import "$f" noise; done
"$GODOT" --headless --path . --import >/dev/null 2>&1 || true

#!/usr/bin/env bash
# Writes the Godot .import files of a tank's baked textures with the project's settings, then imports them.
# Usage: tools/tank_texture_imports.sh <tank id> [<tank id> ...]
# For res://assets/textures/tanks/<id>/<id>_{albedo,albedo_camo,normal,orm}.png that exist (the artist's bake output):
#   all:     compress/mode 2 (VRAM compressed: BC7 / BC5 on the 1080 Ti, 4-8 bit per texel), mipmaps on, size limit none
#   albedo:  compress/high_quality on (BC7: painted gradients and camouflage do not block), channel_pack 0 (sRGB friendly)
#   normal:  compress/normal_map 1 (the importer treats it as a normal map: BC5 / RG, Z rebuilt in the shader), channel_pack 1,
#            process/normal_map_invert_y off (the bake is OpenGL, Y+, what Godot wants)
#   orm:     compress/high_quality on (BC7: R AO, G roughness, B metallic stay clean), channel_pack 1 (linear data, no sRGB)
# An existing .import file keeps everything before its params section (the remap block with the uid the .tres files refer to,
# and the deps block); only the params are rewritten. A new one gets a minimal header (Godot assigns uid and path on the
# import). Not for assets/textures/tanks/detail/*.png: those are inputs of the Blender bake only, the game never loads them.
# Check afterwards with
#   godot --headless --path . --script res://assets/source/tanks/check_textures.gd -- <id>
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-$(command -v godot || echo /data/godot/Godot_v4.7.2-stable_linux.x86_64)}"
(( $# > 0 )) || { echo "usage: $0 <tank id> ..." >&2; exit 2; }
for id in "$@"; do
  dir="assets/textures/tanks/$id"
  for kind in albedo albedo_camo normal orm; do
    png="$dir/${id}_${kind}.png"
    [[ -f "$png" ]] || { echo "missing $png" >&2; continue; }
    hq=true; nmap=0; pack=0
    [[ "$kind" == normal ]] && { hq=false; nmap=1; pack=1; }
    [[ "$kind" == orm ]] && pack=1
    if [[ -f "$png.import" ]]; then
      header="$(sed '/^\[params\]/,$d' "$png.import")"   # [remap] (uid!) and [deps] stay as they are
    else
      header="$(printf '[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[deps]\n\nsource_file="res://%s"' "$png")"
    fi
    {
      printf '%s\n\n' "$header"
      cat <<EOF
[params]

compress/mode=2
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
  done
done
"$GODOT" --headless --path . --import >/dev/null 2>&1 || true

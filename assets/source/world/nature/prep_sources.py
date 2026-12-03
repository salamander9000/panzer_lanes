"""Copy the CC0 tiling sources of the nature atlas from the art cache into the repo as small bake inputs.

    python3 assets/source/world/nature/prep_sources.py

Reads /data/art/cache/{polyhaven,ambientcg}/<id>/ (raw 1k downloads, URLs in the cache's files.json / the README),
writes assets/textures/world/nature/source/<id>_{albedo,height}.jpg at 512 px (bake input only; the folder has a
.gdignore, the game never loads them). Run once after downloading; the bake reads only the repo copies.
"""
from pathlib import Path

from PIL import Image

REPO = Path(__file__).resolve().parents[4]
CACHE = Path("/data/art/cache")
OUT = REPO / "assets/textures/world/nature/source"
SIZE = 512
POLYHAVEN = ["rock_wall_10", "old_stone_wall", "bark_brown_02", "bark_willow", "pine_bark", "weathered_planks",
             "brown_mud_leaves_01", "cobblestone_floor_04", "castle_wall_varriation"]
AMBIENTCG = ["Moss002", "Rock030", "ThatchedRoof001A", "Grass004"]


def save(src: Path, dst: Path, grey: bool) -> None:
    im = Image.open(src).convert("L" if grey else "RGB").resize((SIZE, SIZE), Image.LANCZOS)
    im.save(dst, quality=90, optimize=True)
    print("wrote", dst.relative_to(REPO))


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    (OUT / ".gdignore").write_text("")
    for i in POLYHAVEN:
        d = CACHE / "polyhaven" / i
        save(d / f"{i}_diff_1k.jpg", OUT / f"{i}_albedo.jpg", False)
        save(d / f"{i}_disp_1k.jpg", OUT / f"{i}_height.jpg", True)
    for i in AMBIENTCG:
        d = CACHE / "ambientcg" / i
        save(d / f"{i}_1K-JPG_Color.jpg", OUT / f"{i}_albedo.jpg", False)
        save(d / f"{i}_1K-JPG_Displacement.jpg", OUT / f"{i}_height.jpg", True)


if __name__ == "__main__":
    main()

"""panzer_lanes Comet I builder: explicit-coordinate spec (vertices placed on the blueprint views) -> one .glb.

    blender -b --factory-startup -P assets/source/tanks/build_comet.py -- \
        --spec assets/source/tanks/specs/comet.json --out assets/models/tanks/comet.glb [--blend x.blend] [--strict]
    blender -b --factory-startup -P assets/source/tanks/build_comet.py -- \
        --spec assets/source/tanks/specs/comet.json --variants assets/source/tanks/specs/comet_variants.json \
        --out assets/models/tanks/comet_variants.glb

The British tanks share one build path (build_crusader.py runs it too): the build steps of build_matilda2.py (hull /
turret part lists, Gun node with its own mantlet, running gear from `running_gear.loop_circles` and `wheels` lathes +
toothed sprocket, CHECK lines measured vs data, variants glb per ADR 0025) and uk_common.py (paint scheme,
determinism, edge-wear rules, nation mark). Everything Comet-specific is data in specs/comet.json: Christie running
gear with return rollers (the rollers are one more `wheels` lathe entry and four more `loop_circles`, so the track's
top run lies on them), the Type A exhaust cowls, the welded turret with its cast front and rear bin. This module only
runs that path, so a Comet change never touches the Matilda / Crusader builds (references and method:
design/models/comet/README.md).
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_matilda2 as uk_build  # noqa: E402

if __name__ == "__main__":
	uk_build.main()

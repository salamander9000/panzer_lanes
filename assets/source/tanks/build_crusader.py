"""panzer_lanes Crusader III builder: explicit-coordinate spec (vertices placed on the blueprint views) -> one .glb.

    blender -b --factory-startup -P assets/source/tanks/build_crusader.py -- \
        --spec assets/source/tanks/specs/crusader.json --out assets/models/tanks/crusader.glb [--blend x.blend] [--strict]
    blender -b --factory-startup -P assets/source/tanks/build_crusader.py -- \
        --spec assets/source/tanks/specs/crusader.json --variants assets/source/tanks/specs/crusader_variants.json \
        --out assets/models/tanks/crusader_variants.glb

The British tanks share one build path: the build steps of build_matilda2.py (hull / turret part lists, Gun node
with its own mantlet, running gear from `running_gear.loop_circles` and `wheels` lathes + toothed sprocket, CHECK
lines measured vs data, variants glb per ADR 0025) and uk_common.py (paint scheme, determinism, edge-wear rules,
nation mark). Everything Crusader-specific is data in specs/crusader.json (Christie running gear: five big twin road
wheels on the loop circles, no return rollers, so the top run lies on the wheels) and crusader_variants.json; this
module only runs that path, so a Crusader change never touches the Matilda build (references and method:
design/models/crusader/README.md).
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_matilda2 as uk_build  # noqa: E402

if __name__ == "__main__":
	uk_build.main()

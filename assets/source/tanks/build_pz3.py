"""panzer_lanes Pz III Ausf. L builder (reference-driven, ADR 0017): spec -> assets/models/tanks/pz3.glb.

    blender -b --factory-startup -P assets/source/tanks/build_pz3.py -- \
        --spec assets/source/tanks/specs/pz3.json --out assets/models/tanks/pz3.glb [--blend x.blend] [--strict]
    blender -b --factory-startup -P assets/source/tanks/build_pz3.py -- \
        --spec assets/source/tanks/specs/pz3.json --variants assets/source/tanks/specs/pz3_variants.json \
        --out assets/models/tanks/pz3_variants.glb

Everything lives in pz3_common.py (shared with the StuG III builder: same chassis spec specs/pz3_chassis.json).
References, measurements and method: design/models/pz3/README.md.
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import pz3_common  # noqa: E402

if __name__ == "__main__":
	pz3_common.main()

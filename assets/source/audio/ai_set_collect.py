#!/usr/bin/env python3
"""Copy David's picked raw takes from the two earlier rounds into <work>/raw/orig/ and write their manifest.

Sources (outside git): /data/art/work/panzer_lanes/ai_models/raw/{moss,sa3m}/ + takes.jsonl (model comparison, 2026-12-06) and
/data/art/work/panzer_lanes/ai_sounds/raw/ + log.jsonl (Stable Audio 3 Small SFX round, 2026-12-02).
Output: <work>/raw/orig/<id>.<ext> and <work>/raw/orig/manifest.jsonl (one JSON line per take with model, prompt, seed, steps, cfg).
The ids are "<model>:<file stem>" style names used by ai_set_picks.json, e.g. "sa3m_explosion_p0_s4102".
"""
import json
import shutil
from pathlib import Path

WORK = Path("/data/art/work/panzer_lanes/ai_sound_set")
AM = Path("/data/art/work/panzer_lanes/ai_models/raw")
AS = Path("/data/art/work/panzer_lanes/ai_sounds/raw")

# (new id, source file, model key, lookup key)
MODEL_TAKES = [
    ("sa3m_explosion_p0_s4102", "sa3m", "explosion_p0_s4102"), ("sa3m_explosion_p0_s4100", "sa3m", "explosion_p0_s4100"),
    ("moss_cannon_88_p0_s8801", "moss", "cannon_88_p0_s8801"), ("moss_explosion_p0_s4102", "moss", "explosion_p0_s4102"),
    ("moss_explosion_p1_s4201", "moss", "explosion_p1_s4201"), ("moss_explosion_p2_s4301", "moss", "explosion_p2_s4301"),
    ("moss_engine_idle_p0_s6100", "moss", "engine_idle_p0_s6100"), ("moss_engine_idle_p2_s6301", "moss", "engine_idle_p2_s6301"),
    ("sa3m_engine_idle_p1_s6201", "sa3m", "engine_idle_p1_s6201"),
    ("sa3m_engine_drive_p0_s6501", "sa3m", "engine_drive_p0_s6501"), ("sa3m_engine_drive_p2_s6702", "sa3m", "engine_drive_p2_s6702"),
    ("moss_engine_drive_p2_s6702", "moss", "engine_drive_p2_s6702"), ("moss_engine_drive_p0_s6501", "moss", "engine_drive_p0_s6501"),
]
SMALL_TAKES = [("small_sfx_explosion_L1_s7302", 192), ("small_sfx_explosion_L2_s4214", 80), ("small_sfx_explosion_L1b_s4901", 139),
               ("small_sfx_ricochet_L1_s7210", 186)]


def main():
    out = WORK / "raw" / "orig"
    out.mkdir(parents=True, exist_ok=True)
    recs = []
    for new, model, stem in MODEL_TAKES:
        log = {json.loads(line)["file"].rsplit("/", 1)[-1].rsplit(".", 1)[0]: json.loads(line)
               for line in (AM / model / "takes.jsonl").open() if line.strip()}
        r = dict(log[stem])
        src = AM / model / (stem + (".wav" if model == "moss" else ".flac"))
        dst = out / (new + src.suffix)
        shutil.copy2(src, dst)
        r.update(id=new, file=dst.name, origin=str(src), round="2026-12-06 model comparison")
        recs.append(r)
    log = {json.loads(line)["id"]: json.loads(line) for line in (AS / "log.jsonl").open() if line.strip()}
    for new, lid in SMALL_TAKES:
        r = dict(log[lid])
        src = Path(r["file"])
        dst = out / (new + src.suffix)
        shutil.copy2(src, dst)
        r.update(id=new, file=dst.name, origin=str(src), round="2026-12-02 Small SFX round")
        recs.append(r)
    (out / "manifest.jsonl").write_text("".join(json.dumps(r) + "\n" for r in recs))
    print(len(recs), "picked takes copied to", out)


if __name__ == "__main__":
    main()

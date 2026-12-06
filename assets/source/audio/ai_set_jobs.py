#!/usr/bin/env python3
"""Job lists for the AI sound set (2026-12-06): which takes to generate, with which prompt / seed / steps / cfg.

Writes <work>/jobs/sa3m.json (Stable Audio 3 Medium via ComfyUI, ai_gen_sa3.py) and <work>/jobs/moss.json
(MOSS-SoundEffect v2.0, ai_gen_moss.py). Nothing here touches the GPU. The prompts are copied verbatim from the
comparison round's prompts.json (/data/art/work/panzer_lanes/ai_models/prompts.json) so a "variation" is the same
model + prompt + settings as David's pick with a new seed.

Why the guns use explosion prompts: David picked his 37..128 mm gun sounds from the "tank destroyed" takes
(plus one MOSS "88 mm" take for 50 mm), see ai_set_picks.json.

Usage: python3 ai_set_jobs.py [--work /data/art/work/panzer_lanes/ai_sound_set]
"""
import argparse
import json
from pathlib import Path

WORK = Path("/data/art/work/panzer_lanes/ai_sound_set")
NEG = "music, melody, singing, voice, speech, talking, crowd, cartoon, laser, sci-fi, low quality, distorted, clipping"

PROMPTS = {
    ("cannon_88", 0): "A single German 88 mm heavy tank cannon firing outdoors, close by: enormous muzzle blast, sharp crack and a very deep low boom, long rumbling echo rolling across a valley for about three seconds. One shot only, realistic field recording.",
    ("explosion", 0): "A tank's ammunition explodes: a massive deep explosion with a huge low boom, metal debris and fragments raining down, then several smaller crackling secondary blasts as rounds cook off, a low burning rumble fading out. Realistic.",
    ("explosion", 1): "Armored vehicle destroyed by a huge internal explosion, deep bass blast, heavy steel parts clattering to the ground, popping ammunition cook-off, fire crackling, outdoor.",
    ("explosion", 2): "Close massive explosion of a tank, thunderous boom with rolling echo, falling metal debris, secondary explosions, war sound effect, no music.",
    # new in this round: ricochet, one prompt per phrasing style of the earlier set
    ("ricochet_new", 0): "An armour-piercing tank shell glances off a thick steel armour plate: a sharp hard metallic impact with a ringing strike, then a short falling-pitch whine as the shell deflects away. Realistic, not cartoon.",
    ("ricochet_new", 1): "Heavy tank shell ricochet off steel armour, sharp loud metal impact clang followed by a short descending whine as the projectile tumbles away, outdoor, realistic.",
}
SECONDS = {"cannon_88": 4.0, "explosion": 5.0, "ricochet_new": 2.5}


def job(model, sound, pi, seed, steps, cfg, tag=""):
    return dict(id=f"{sound}_p{pi}_s{seed}{tag}", model=model, sound_id=sound, prompt_idx=pi, prompt=PROMPTS[(sound, pi)],
                negative=NEG, seed=seed, steps=steps, cfg=cfg, seconds=SECONDS[sound], tag=tag)


def sa3m_jobs():
    j = []
    # variations of the two sa3m gun picks (explosion p0, seeds 4102 / 4100 at 8 steps cfg 1): 24 new seeds, same prompt
    j += [job("sa3m", "explosion", 0, s, 8, 1.0) for s in range(4110, 4134)]
    # ricochet, 2 prompts x 5 seeds
    for pi in (0, 1):
        j += [job("sa3m", "ricochet_new", pi, 3600 + 10 * pi + k, 8, 1.0) for k in range(5)]
    return j


def moss_jobs():
    j = []
    # 4 new seeds per pick at 30 steps / cfg 4 (the settings David heard)
    for sound, pi, base in (("cannon_88", 0, 8810), ("explosion", 0, 4110), ("explosion", 1, 4210), ("explosion", 2, 4310)):
        j += [job("moss", sound, pi, base + k, 30, 4.0) for k in range(4)]
    # ricochet, 2 prompts x 5 seeds at 30 steps
    for pi in (0, 1):
        j += [job("moss", "ricochet_new", pi, 3600 + 10 * pi + k, 30, 4.0) for k in range(5)]
    # David's picked seeds re-rendered at the card's recommended 100 steps (~190 s each)
    for sound, pi, seed in (("cannon_88", 0, 8801), ("explosion", 0, 4102), ("explosion", 1, 4201), ("explosion", 2, 4301)):
        j.append(job("moss", sound, pi, seed, 100, 4.0, tag="_st100"))
    return j


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--work", default=str(WORK))
    a = ap.parse_args()
    out = Path(a.work) / "jobs"
    out.mkdir(parents=True, exist_ok=True)
    (out / "sa3m.json").write_text(json.dumps(sa3m_jobs(), indent=1))
    (out / "moss.json").write_text(json.dumps(moss_jobs(), indent=1))
    print(len(sa3m_jobs()), "sa3m jobs,", len(moss_jobs()), "moss jobs ->", out)


if __name__ == "__main__":
    main()

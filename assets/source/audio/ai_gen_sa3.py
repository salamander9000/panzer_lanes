#!/usr/bin/env python3
"""Run a jobs JSON (ai_set_jobs.py) through Stable Audio 3 via a running ComfyUI HTTP API.

Start / stop ComfyUI (own transient unit, port 8189; the checkpoints live in /data/art/tools/sd-models):
  systemd-run --user --quiet --unit=pl-sa3-comfyui --working-directory=/data/art/tools/comfyui \
    /bin/sh -c 'exec /data/art/tools/comfyui/.venv/bin/python main.py --listen 127.0.0.1 --port 8189 --disable-auto-launch --preview-method none'
  systemctl --user stop pl-sa3-comfyui

Usage: ai_gen_sa3.py JOBS.json [--out DIR] [--ckpt stable_audio_3_medium.safetensors] [--sampler lcm] [--scheduler simple]
Writes DIR/<job id>.flac (44.1 kHz stereo FLAC, -12 dB applied inside the graph exactly like the comparison round, so
a new seed is comparable with David's pick) and appends one JSON line per take to DIR/manifest.jsonl
(model, prompt, seed, steps, cfg, ...). Jobs already in the manifest are skipped.
"""
import argparse
import json
import os
import shutil
import time
import urllib.request
from pathlib import Path

URL = os.environ.get("COMFY_URL", "http://127.0.0.1:8189")
COMFY_OUT = Path("/data/art/tools/comfyui/output")


def workflow(ckpt, prompt, negative, seconds, seed, steps, cfg, sampler, scheduler, prefix):
    return {
        "1": {"class_type": "CheckpointLoaderSimple", "inputs": {"ckpt_name": ckpt}},
        "2": {"class_type": "CLIPLoader", "inputs": {"clip_name": "t5gemma_b_b_ul2.safetensors", "type": "stable_audio", "device": "default"}},
        "3": {"class_type": "CLIPTextEncode", "inputs": {"clip": ["2", 0], "text": prompt}},
        "4": {"class_type": "CLIPTextEncode", "inputs": {"clip": ["2", 0], "text": negative}},
        "5": {"class_type": "EmptyLatentAudio", "inputs": {"seconds": seconds, "batch_size": 1}},
        "6": {"class_type": "KSampler", "inputs": {"model": ["1", 0], "positive": ["3", 0], "negative": ["4", 0], "latent_image": ["5", 0],
              "seed": seed, "steps": steps, "cfg": cfg, "sampler_name": sampler, "scheduler": scheduler, "denoise": 1.0}},
        "7": {"class_type": "VAEDecodeAudio", "inputs": {"samples": ["6", 0], "vae": ["1", 2]}},
        "9": {"class_type": "AudioAdjustVolume", "inputs": {"audio": ["7", 0], "volume": -12}},
        "8": {"class_type": "SaveAudio", "inputs": {"audio": ["9", 0], "filename_prefix": prefix}},
    }


def post(path, data):
    req = urllib.request.Request(URL + path, data=json.dumps(data).encode(), headers={"Content-Type": "application/json"})
    return json.loads(urllib.request.urlopen(req).read())


def get(path):
    return json.loads(urllib.request.urlopen(URL + path).read())


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("jobs")
    ap.add_argument("--out", default="/data/art/work/panzer_lanes/ai_sound_set/raw/sa3m")
    ap.add_argument("--ckpt", default="stable_audio_3_medium.safetensors")
    ap.add_argument("--sampler", default="lcm")
    ap.add_argument("--scheduler", default="simple")
    a = ap.parse_args()
    out = Path(a.out)
    out.mkdir(parents=True, exist_ok=True)
    log = out / "manifest.jsonl"
    done = {json.loads(line)["id"] for line in log.open() if line.strip()} if log.exists() else set()
    for j in json.loads(Path(a.jobs).read_text()):
        if j["id"] in done:
            continue
        prefix = f"pl_ai_sound_set/{j['id']}"
        t0 = time.time()
        pid = post("/prompt", {"prompt": workflow(a.ckpt, j["prompt"], j["negative"], j["seconds"], j["seed"], j["steps"], j["cfg"],
                                                  a.sampler, a.scheduler, prefix)})["prompt_id"]
        while True:
            h = get(f"/history/{pid}")
            if pid in h and (h[pid].get("status", {}).get("completed") or h[pid].get("status", {}).get("status_str") == "error"):
                break
            time.sleep(0.1)
        dt = time.time() - t0
        rec = dict(j, ckpt=a.ckpt, sampler=a.sampler, scheduler=a.scheduler, gen_seconds=round(dt, 2))
        try:
            info = h[pid]["outputs"]["8"]["audio"][0]
            src = COMFY_OUT / info.get("subfolder", "") / info["filename"]
            dst = out / f"{j['id']}{src.suffix}"
            shutil.move(src, dst)
            rec["file"] = dst.name
        except Exception as e:  # noqa: BLE001
            rec["error"] = f"{e}: {json.dumps(h.get(pid, {}).get('status'))[:300]}"
        with log.open("a") as f:
            f.write(json.dumps(rec) + "\n")
        print(j["id"], f"{dt:.1f}s", rec.get("file", rec.get("error")), flush=True)


if __name__ == "__main__":
    main()

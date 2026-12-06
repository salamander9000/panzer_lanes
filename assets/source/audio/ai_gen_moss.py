#!/usr/bin/env python3
"""Generate takes with MOSS-SoundEffect v2.0 from a jobs JSON (ai_set_jobs.py); local, Pascal-friendly fp32 path.

Usage (needs the venv /data/art/tools/moss-sfx-venv, code /data/art/tools/moss-tts, weights
/data/art/cache/models/moss-soundeffect-v2.0; ~56 s/take at 30 steps, ~190 s at 100 steps on the GTX 1080 Ti):
  /data/art/tools/moss-sfx-venv/bin/python ai_gen_moss.py JOBS.json [--out DIR] [--sigma-shift 5.0]

Writes DIR/<job id>.wav (native 48 kHz mono 32-bit float, so clipping stays measurable) and appends one JSON line per
take to DIR/manifest.jsonl (model, prompt, seed, steps, cfg, ...). Jobs already in the manifest are skipped.
Derived from the comparison round's gen_moss.py (same pipeline, same duration convention " duration: X.Xs", the
shared negative prompt as CFG negative). Differences from upstream, all for the GTX 1080 Ti (sm_61):
 - fp32 weights, no bf16 autocast, torch.compile / CUDA graphs off, SDPA attention;
 - Qwen3 text encoder runs once per distinct prompt, embeddings are cached, then it is freed so the DiT fits;
 - the upstream pipeline always denoises a 30 s latent and crops: only the needed latent frames are VAE-decoded.
"""
import argparse
import json
import os
import subprocess
import sys
import threading
import time
from pathlib import Path

os.environ.setdefault("TORCHDYNAMO_DISABLE", "1")
os.environ.setdefault("HF_HOME", "/data/art/cache/models/hf")
os.environ.setdefault("HF_HUB_OFFLINE", "1")

REPO = Path("/data/art/tools/moss-tts/moss_soundeffect_v2")
sys.path.insert(0, str(REPO.parent))

import soundfile as sf  # noqa: E402
import torch  # noqa: E402
from moss_soundeffect_v2.diffsynth.pipelines.wan_audio import WanAudioPipeline  # noqa: E402

MODEL_DIR = "/data/art/cache/models/moss-soundeffect-v2.0"


class VramPoller(threading.Thread):
    """Peak GPU memory used by this process according to nvidia-smi (includes CUDA context)."""

    def __init__(self):
        super().__init__(daemon=True)
        self.peak = 0
        self.stop = False

    def run(self):
        pid = str(os.getpid())
        while not self.stop:
            try:
                out = subprocess.run(["nvidia-smi", "--query-compute-apps=pid,used_memory", "--format=csv,noheader,nounits"],
                                     capture_output=True, text=True, timeout=5).stdout
                for line in out.splitlines():
                    p, m = [x.strip() for x in line.split(",")]
                    if p == pid:
                        self.peak = max(self.peak, int(m))
            except Exception:  # noqa: BLE001
                pass
            time.sleep(1.0)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("jobs")
    ap.add_argument("--out", default="/data/art/work/panzer_lanes/ai_sound_set/raw/moss")
    ap.add_argument("--sigma-shift", type=float, default=5.0)
    ap.add_argument("--latent-seconds", type=int, default=30, help="length of the denoised latent (upstream: always 30)")
    a = ap.parse_args()

    out = Path(a.out)
    out.mkdir(parents=True, exist_ok=True)
    log = out / "manifest.jsonl"
    done = {json.loads(line)["id"] for line in log.open() if line.strip()} if log.exists() else set()
    jobs = json.loads(Path(a.jobs).read_text())
    negative = jobs[0]["negative"] if jobs else ""

    def fname(j):
        return f"{j['id']}.wav"

    jobs = [j for j in jobs if j["id"] not in done]
    print(f"{len(jobs)} takes to generate", flush=True)
    if not jobs:
        return

    t_load = time.time()
    pipe = WanAudioPipeline.from_pretrained(MODEL_DIR, device="cpu", torch_dtype=torch.float32)
    sr = int(json.loads(Path(MODEL_DIR, "model_index.json").read_text()).get("sample_rate", 48000))
    dev = "cuda"

    def fmt(j):
        return f"{j['prompt'].strip()} duration: {round(j['seconds'], 1):.1f}s"

    cache = {}
    pipe.text_encoder.to(dev)
    with torch.no_grad():
        for text in sorted({fmt(j) for j in jobs}):
            cache[text] = pipe.prompter.encode_prompt(text, positive=True, device=dev).cpu()
        if negative:
            cache[negative] = pipe.prompter.encode_prompt(negative, positive=False, device=dev).cpu()
    pipe.text_encoder = None
    pipe.prompter.text_encoder = None
    import gc
    gc.collect()
    torch.cuda.empty_cache()

    def cached_encode(prompt, positive=True, device="cuda"):
        return cache[prompt].to(device)

    pipe.prompter.encode_prompt = cached_encode
    pipe.dit.to(dev)
    pipe.vae.to(dev)
    pipe.device = dev
    pipe.torch_dtype = torch.float32
    pipe.dit.eval()

    # The full 30 s decode does not fit next to the DiT in 11 GB: decode only the needed latent frames
    # (+32 frames of context so the end of the take is unaffected) and crop afterwards.
    keep = {"frames": None}
    hop = int(pipe.vae.hop_length)
    orig_decode = pipe.vae.decode

    def decode_cropped(z):
        if keep["frames"] is not None:
            z = z[..., : keep["frames"]]
        return orig_decode(z)

    pipe.vae.decode = decode_cropped
    load_s = time.time() - t_load
    print(f"load + text embeddings: {load_s:.1f}s", flush=True)

    poll = VramPoller()
    poll.start()
    full = a.latent_seconds
    for n, j in enumerate(jobs, 1):
        torch.cuda.reset_peak_memory_stats()
        torch.cuda.synchronize()
        keep["frames"] = int(sr * j["seconds"]) // hop + 33
        t0 = time.time()
        with torch.no_grad():
            audio = pipe(
                prompt=fmt(j),
                negative_prompt=j["negative"],
                seed=j["seed"],
                cfg_scale=j["cfg"],
                sigma_shift=a.sigma_shift,
                num_inference_steps=j["steps"],
                num_samples=sr * full,
                num_channels=1,
                progress_bar_cmd=lambda x: x,
            )
        torch.cuda.synchronize()
        dt = time.time() - t0
        wav = audio[0, 0, : int(sr * j["seconds"])].float().cpu().numpy()
        f = fname(j)
        sf.write(out / f, wav, sr, subtype="FLOAT")
        rec = dict(j, file=f, gen_seconds=round(dt, 1), peak_vram_mb=round(torch.cuda.max_memory_allocated() / 2**20),
                   sample_rate=sr, latent_seconds=full, precision="fp32", sigma_shift=a.sigma_shift, nvidia_smi_peak_mb=poll.peak,
                   peak_abs=round(float(abs(wav).max()), 4))
        with log.open("a") as fh:
            fh.write(json.dumps(rec) + "\n")
        print(f"[{n}/{len(jobs)}] {f} {dt:.1f}s peak_abs={rec['peak_abs']} vram={rec['peak_vram_mb']}MB smi={poll.peak}MB", flush=True)
    poll.stop = True


if __name__ == "__main__":
    main()

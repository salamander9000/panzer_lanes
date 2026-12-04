"""Rebuild assets/audio/gun/fire_20.wav (small automatic guns, 12.7-40 mm; cues fire_20 / fire_37).

    python3 assets/source/audio/build_fire_20.py /data/art/cache/cannon_sources/ogsoundfx/423108_3325582-hq.mp3

Source: OGsoundFX "Autocannon - Shot 1" (freesound 423108, CC BY 4.0), the public HQ MP3 preview (the lossless
original needs a login and was not used). Processing: decode, equal-weight mono mix, constant -2 dB, 48 kHz PCM16,
then the tail is cut to KEEP_S with a plain linear fade over the last FADE_S (the full decode is 2.25 s; everything
after ~1.2 s is below -27 dBFS, but a magazine gun fires every 0.13-0.25 s and every shot is its own voice, so a
long tail only stacks). No EQ, compression, pitch shift or layers. The mp3 itself is never committed.
"""

import argparse
import hashlib
import io
from pathlib import Path
import subprocess
import wave

import numpy as np

SOURCE_SHA256 = "85864f1faf289f1a68a83fc8d595af230ac2f01bd33c35074921057391c626fe"
RATE = 48000
FULL_FRAMES = 108000
KEEP_S = 1.2
FADE_S = 0.4
OUTPUT = Path(__file__).resolve().parents[2] / "audio/gun/fire_20.wav"


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("preview", type=Path)
    source = parser.parse_args().preview
    if hashlib.sha256(source.read_bytes()).hexdigest() != SOURCE_SHA256:
        parser.error("not the credited Freesound HQ MP3 preview (SHA-256 mismatch)")

    # Seekable input lets FFmpeg honour the MP3's gapless metadata.
    pcm = subprocess.check_output([
        "ffmpeg", "-nostdin", "-v", "error", "-xerror", "-cpuflags", "0",
        "-c:a", "mp3float", "-i", str(source), "-map", "0:a:0",
        "-af", "pan=mono|c0=0.5*c0+0.5*c1,volume=-2dB",
        "-ar", str(RATE), "-c:a", "pcm_s16le", "-f", "s16le", "pipe:1",
    ])
    if len(pcm) != FULL_FRAMES * 2:
        raise ValueError(f"Unexpected decoded length: {len(pcm)} bytes")
    x = np.frombuffer(pcm, dtype="<i2").astype(np.float64)
    keep = int(round(KEEP_S * RATE))
    fade = int(round(FADE_S * RATE))
    x = x[:keep]
    ramp = np.linspace(1.0, 0.0, fade, endpoint=True)
    x[keep - fade:] *= ramp
    out = np.round(x).astype("<i2")

    buf = io.BytesIO()
    with wave.open(buf, "wb") as wav:
        wav.setparams((1, 2, RATE, 0, "NONE", "not compressed"))
        wav.writeframes(out.tobytes())
    result = buf.getvalue()
    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    OUTPUT.write_bytes(result)
    print(hashlib.sha256(result).hexdigest(), OUTPUT)


if __name__ == "__main__":
    main()

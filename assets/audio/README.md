# Phase 1 greybox duel audio

31 mono, 48 kHz clips (2.62 MB of audio). One-shots are 16-bit PCM WAV for clean transients and cheap repeat
playback; the longer engine beds are Vorbis OGG to keep the bank small. Godot import loops only the two engine
clips, from sample zero; shots import without compression, trim or normalization. These are sound-design
proxies, not historical recordings of the Sherman, Pz IV or Tiger. No optional loops in this pass.

## Event map

Paths are relative to this directory. Braces enumerate files explicitly: the empty entry means the canonical
basename, e.g. `fire_75{,_02,_03}.wav` is `fire_75.wav`, `fire_75_02.wav`, `fire_75_03.wav`.
`volume_db` is a starting **player gain** before spatial attenuation, not a baked dBFS measurement.
Descriptions are inferred from waveforms/spectra and construction, not a listening pass.

| File(s) | Event / type | `volume_db` | Waveform-based character | Input(s) and licence |
|---|---|---:|---|---|
| `gun/fire_75{,_02,_03}.wav` | M3 75 / KwK 40 fire, shot | -4 | Sharp attack and short outdoor echo; three separate reports. | YleArkisto 76 mm field gun, CC BY 4.0 |
| `gun/fire_88{,_02,_03}.wav` | KwK 36 fire, shot | -4 | Slower, deeper report with a low pulse and longer tail. | YleArkisto 76 mm field gun, CC BY 4.0; synthesized accents |
| `gun/fire_20.wav` | 12.7-40 mm fire (cues `fire_20`, `fire_37`), shot | -7 (`fire_20`), -5 and pitch 0.9 (`fire_37`) | Hard, dense autocannon report, loud for the first 0.4 s, then a decaying tail; a magazine gun stacks one voice per round. | OGsoundFX Autocannon Shot 1, CC BY 4.0 |
| `gun/reload_done{,_02}.wav` | Reload completes, shot | -5 | Two close clacks with a firmer second latch. | Nox_Sound metal, CC0 1.0 |
| `impact/pen{,_02,_03}.wav` | Armour penetration, shot | -5 | Weighty clang with a separate crunch and low thump. | Nox_Sound metal and stone, CC0 1.0; synthesized low accent |
| `impact/partial{,_02,_03}.wav` | Partial penetration, shot | -6 | Damped metal strike; shorter and less bright than pen. | Nox_Sound metal, CC0 1.0 |
| `impact/chip{,_02,_03}.wav` | Armour chip, shot | -6 | Short, light tap with little low-end body. | Nox_Sound metal, CC0 1.0 |
| `impact/ricochet{,_02,_03}.wav` | Armour ricochet, shot | -7 | Opening tick followed by a bright, downward-bending ting. | Nox_Sound metal, CC0 1.0; synthesized ring |
| `impact/ground{,_02,_03}.wav` | Shell hits terrain, shot | -2 | Low-passed dirt strikes with no ringing tail. | Sustainededed dirt via hotf, CC BY 4.0 |
| `impact/wall{,_02,_03}.wav` | Shell hits a wall/obstacle, shot | -3 | Brighter stone crack and a longer grit trail. | Nox_Sound stone via hotf, CC0 1.0 |
| `explosion/tank_destroyed{,_02}.wav` | Tank destroyed, shot | -4 | Broad initial blast, low aftershock and delayed stone debris. | unfa grenade and Nox_Sound stone via hotf, CC0 1.0; synthesized low layers |
| `engine/idle_loop.ogg` | Idling engine, loop | -8 | Steady low tractor pulses with the top end softened. | kyles tractor idle, CC0 1.0 |
| `engine/drive_loop.ogg` | Moving engine, loop | -8 | Same tractor at a higher pitch, with more midrange machinery texture; not a loaded-engine recording. | kyles tractor idle, CC0 1.0 |

For integration, pick one take per event. Crossfade idle to drive with speed and apply modest pitch changes
to the drive loop rather than restarting it at each speed change. Start with these levels, then check the
mix in play with engine, gun and impact voices running together. Released builds need attribution for the two
CC BY sources; see [CREDITS.md](../../CREDITS.md) for the original links, authors, licences and changes.

## Rebuild and verify

Requires Python 3 with NumPy, FFmpeg with `libvorbis` and `ffprobe`. Use the public Freesound HQ MP3 previews
(full-resolution downloads require a login). Save each as `<Freesound cache>/<id>/preview-hq.mp3`:

| ID | HQ preview |
|---|---|
| 332935 | [YleArkisto 76 mm field gun](https://cdn.freesound.org/previews/332/332935_4415905-hq.mp3) |
| 569555 | [Nox_Sound metal](https://cdn.freesound.org/previews/569/569555_9250976-hq.mp3) |
| 637884 | [kyles tractor](https://cdn.freesound.org/previews/637/637884_612689-hq.mp3) |

Additional inputs are the credited hotf `assets/audio/rt/` files `grenade_01.wav`, `grenade_02.wav`,
`impact_stone_01.wav`–`03.wav` and `impact_dirt_01.wav`–`03.wav`, as present at hotf revision `b90f426`.
Do not use the unlicensed WW2 archive. From the Panzer Lanes worktree on blackbird:

```bash
source /data/hotf/tools/art_paths.sh
export PYTHONDONTWRITEBYTECODE=1
python3 assets/source/audio/build_duel.py --freesound-cache "$HOTF_ART_CACHE/freesound" \
    --hotf-rt "$HOTF_ROOT/assets/audio/rt"
godot --headless --path "$PWD" --import
# Only needed if Godot generated fresh .import sidecars instead of using the checked-in ones:
python3 assets/source/audio/check_duel.py --set-imports
godot --headless --path "$PWD" --import
mkdir -p "$HOTF_ART_WORK/panzer_lanes/audio"
python3 assets/source/audio/check_duel.py > "$HOTF_ART_WORK/panzer_lanes/audio/metrics.tsv"
```

The audit reports duration, peak/RMS, codec/channel/rate (checked), spectral centroid and band energy for
every decoded file. The OGG check compares the decoded wrap sample step to nearby sample steps and compares
boundary levels; neither seam stands out by those measures. The 88 has 81–82% energy below 200 Hz versus
64–69% for the 75; ricochet puts at least 94% above 2 kHz. Pen/partial/chip descend in peak and duration;
partial also has less high-end energy than pen. These are engineering checks, not proof of how the cues read
on speakers or in the game mix.

## Small guns: fire_20 / fire_37 (2026-12-04)

[OGsoundFX "Autocannon - Shot 1"](https://freesound.org/people/OGsoundFX/sounds/423108/) (Olivier Girardot, CC BY 4.0; credit in
[CREDITS.md](../../CREDITS.md)) is the sound of the small automatic guns. David's trial picks (2026-12-02): good for 20 mm,
maybe 37 mm, not 75 mm and up. One file, two cues in `data/view/audio.json`: `fire_20` (12.7 and 20 mm, -7 dB) and `fire_37` (37 and 40 mm, -5 dB, pitch 0.9 so it reads a size bigger; its own cue so the 37 mm can get another sound
later). 50 mm and up keep `fire_75` / `fire_88` exactly (keys `50`, `75`, `88`; the 8 mm halftrack MG keeps `fire_75`, key `8`).
Source: the public HQ MP3 preview (51,624 bytes, SHA-256 `85864f1faf289f1a68a83fc8d595af230ac2f01bd33c35074921057391c626fe`),
cached outside git in `/data/art/cache/cannon_sources/ogsoundfx/`; the lossless original needs a login and was not used.

Processing (`assets/source/audio/build_fire_20.py`): full decode, equal-weight mono mix, constant -2 dB, 48 kHz PCM16, then the
tail is cut to **1.2 s** with a linear fade over the last 0.4 s (the original is 2.25 s; past 1.2 s it is below -27 dBFS). Why:
the game starts a new player for every shot (no voice cap, no cut-off), and the Luchs / Pz II / FlaK 43 fire a round every 0.25 s
and the twin .50 every 0.13 s; the long tail only piled up. No EQ, compression, pitch shift or layers. Output SHA-256
`668c3e9a317118d9f65552acc7d7de13816b605be090e4150442bfdb1fdb54b7` (57,600 frames, peak -2.2 dBFS), two builds identical.

```bash
python3 assets/source/audio/build_fire_20.py /data/art/cache/cannon_sources/ogsoundfx/423108_3325582-hq.mp3
godot --headless --path "$PWD" --import   # the .import sidecar keeps compress/mode=0 like the other shots
```

Overlap, by simulation (`assets/source/audio/render_small_gun_listen.py`, all voices summed): a 12-round twin .50 burst at 0.13 s
peaks at -1.9 dBFS at -7 dB cue gain (it would reach +1.1 dBFS, clipping, at -4 dB); a 10-round clip at 0.25 s peaks at -5.6 dBFS.
Not heard by an agent.

## Sound picks (David, 2026-12-02)

What David kept from the listening rounds in `/data/panzer_lanes/review/` (`cannon_sources_2026-12-02`,
`autocannon_trial`, `tank_sounds_2026-12-02`). Only the autocannon shot is in the game (fire_20 / fire_37, see above); each other pick needs the original file
(Freesound login), a `CREDITS.md` row and an in-game check before it replaces a cue.

| Sound | Licence | Use |
|---|---|---|
| [Autocannon Shot 1 423108](https://freesound.org/people/OGsoundFX/sounds/423108/), OGsoundFX | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) | 20 mm autocannon shot (heard in game); maybe 37 mm; not 75 mm and up |
| [Incoming Artillery Strike Cinematic Explosion 530886](https://freesound.org/people/EvanBoyerman/sounds/530886/), EvanBoyerman | [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/) | Incoming artillery shell (call-ins, roadmap 4.3) |
| [Explosion 2 423111](https://freesound.org/people/OGsoundFX/sounds/423111/), OGsoundFX | CC BY 4.0 | Maybe the artillery shell's explosion |
| [Explosion004 220062](https://freesound.org/people/klangfabrik/sounds/220062/), klangfabrik | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) | Maybe a big gun shot (David unsure) |

Rejected: the Prunus Productions tank pack, our own processed field-recording shots (Yle 76 mm, Yle 155 mm,
Tankfest 6-pdr), the mvehicles mortar cuts ("subpar"), and every other cannon, ricochet and explosion clip offered
on 2026-12-02. Still needed: a 75/76 mm shot, an 88 mm+ shot, a ricochet off armour and a tank-destroyed explosion.

### Picks from the AI model comparison (David, 2026-12-06)

From `/data/panzer_lanes/review/ai_models_2026-12-06/01_listen.html` (labels as on the page:
`model#rank · prompt variant · seed · steps, cfg`). They became the opt-in [AI sound set](#ai-sound-set-2026-12-06).

| Use | Take | David |
|---|---|---|
| 37 mm (maybe) | sa3m#2 · tank destroyed · p0 · 4102 · 8, cfg 1 | "smaller gun, maybe 37mm" |
| 50 mm | moss#2 · 88 mm section · p0 · 8801 · 30, cfg 4 | "usable, probably not 88mm but 50mm" |
| 50 / 75 mm | sa3m#1 · tank destroyed · p0 · 4100 · 8, cfg 1 | "fine for 50mm/75mm" (used as 75 mm) |
| 75 mm | moss#4 · tank destroyed · p0 · 4102 · 30 | "usable for a gun" |
| 88-90 mm | moss#3 · tank destroyed · p1 · 4201 · 30 | "some 88-90mm gun?" |
| 128-150 mm | moss#2 · tank destroyed · p2 · 4301 · 30 | "for some big gun 128/150mm" |
| Tank destroyed | small_sfx#1 · L1 · 7302 · 50, cfg 7; small_sfx#2 · L2 · 4214 · 8, cfg 1; small_sfx#3 · L1 · 4901 · 8, cfg 2 | all "probably" |
| Engine idle | moss#2 · p0 · 6100 ("usable"); moss#4 · p2 · 6301 ("probably usable"; dropped 2026-12-06, see below); sa3m#4 · p1 · 6201 ("maybe usable") | |
| Engine driving | sa3m#1 · p0 · 6501 ("quite usable"); sa3m#3 · p2 · 6702 ("quite usable"); moss#1 · p2 · 6702 ("probably usable"); moss#4 · p0 · 6501 ("maybe usable") | |
| Ricochet | small_sfx#4 · L1 · 7210 · 50, cfg 7 | "horrible, but maybe?????" |
| 20 mm | OGsoundFX Autocannon Shot 1 (above) | "good for 20 mm, maybe 37 mm" |

Everything else on that page was rejected. No penetration-hit pick: pen / partial / chip stay the current sounds.

## AI sound set (2026-12-06)

An **opt-in** sound set ([ADR 0059](../../design/decisions/0059-opt-in-audio-profiles.md)): profile `ai` in
`data/view/audio.json`; the original bank stays the default. Play it with `tools/play.sh -- --audio-profile=ai` or
Esc -> Settings -> Sound set (Original / AI / AI Alt, applies live, remembered). Files: [`ai/`](ai/README.md) (every
file's model, prompt, seed, steps, cfg and level gain; full prompts in `ai/sources.json`). Built by
`assets/source/audio/build_ai_set.py` from the picks in `ai_set_picks.json` (raw takes outside git in
`/data/art/work/panzer_lanes/ai_sound_set/raw/`, generators `ai_gen_moss.py`, `ai_gen_sa3.py`, selection
`ai_set_select.py`, audit `check_ai_set.py`; two builds byte-identical). **Chosen by measurement; no agent heard them.**

- **Guns, 3 takes per calibre**, David's take(s) first, then the nearest new seeds of the same model + prompt, or his
  seed re-rendered at 100 steps (MOSS). Calibre -> cue: 8 (MG) / 12.7 / 20 mm `fire_20` (OGsoundFX, unchanged), 37 / 40
  `fire_37`, 50 / 57 `fire_50`, 75-77 `fire_75`, 88-95 `fire_88`, 105 / 150 `fire_128`. Length 1.1 / 1.5 / 2.0 / 2.5 /
  3.0 s from 37 to 128; first-second RMS -20.5 / -19 / -17 / -16 / -14.5 dBFS, so weight grows with calibre
  (`volume_db` +5 for all since the 2026-12-06 listen, estimated). The 37 mm sits well below the hot `fire_20` (-14 dB RMS); raise `fire_37` if it
  sounds weak.
- **Tank destroyed:** David's three Small SFX picks. **Ricochet:** his small_sfx#4 pick (for now; a new attempt is on
  `review/ricochet_ai_2026-12-06/01_listen.html`).
- **Engines:** `ai` = his first choices, MOSS idle 6100 + SA3 Medium drive 6501, seamless 4.5 / 4.6 s loops, RMS
  matched (-21 dB), but different in character (idle centroid 148 Hz, almost all sub-bass; drive 305 Hz; the
  originals are ~900-1200 Hz), so on small speakers the idle may vanish. `ai_alt` = the same set with his backup drive,
  SA3 Medium 6702 (911 Hz, much closer to the originals), under the **same AI idle (MOSS 6100)**; the backup idle MOSS 6301
  was dropped (David 2026-12-06: "AI Alt is not bad when driving, but horrible when idle, it is just noise") and its file
  deleted. 6702 is about 2 LU louder than 6100, so `ai_alt` has `drive_db` -16 against `idle_db` -14.
- **Levels after David's listen (2026-12-06):** "gun sounds are not bad, but quiet; engine noise too loud". Measured
  (ffmpeg ebur128): original `fire_75` -24.6 LUFS (peak -3 dBFS), AI guns -23.5..-20.2 LUFS but peaks only -8..-9.5 dBFS
  (bass-heavy), AI engines -23.2 (idle 6100), -22.1 (drive 6501), -21.2 LUFS (drive 6702). So the AI `fire_*` cues sit at
  `volume_db` +5 (+9 dB, was -4; the Master limiter catches the peaks) and the AI engines at idle -14 / drive -15 (`ai`),
  -14 / -16 (`ai_alt`), all estimated; the Esc -> Settings -> Sound sliders (buses Guns / Engines / Effects) let David find the
  level by ear ([controls spec](../../design/specs/controls_camera.md#as-built)).
- **Licences:** MOSS-SoundEffect v2.0 (OpenMOSS) outputs, Apache 2.0: `fire_50*`, `fire_75.wav`, `fire_75_03.wav`,
  `fire_88*`, `fire_128*`, `idle_loop*.ogg`. **Stability AI Community License** (Stable Audio 3 Medium / Small SFX):
  `fire_37*`, `fire_75_02.wav`, `drive_loop*.ogg`, `tank_destroyed*`, `ricochet.wav`. David (2026-12-06): not for
  commercial release, just him and friends. **If that ever changes:** a commercial release needs the free Stability AI
  Community registration (<https://stability.ai/community-license>, under USD 1M annual revenue) and the "Powered by
  Stability AI" credit for those SA3 files. Credits: [CREDITS.md](../../CREDITS.md).

## Crew voices (2026-12-08)

Callout lines of the tank crew ("Fire!", "Loaded!", "We're hit!", ...), switchable in Settings between **our** generated
set and **local-only reference sets**. A bank is one directory = one language of one set, flat, with a `manifest.json`
(`bank_id`, `language`, `label`, `callouts` {16 ids: spotted, target, fire, loaded, hit_dealt, miss, ricochet, hit_taken,
engine_hit, on_fire, bailout, reloading, kill, move_out, halt, reverse -> list of file names, empty list = no equivalent},
`clips` {file: source, text, note}, `notes`). Clips are `<callout>_<NN>.ogg`: mono, 48 kHz Ogg Vorbis (q3), silence-trimmed
with a 30 ms pad, **-20 LUFS integrated per clip** (BS.1770, measured on the decoded file; 1 clip = 1 measurement, median of
our banks -20.2, range -20.6 .. -19.6), decoded true peak <= -1 dBTP. Callout texts and roles: `lines` in the picks file.

**Banks in git** (`assets/audio/voice/`, 2.6 MB total, own work): `ours_ic_de`, `ours_ic_en` (intercom chain),
`ours_radio_de`, `ours_radio_en` (radio chain). 16/16 callouts, 3 takes each (48 clips per bank). Voice only: **no engine
bed** (the game has its own engines).
- Voices: synthetic, written by [Qwen3-TTS-12Hz-1.7B-VoiceDesign](https://github.com/QwenLM/Qwen3-TTS) (Apache-2.0) and
  [Fun-CosyVoice3-0.5B-2512](https://github.com/FunAudioLLM/CosyVoice) (Apache-2.0), German voices for `_de`, English for `_en`.
  Three designed voices per language (commander, gunner, driver; the loader's lines use the gunner voice).
- Intercom chain (round 3, `ic` recipe): no pitch downshift (+0.5 st), 280 Hz high-pass, nasal / presence lift, steel box
  10 % wet, light hiss, band 250-3900 Hz, brightness guard (the processed voice keeps >= 95 % of the dry spectral centroid).
- Radio chain (round 3, `radio_clean` recipe): key-up and key-down squelch with click, band-pass (AM for German, FM for
  English), carrier hiss. `--radio-quality noisy` adds crackle / fades / drop-outs (they cost intelligibility: whisper-small
  ASR on `ours_radio_de` has median match 60 % with `noisy`, 86 % with `clean`).
- **Picks are provisional**: David has not listened to round 3 and will re-pick. Per callout: 1) Qwen3-TTS, the role's voice;
  2) CosyVoice3 commander (if its ASR match was >= 88 %); 3) Qwen3-TTS, another voice. Nothing was auditioned by ear
  (only ASR checks on the finished clips; some takes are mis-spoken, e.g. `ours_ic_de` `reverse_03`).

**Banks not in git** (local only, David's own copies of games, **never committed, never in CREDITS**): `ref_ro2` (de),
`ref_ro2_ru` (ru), `ref_wt_de` (de), `ref_wt_en` (en) live in `/data/art/cache/reference/crew_voices_game/<bank_id>/`
(README there). The game finds them by that path outside the repo; nothing under the repo's `assets/audio/voice/` may
carry a `ref_*` name.

### Regenerate

```bash
python=/data/art/tools/moss-sfx-venv/bin/python        # numpy, scipy, soundfile, pyloudnorm; ffmpeg with libvorbis on PATH
$python assets/source/audio/crew_voice_build.py                       # all four banks from crew_voice_picks.json
$python assets/source/audio/crew_voice_build.py --banks ours_ic_de    # one bank
$python assets/source/audio/crew_voice_build.py --generate            # also make dry takes that are missing (GPU, one job at a time)
$python assets/source/audio/crew_voice_build.py --make-default-picks  # rewrite the picks from the round-3 curation (selection.json)
godot --headless --path "$PWD" --import                                # new .ogg need their .import sidecars
```

`crew_voice_picks.json`: `lines` (callout -> de / en text, role, stress) and, per language, `callout -> [[engine, voice, take], ...]`
(engine `qwen` | `cosy`; take = `<voice>__<line>__<style>__s<seed>`, the dry file `raw/<engine dir>/<lang>/<take>.wav`).
The order is the `NN` in the file name; edit the list, rerun. A radio and an intercom clip with the same name use the same take.
The dry takes and the chain code are **not in git**: they live in `/data/art/work/panzer_lanes/crew_voices/` (audition pipeline
of 2026-12-06 .. 12-07, its `NOTES.md`; `raw/` takes from `gen_qwen.py` / `gen_cosy.py` in their venvs under `/data/art/tools/`,
`comms.py`, `comms3.py`, `mix_r3.py`). The script imports the chain from there; the review page of round 3 is
`review/crew_voices_2026-12-06/03_listen_round3.html`.

## Scenery destruction (2026-12-15)

33 mono 48 kHz 16-bit PCM WAVs in `scenery/` (11 cues x 3 variants, `<cue>_<n>.wav`, n = 1..3; Godot import: uncompressed,
no trim / normalize, like the duel bank). **Original synthesis, no recordings and no third-party input** (no
Freesound, no AI model): `assets/source/audio/build_scenery.py` builds them from NumPy noise, damped resonators
(wood, stone, steel, ceramic), stick-slip creaks, sweeps and Poisson clatter clouds with fixed seeds, so a rebuild is
bit-identical. Variants differ by seed (pitches, timings, counts). Not listened to by an agent: checked by
spectrogram and level numbers only; `volume_db` is the coder's to set in `data/view/audio.json`.
Peak is set per cue (the loud, big events hit -3 dBFS like `tank_destroyed`, small ones lower); RMS is what sets loudness
next to the impact set (pen -19, partial -20, chip -27, wall -30, ricochet -25, tank_destroyed -21..-22 dBFS).

| Cue | Length (s) | Peak / RMS dBFS (variant 1) | Character |
|---|---:|---|---|
| `scenery_tree_crack` | 0.68 | -5.0 / -25.5 | Hull rams a tree: dry wood snap, tearing fibres, short low creak. |
| `scenery_tree_fall` | 1.75 | -3.0 / -18.6 | Break and long creak, leaf swish through the crown, landing thud at ~0.95 s with leaf burst and settling branches. |
| `scenery_tree_shell` | 0.52 | -5.0 / -24.0 | Shell hit: bright explosive crack, dense splinter spray, no creak (centroid ~1.9 kHz vs ~0.9 kHz for the ram crack). |
| `scenery_shrub` | 0.42 | -9.0 / -27.2 | Thin snaps and a brisk brush rustle, nearly all above 2 kHz. |
| `scenery_fence` | 0.60 | -6.0 / -20.0 | Hollow plank clacks, splinters, boards falling. |
| `scenery_wall_stone` | 1.35 | -4.0 / -19.8 | Settling thump, grinding, big stones tumbling, clatter fading out. |
| `scenery_wall_brick` | 1.30 | -3.0 / -17.2 | Heavier slab thumps, faster and brighter clinking clatter, dust. |
| `scenery_house_collapse` | 2.70 | -3.0 / -18.7 | Timber snaps, cave-in boom, upper storey and last wall landing, masonry clatter, sliding roof tiles, dust, debris patter. |
| `scenery_barn_collapse` | 2.30 | -3.0 / -19.2 | Long low beam groans, three snaps, frame folds, hollow board crash, splinters, dust. |
| `scenery_ram_thud` | 0.42 | -5.0 / -20.1 | Low body thump, dull steel knock, short masonry crunch. |
| `scenery_debris` | 0.85 | -14.0 / -28.7 | Sparse small stones and chips pattering down; the tail layer. |

Rebuild (about 1 s, no inputs needed): `python3 assets/source/audio/build_scenery.py`, then
`godot --headless --path "$PWD" --import`. If Godot writes fresh `.import` sidecars, check they say `compress/mode=0`
(the generator's default for new WAVs here was `2`, IMA ADPCM, which smears transients; the checked-in ones are set to `0`).

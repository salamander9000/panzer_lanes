# 0059. Opt-in audio profiles (sound sets) as overlays on the original bank

- Status: Accepted
- Date: 2026-12-06
- Decided by: orchestrator (task `ai-sound-set`, on David's brief to compare an AI sound set in game)
- Area: game / audio

## Context

David picked usable takes from the local AI sound models (MOSS-SoundEffect, Stable Audio 3) and wants to hear
them in game next to the current sounds, without losing the current bank. Two earlier trials built a
`--audio-profile` switch in worktrees that were never merged (Prunus / mvehicles, OGsoundFX).

## Decision

- `data/view/audio.json` may hold named `profiles`. Each is an overlay on a deep copy of the base bank with three
  sections only: `cues` (change `files` / `volume_db` / `pitch` of a cue, or add a new cue with `files` +
  `volume_db`), `fire_by_caliber_mm` (replaces the map; every value must be a cue of the merged bank) and `engine`
  (existing fields).
- Any problem (unknown name, bad overlay, missing stream) gives the **whole original bank** plus a warning, never a
  half-applied set; `tools/validate_data.sh` rejects bad profiles.
- Selection: `--audio-profile=<name>` (wins for that run, not saved) or Esc -> Settings -> "Sound set" (applies live,
  saved in `user://settings.cfg`). Default is the original bank. View only; the sim never reads audio.
- First profile: `ai` (per-calibre fire cues 20 / 37 / 50 / 75 / 88 / 128, AI engines, tank destroyed, ricochet);
  see [assets/audio/README.md](../../assets/audio/README.md#ai-sound-set-2026-12-06).

## Alternatives

Overwriting the original files would hide the baseline; a separate audio loader per set duplicates `DuelAudio`.

## Consequences

David can switch sets mid-match to compare. Once he settles, the winning set can become the base bank and the
profile be removed. The `ai` set contains Stability AI model output: see the licence note in
[CREDITS.md](../../CREDITS.md).

## Amendment 2026-12-06 (audio-levels)

- Decided by: orchestrator (task `audio-levels`, on David's listen to the `ai` / `ai_alt` sets: "gun sounds are not bad, but they are quiet. And
  engine noise is too loud. ... AI Alt is not bad when driving, but horrible when idle, it is just noise. Also when you rotating on spot, it has
  still idle noise ... maybe you can put slider to menu and I can test what level is good?").
- **Buses and sliders.** Godot buses **Guns**, **Engines** and **Effects**, each sending to Master, are created at runtime from `audio.json` `mix`
  (global: a profile cannot overlay it), with one hard limiter on Master (ceiling -0.3 dB). Cues go to Guns by prefix (`fire_*`, so a profile's own fire
  cues too), the engine loops to Engines, everything else to Effects. Esc -> Settings -> Sound has a volume slider per bus (and Master) and "Reset
  levels"; a slider is the **bus volume in dB**, an offset on top of every cue's own `volume_db`, so it applies live to sounds already playing and to
  every sound set, with a short preview on release. Saved in `user://settings.cfg` `audio/<id>_db`. Master is applied as the limiter's pre-gain so
  the loudest setting cannot bypass the limiter.
- **Defaults rebalanced** (estimated from ebur128 measurements; David tunes them with the sliders): AI fire cues +5 dB (were -4), `ai` engines idle -14 /
  drive -15 (were -8 / -8). The original set is unchanged.
- **`ai_alt` pair:** the AI idle (MOSS 6100) + the alt drive (SA3M 6702), idle -14 / drive -16. The MOSS 6301 idle (`idle_loop_alt.ogg`) is dropped and its file
  deleted.
- **Engine load.** The engine crossfade and drive pitch follow a load 0..1 (speed fraction, pivot yaw rate x `turn_load`, held keys x `command_load`,
  smoothed with `load_smooth_s`) instead of the speed alone, so turning on the spot no longer idles. View-only (`game/audio`); the sim is untouched.

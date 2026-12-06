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

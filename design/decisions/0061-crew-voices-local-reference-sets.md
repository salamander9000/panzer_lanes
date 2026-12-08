# 0061. Crew voice lines with our set in git and local-only reference sets

- Status: Accepted
- Date: 2026-12-08
- Decided by: orchestrator (task `crew-voices`, on David's request: "add them to the game with option to switch to
  them; after we have done ours I can check for difference and feeling in the game")
- Area: game / audio

## Context

The crew-voice audition (`review/crew_voices_2026-12-06/`) produced TTS takes of our own crew lines. David wants to
hear them in play and compare them with the crew chatter of games he owns (Red Orchestra 2, War Thunder). The repo
is public: that game audio must never be committed.

## Decision

- **Crew voice** = short lines of the own tank's crew (first person, flat, not positional) on sim events of the own
  tank, on a new `Voice` bus with its own slider. View only; the sim is untouched. Mapping, cooldowns, priorities,
  chances, the global cap (one line at a time, a minimum gap, a higher priority may interrupt) and the language by
  nation live in `data/view/crew_voice.json`; as built: [crew_voice spec](../specs/crew_voice.md).
- **Voice sets** chosen in Esc -> Settings -> Sound -> "Crew voices" (live, saved) or `--crew-voice=<id>` for one
  run; independent of the "Sound set" of [ADR 0059](0059-opt-in-audio-profiles.md). A set is a list of banks (one
  language each, a `manifest.json` per bank); the option lists only sets with at least one playable bank.
- **Our sets** (`ours_ic` intercom, `ours_radio` radio) are in git under `assets/audio/voice/`, voice only (no
  engine bed), built by a re-runnable script from a pick list. **The picks are provisional**: David has not listened
  to round 3 yet and will re-pick; a new pick regenerates the banks.
- **Reference sets** (`ref_ro2`, `ref_wt`) are extracted from David's own game installs into
  `/data/art/cache/reference/crew_voices_game/` (override `PL_LOCAL_AUDIO_DIR`) and loaded at runtime from that
  absolute path, never imported through `res://`. They never enter git, LFS, CREDITS or a commit;
  `tools/check_local_only.sh` (run by `tools/validate_data.sh`) fails if one is tracked. On any other machine the
  reference entries simply do not appear. No TTS voice cloning of those actors.
- **Default: Ours (intercom)** (the feature David asked for; Off is one click away). David may veto.

## Alternatives

Committing short reference clips as "fair use" (rejected: public repo, licence rules in ASSETS); a separate build
with the reference audio (more machinery for a comparison that is local to blackbird anyway).

## Consequences

David compares our crew against RO2 and War Thunder in play on blackbird. When he has picked, the winning set stays
(or the picks change) and the reference sets can be dropped from the option list without touching the game code.

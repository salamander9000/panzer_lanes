# Crew voice

Status: **as built** (task `crew-voices`, [ADR 0061](../decisions/0061-crew-voices-local-reference-sets.md)). View only: the sim is untouched
and stays deterministic; everything lives in `game/audio/` and `data/view/crew_voice.json`.

## Purpose

The crew of the **own** tank talks: short first-person lines (flat, not positional) on what happens to the own tank, so David can hear
the feel of different voice sets in play: **ours** (generated, in git) and **local-only reference** sets of games he owns, switchable in
Esc -> Settings -> Sound -> "Crew voices". Independent of the "Sound set" of [ADR 0059](../decisions/0059-opt-in-audio-profiles.md).

## Code

| File | What |
|------|------|
| `game/audio/crew_voice_logic.gd` (`CrewVoiceLogic`) | pure `RefCounted`: event / state -> callout ids, cooldown / chance / cap / priority / interrupt decisions. Time and the RNG are passed in |
| `game/audio/crew_voice_banks.gd` (`CrewVoiceBanks`) | static: bank discovery, voice sets, set / language / take choice, loading a clip file, `validate` of the data |
| `game/audio/crew_voice.gd` (`CrewVoice`) | thin node: owns the players, the stream cache, the live set switch; fed by the duel |
| `game/duel/duel.gd` | `--crew-voice=`, the saved choice, makes the node in `_make_crew_voice` (child of the world root), calls `on_step(events, _sight.seen)` right after `DuelAudio.on_step` |
| `game/ui/pause_menu.gd` | the "Crew voices" option, the Voice slider (a normal bus row) |
| `tools/check_local_only.sh` | the guard, see [Local-only rule](#local-only-rule) |

## Data: `data/view/crew_voice.json`

All numbers are `estimated` (first guesses, not heard in play yet). Keys (also in [data/README](../../data/README.md)):

- `res_dir` (`res://assets/audio/voice`), `local_dir_default` (`/data/art/cache/reference/crew_voices_game`; the environment variable
  `PL_LOCAL_AUDIO_DIR` wins), `bus` (`voice`, a bus id of `audio.json` `mix`), `default_set` (`ours_ic`).
- `voice_sets[]` (the options, in order): `off` "Off"; `ours_ic` "Ours (intercom)" (res banks `ours_ic_de`, `ours_ic_en`); `ours_radio`
  "Ours (radio)" (`ours_radio_de`, `ours_radio_en`); `ref_ro2` "Reference: Red Orchestra 2 (local only)" (local banks `ref_ro2`,
  `ref_ro2_ru`); `ref_wt` "Reference: War Thunder (local only)" (`ref_wt_de`, `ref_wt_en`). Each `{id, label, where: none|res|local,
  banks, volume_db?}`; `volume_db` (0 now) is the player gain before the Voice slider.
- `language_by_nation`: germany `[de]`, usa `[en]`, uk `[en]`, ussr `[ru, en]` (the nation ids of `data/tanks/`).
- `cap`: `max_concurrent` 1, `min_gap_s` 1.5, `interrupt_min_priority_delta` 30.
- `callouts.<id>` for all 16 ids: `cooldown_s`, `priority`, `chance`, `plays_when_dead?`:

| callout | cooldown s | priority | chance |  | callout | cooldown s | priority | chance |
|---|---|---|---|---|---|---|---|---|
| bailout | 0 | 100 (dead ok) | 1 | | spotted | 8 | 50 | 1 |
| on_fire | 20 | 90 | 1 | | hit_dealt | 4 | 40 | 0.8 |
| engine_hit | 20 | 80 | 1 | | ricochet | 5 | 40 | 0.7 |
| kill | 5 | 70 | 1 | | miss | 6 | 30 | 0.5 |
| hit_taken | 5 | 60 | 0.8 | | move_out | 60 | 30 | 1 |
| fire | 12 | 20 | 0.25 | | loaded | 15 | 20 | 0.3 |
| halt | 25 | 10 | 0.35 | | reverse | 25 | 10 | 0.35 |
| target | 10 | 30 | 1 (not mapped) | | reloading | 10 | 20 | 1 (not mapped) |

- `hit_results.taken|dealt` (shell result -> callout), `miss_reasons`, `hp_thresholds`, `drive`: see the mapping.

## Mapping (own tank only)

Fed once per sim step with the step's events and `SightView.seen` (the enemy tanks the player's personal view sees). Candidates of one
step are tried in priority order (highest first, duplicates dropped); the first that passes the rules plays, the rest are normally held
back by the cap. `Gun.RELOAD_EPS` and the "full clip" rule are the ones of `DuelAudio`.

| Callout | Trigger (real sim events / own state) |
|---|---|
| `fire` | `shot_fired` with `tank` = own |
| `loaded` | state: own `reload_left_s` went from above `Gun.RELOAD_EPS` to 0 while alive, and (magazine gun) the clip is full, as `reload_done` of `DuelAudio` |
| `hit_dealt` | `shell_hit` / `splash_hit`, `owner` = own tank (not a unit's shell), target a tank (or wave unit) of **another team**, result in `hit_results.dealt`: `pen`, `partial` |
| `ricochet` | the same, result `ricochet` or `chip` (no damage worth a cheer: "it bounced") |
| `miss` | `shell_expired`, `owner` = own, `reason` in `miss_reasons` (`obstacle`, `ground`, `range`; not `smoke`, `protected`, `bounds`) |
| `hit_taken` | `shell_hit` / `splash_hit` with `target` = own, result in `hit_results.taken`: `pen`, `partial` (a `chip` / `ricochet` only gets the bounce ting of `DuelAudio`) |
| `engine_hit` / `on_fire` | **stand-ins** (the sim has no module damage or fire): own hp fraction falls **below** 50 % / 20 % between two samples (once per crossing; a hit through both gives `on_fire`); not when the hit kills |
| `bailout` | `tank_destroyed` with `tank` = own (the only line a dead tank says) |
| `kill` | `tank_destroyed` with `by` = own (no `by_unit`) and a victim of another team; `unit_destroyed` with `killer_tank` = own, `structure` false, `team` other than own (wave vehicles) |
| `spotted` | state: an enemy tank id in `SightView.seen` that was not there the previous step (one callout however many are new; the first sample is the baseline) |
| `move_out` | state: the first sample of a match (alive), and a respawn (own tank alive again after a dead sample) |
| `halt` | state: `throttle` fell from >= `drive.forward_throttle` to <= `drive.halt_throttle` while `abs(speed)` >= `drive.halt_min_speed_mps` |
| `reverse` | state: `throttle` fell to <= `drive.reverse_throttle` from above it |
| `target`, `reloading` | **not mapped** (no cheap, honest signal; the gunner's "on target" and the loader's start of reload would duplicate `fire` / `loaded`). The callouts exist in the data and in the banks |

Friendly fire, allies' shots, other tanks' hits and kills are silent. Splash hits count like direct ones.

## Rules of the cap (`CrewVoiceLogic.decide`)

1. Unknown callout -> `unknown`; set off -> `off`; own tank dead and the callout has no `plays_when_dead` -> `dead`.
2. `cooldown_s`: the same callout again no sooner than `cooldown_s` after its last start (equal = allowed) -> `cooldown`.
3. Concurrency: if `max_concurrent` lines already play, the new one may **interrupt the lowest** playing line when its priority is at least
   `interrupt_min_priority_delta` above it (the lower line is stopped); otherwise `busy`.
4. Gap: a line starts no sooner than `min_gap_s` after the last start unless its priority is at least the delta above that last line's
   (a bailout right after a hit is heard) -> `gap`.
5. `chance` is rolled **last** with the view RNG (not at all for chance 1, never for a refused callout), so a held-back line does not move the RNG.
6. A line that plays starts its cooldown and the gap; a failed chance roll does not.

A callout for which the chosen bank has **no clip** is silent (no fallback to another language) and costs no cooldown. The "dead" mute
covers the own tank only; there is no spectator mode. Time = `tick * dt` (sim time, no clock); a clip's slot is freed when its player ends
(or by its length). Switching the set cuts the playing line and clears cooldowns and the gap (so sets can be compared at once).

## Banks, discovery, language

A **bank** = one folder = one language of one set: clips (48 kHz Ogg Vorbis; PCM WAV also works) and `manifest.json`
`{"bank_id", "language", "label", "callouts": {callout: [file, ...]}, "clips": {file: {source, text, note}}, "notes"}`, files flat and relative
to the folder. Only the `callouts` lists matter to the game: unknown callouts, names with `/` or `..` and missing files are dropped; a
bank without any existing clip does not exist. Own banks: `res://assets/audio/voice/ours_ic_de|ours_ic_en|ours_radio_de|ours_radio_en/`
(`ResourceLoader` when imported, else bytes from the file). Local banks: `<local dir>/<bank_id>/` read **from the absolute path** (file bytes ->
`AudioStreamOggVorbis.load_from_buffer` / an `AudioStreamWAV`, recognised by content, never by `res://` import).

- `CrewVoiceBanks.discover(cfg)` lists `off` and every set with >= 1 readable bank, in the order of `voice_sets`; the Settings option and the
  duel use the same function. No local dir (another machine, CI) or no bank: those sets are not listed; nothing fails.
- Language: the first of `language_by_nation[nation]` that the set has; else **any language the set has** (the first bank's), so every set
  can be compared on every tank (a German tank on the English-only parts of a set talks English). The nation is read from the tank's data at every line.
- Take: a random clip of the callout from the view RNG (`view_seed`), never the one just played when there is another.
- Selection order: `--crew-voice=<id>` (one run, not saved) > `audio/crew_voice` of `user://settings.cfg` > `default_set`; an id that is not
  listed falls back to `default_set`, then to `off`.

## Local-only rule

Reference sets (`ref_*`: Red Orchestra 2, War Thunder) are copyrighted game audio of games David owns. They live **only** outside the repo
(`/data/art/cache/reference/crew_voices_game/`, env `PL_LOCAL_AUDIO_DIR`), are loaded at runtime from absolute paths and are never committed,
imported, credited or used by tests. `tools/check_local_only.sh` (called first by `tools/validate_data.sh`) fails if git tracks
a `ref_*` folder under `assets/audio/voice/`, a path component equal to a `where: "local"` bank id or `crew_voices_game`, or (when the local
dir exists) a file of >= 512 bytes whose sha256 equals a file of the local dir. Wording of the rule: [AGENTS.md](../../AGENTS.md),
[ASSETS](../process/ASSETS.md#local-only-reference-audio).

## Settings, bus, debug

- Esc -> Settings -> Sound: "Crew voices: <label>" (only when a set besides Off is on the machine); applies live ([signal
  `PauseMenu.crew_voice_changed`], `CrewVoice.set_voice_set`), saved as `audio/crew_voice` in `user://settings.cfg`.
- Bus **Voice** (`audio.json` `mix.buses`, label "Crew voices", default 0 dB) under Master like the others, so its slider, "Reset levels" and the
  limiter work as in [ADR 0059](../decisions/0059-opt-in-audio-profiles.md#amendment-2026-12-06-audio-levels); the slider preview
  (`preview_cue_by_bus.voice` = `voice`, `AudioMix.PREVIEW_VOICE`) plays a short line of the chosen set (`CrewVoice.preview`).
- Log: one line per played line `[crew_voice] play <callout> set=<id> bank=<bank> file=<path>`; `[crew_voice] set=<id>` on a (re)selection;
  `duel: Crew voice set: <id> (requested '<r>', on this machine: ...)` at start; `[crew_voice] preview ...`. With `--crew-voice-verbose` also
  `[crew_voice] hold <callout> (<reason>) set=<id>` for lines the cap, a cooldown or a chance roll held back. Tests read
  `CrewVoice.history` / `lines_played()` / `logic().suppressed`.

## As built: differences and open points

- `engine_hit` / `on_fire` come from hp thresholds because the sim has no engine or fire state (a design decision for later: real module damage).
- `target` and `reloading` are not mapped. `kill` includes wave vehicles in match mode (cooldown 5 s keeps it from becoming constant).
- Bank manifests of `res://` banks are read with `FileAccess` (fine in the editor and in dev runs); an exported build would need the
  `manifest.json` files in its export filter.
- The numbers are first guesses; no agent has heard them. Volumes per set are all 0 dB until David listens (the reference sets are probably louder or quieter than ours).

## Tests

`tests/unit/test_crew_voice_logic.gd` (mapping per event, state diffs, cooldown / cap / gap / interrupt edges, dead tank, chance + RNG),
`test_crew_voice_banks.gd` (discovery with and without a local dir, env override, manifest hygiene, resolve / language / take choice,
Ogg and WAV loading, data validation incl. 30 broken variants, the Voice bus), `test_crew_voice.gd` (the node on a real match: language by nation,
fallback, cap, off, dead, interrupt, bus, determinism; the menu option; saved choice; `--crew-voice`; the duel wiring),
`test_crew_voice_local_only.gd` (the guard on path lists and content copies). Fixtures: a 0.15 s tone of our own
(`tests/fixtures/crew_voice/tone.ogg.bin`, ffmpeg sine) copied into temp dirs; never real reference audio.

# Controls, camera, HUD

- Status: ready (Phase 1)
- Decisions: [ADR 0004](../decisions/0004-elevated-follow-camera.md), [0005](../decisions/0005-tank-controls-mouse-turret.md)

## Controls (default, rebindable later)

| Input | Action |
|---|---|
| W / S | throttle forward / reverse |
| A / D | turn hull left / right |
| Mouse | turret aims at the ground point under the cursor |
| LMB | fire |
| RMB (hold) | precision aim: camera look-ahead further toward the cursor, slight zoom |
| Mouse wheel | zoom within a small range |
| 1-4 | use inventory item (Phase 2+) |
| B | shop (at the HQ, Phase 2) |
| Tab | scoreboard (Phase 2) |
| Esc | pause menu (vs AI only) |
| F1 | toggle control scheme (Phase 1 test only) |
| F2 | toggle camera (Phase 1 test only) |

- The aim point is the cursor ray hit on the ground plane (y = 0), clamped to gun range for the reticle.
- **Scheme B (test)**: screen-relative WASD: the hull turns toward the pressed direction (8 directions) and drives
  there; S alone reverses along the current heading. Kept only if David prefers it.

## Camera

Fairness first ([ADR 0016](../decisions/0016-fair-view-vision-range.md)): what you can see of enemies is the sim's
sight range, never the screen size.

- Elevated follow, pitch ~55 deg, fixed north-up. The camera **fits one world rectangle** around its target on every
  aspect ratio, resolution and zoom (fit, not fill). Extra screen area, such as the ultrawide sides, shows terrain
  and allies; enemies outside sight are never drawn. **Default zoom**: a 16:9 screen with full look-ahead sees out
  to the sight range (~100 m) toward the cursor, with tanks readable (~80-120 px long at 1440p).
- **Wide zoom**: the wheel zooms smoothly from close (tanks ~150 px) out to a rectangle of at least 200 m across.
  Far out, tanks keep a minimum on-screen size with team-coloured markers, and tracers and hit markers stay
  visible. Look-ahead shrinks as you zoom out.
- Sight: a soft edge or dimming at the sight range around the own tank, so "out of sight" is visible.
- Off-screen: enemies in sight but outside the screen get an edge arrow; hits from an unseen shooter show a
  direction indicator.
- Look-ahead: camera target = tank + `lookahead * (cursor - tank)` clamped (e.g. 0.25 of the way, max 25 m); RMB raises it.
- Smoothing: critically damped follow, no lag that makes aiming feel late.
- Zoom never changes sight; the zoom limits are the same for everyone (world rectangle sizes in data). No free camera in play (a debug free camera is fine).
- Ultrawide (3440x1440, David's screen) and 16:9 / 16:10 must all see the same rectangle; no horizontal-FOV clamp.
- **Third person (test only)**: behind the turret, ~8 m back, 3 m up; mouse yaw turns the turret. Compare once.

## HUD (Phase 1)

- Bottom centre: HP bar, reload ring around the cursor (fills while loading), ammo type.
- Armour outline on the own tank ([tank_combat](tank_combat.md#feedback-game)).
- Enemy HP bars over enemy tanks; hit markers; small kill feed.
- Range indicator in the reticle (in range / out of range colour).
- Pause menu: restart duel, bot difficulty, control scheme, camera, quit.

## Duel scene (Phase 1)

`game/duel/duel.tscn`: arena from `data/maps/duel_arena.json`, player tank and one bot (choose tanks and bot level
in a small start panel), restart key R. Launch: `tools/play.sh res://game/duel/duel.tscn`.

## As built

### Target-practice duel (roadmap 1.5)

Launch: `tools/play.sh res://game/duel/duel.tscn` (it is also the project's main scene now). A start panel picks your
tank, the enemy tank, the start (`headon` / `flank`) and the opponent: still target | bot easy | bot normal (default,
`duel.json default_opponent`) | bot hard (see "Bot opponent" below).

**Files.** `game/duel/duel.tscn` + `duel.gd` (scene driver); `game/input/` (`scheme_b.gd`, `seat_controller.gd`,
`idle_controller.gd`, `player_controller.gd`, `bot_controller.gd`, `opponent.gd`); `game/view/` (`camera_math.gd`, `camera_rig.gd`, `world_view.gd`,
`tank_view.gd`, `fx_view.gd`, `view_util.gd`); `game/ui/` (`hud.gd`, `armour_outline.gd`, `start_panel.gd`,
`pause_menu.gd`, `ui_theme.gd`); `game/audio/` (`duel_audio.gd`, `audio_math.gd`); numbers in `data/view/*.json`
([schema](../../data/README.md#viewjson)); tests `tests/unit/test_input_scheme_b.gd`, `test_camera_math.gd`,
`test_audio_math.gd`, `test_duel_game.gd`, `tests/sim/test_reverse_override.gd`.

**Scene.** `Duel` (Node3D, `duel.gd`) with `WorldEnvironment` and `Sun` from the .tscn; everything else is built in code:
`CameraRig` (+ `Camera3D`), a `CanvasLayer` with `Hud`, `StartPanel`, `PauseMenu`, and per match a `World` node
holding `WorldView` (ground grid, boundary bars, obstacles extruded from the sim polygons: `low` 1 m, `high` 6 m,
heights in `world.json`), one `TankView` per tank, `FxView`, `DuelAudio` and the `ArmourOutline`. A new match frees the
`World` node.

**Fixed step.** `_process(delta)` adds the real delta to an accumulator and calls `Match.step` while it holds a tick
(`rules/sim.json tick_hz`), at most `duel.max_steps_per_frame` (5) per frame (the rest is dropped). Rendering
interpolates `prev_pos/prev_heading/prev_turret_yaw` -> current with `alpha = accumulator * tick_hz` (`lerp_angle`).
Shell tracers are the game's own nodes keyed by shell id: a shell that ended this tick is drawn flying on to its event
`point` for its last tick, so it visibly arrives.

**Bot hook.** `SeatController.command_for(match: Match, tank_id: int) -> TankCommand` (null = no command). The duel
holds `controllers: Dictionary[int, SeatController]`; once per tick, in tank-id order, before `Match.step`, it asks each
and passes the non-null answers. Seat 0 = `PlayerController`; seat 1 from `Duel._make_controllers()` via
`Opponent.make_controller` (`game/input/opponent.gd`, the one list of choices `still|easy|normal|hard` shared by start
panel, pause menu and duel): `IdleController` (returns null: stands still, never fires) or `BotController`.

**Bot opponent (roadmap 1.5 finish).** `BotController` (`game/input/bot_controller.gd`) wraps
`DuelBot.new(db, match, seat, level)` and returns `bot.command_for_tick(match)`; `bot.errors` -> one `push_warning`.
The bot seeds its own RNG from `match.seed_value` + seat, so the match seed in the pause menu reproduces a duel. Every
new match (start, R, pause-menu Restart, opponent change) creates a fresh controller. Pause menu: "Opponent: ..."
selector (restarts the duel). CLI for agents: `--opponent=still|easy|normal|hard`, `--botdebug`.
**Debug overlay** (F3, `toggle_bot_debug`, off by default): a HUD line top-left `bot <level> | <last_behaviour> | fire
block: <fire_block> | target: <id>` (or "bot: none (still target)", red errors line if any) and an orange marker
"bot aim" at the bot's `aim_point` on the ground; sizes / colours in `hud.json bot_debug`. Tests in
`tests/unit/test_duel_game.gd` (opponent -> controller type, restart / opponent change recreate the bot, overlay
toggle, BotController deterministic, bad level does not crash).

**Input map** (`project.godot`): `move_forward/back/left/right` (W S A D), `fire` (LMB), `aim_precise` (RMB hold),
`zoom_in/out` (wheel), `toggle_scheme` (F1), `toggle_camera` (F2), `restart` (R), `pause` (Esc). Window 1920x1080,
resizable, stretch `canvas_items` + `expand` (the UI scales; a wider window shows more canvas, not a bigger HUD).

**Aim.** Follow camera: the cursor ray hit on y = 0 (`CameraMath.ground_hit`), computed after the camera moved each
frame, is the command's `aim_point` for the next ticks. The reticle is drawn at that point clamped to the gun's
`max_range_m` (from the `GunDef`), range text "N m" and colour in / out of range; the raw cursor keeps the reload ring (and a
dot when the reticle is clamped away from it). LMB: held fires when loaded; a click shorter than a tick still fires
once (latch). Third person: `aim_point = tank pos + dir(yaw) * aim_distance_m`, the mouse is captured; no range text
there.

**OS cursor** (`CursorMode`, `hud.json` `cursor`; B017). In the fight the system cursor stays **visible and unconfined**
(`MOUSE_MODE_VISIBLE`), its image replaced by a small dot (`dot_px`, `outline_px`, colours; hotspot centred) that sits in
the reticle's centre; the HUD then skips its own cursor dot. Why: the old `MOUSE_MODE_CONFINED_HIDDEN` (hidden + pointer
grab) left the turret dead when David played remotely - remote input is absolute pointer motion, and a hidden / confined
pointer under Xwayland gets no usable motion (Steam Remote Play also switches to relative mouse mode when the cursor
hides); hotf never hides the cursor and works over the same remote setups. `cursor.mode = "confined_hidden"` restores
the old behaviour without code (the HUD draws the dot again); an unknown value falls back to `custom_visible`. Menus
show the system arrow. The third-person test camera (F2) still captures the mouse (relative motion yaws the view) - not
checked remotely yet. `--mouse-debug` (user arg: `tools/play.sh -- --mouse-debug`) prints mouse position, mouse mode,
aim point and turret yaw once a second to the log.

**Scheme B** (`SchemeB.map`, pure, tested): keys give one of 8 screen directions (screen up = north = heading 0, S alone
= reverse). `err` = signed shortest angle from the hull heading to the wanted heading. `steer = sign(err) *
min(|err| / full_steer_deg, 1)`, 0 inside `deadband_deg`; `throttle` 1 up to `slow_start_deg`, falling linearly to
`min_throttle` (0) at `stop_deg` (big angles pivot on the spot, it never drives backwards toward a key behind it). S alone
= throttle -1, steer 0 (along the current heading). **Reverse steering:** the sim flips steer while `speed < 0` when
`reverse_steer_inverted` is set; scheme B flips it back in that case so the hull still turns toward the key (also tested
against the real sim for both settings). Scheme A is plain W/S throttle, A/D steer; with reverse inversion on, reversing
steers like a car.

**Camera** (`CameraRig` + `CameraMath`, `camera.json`): follow = `focus = tank + offset`. `offset` = look-ahead from the
cursor's **screen** position: the offset from the screen centre normalised to -1..1 per axis times `lookahead_x_m` (14) /
`lookahead_z_m` (9) (RMB blends to `precise_lookahead_*` 24 / 15 m and zoom x1.12 over `precise_blend_time_s`). It
deliberately does not use the ground point under the cursor, which moves with the camera and made a feedback loop
(cursor near a corner pushed the tank off the screen). The target offset is then limited by `CameraMath.limit_offset` so the
own tank stays at least `safe_margin` (0.12 of the half screen) inside the screen for any cursor, zoom and aspect (exact pinhole
projection `CameraMath.ground_ndc`, bisection on the offset scale; tested), and smoothed with a critically damped spring
(`offset_smooth_time_s` 0.14, the limit applied again after smoothing); the tank itself is not smoothed (the interpolated
hull is already smooth), so following a fast tank has no lag. Camera = focus + `distance_m` (44) back along the pitch (55 deg),
north-up, divided by the wheel zoom (0.8-1.3, smoothed). A 6 m hull is ~190 px long at 1080p. **Ultrawide clamp:**
vertical fov 40 deg (`KEEP_HEIGHT`) unless the horizontal fov at the window's aspect would exceed `max_h_fov_deg` (67): then
`KEEP_WIDTH` with that horizontal fov, so 3440x1440 sees no more width than a ~1.85:1 window (and a bit less height)
(`CameraMath.fit`, tested). Third person (F2): camera `back_m` 11 behind the hull centre / `up_m` 3.6 up, looking
`look_at_m` ahead along the mouse yaw; the yaw is the turret aim; the own tank's body fills a lot of the lower screen (tune in
data). Screen shake: trauma added per own shot / hit taken / own death, offset = `max_offset_m * trauma^2` (view RNG), decays
per second.

**Tank view.** Tracks, hull body, nose strip, turret box and barrel from the `TankDef` (sizes, pivot offset, muzzle
height; barrel radius from the gun's calibre), colours by the tank's side, a flat team plate under it (blue = yours, red =
enemy). Dead tank: dark colours, burning smoke emitter; the model disappears on `wreck_expired`.

**Effects** (`FxView`, `effects.json`): muzzle flash + smoke puff and a tracer per `shot_fired`; hit flash + particle
burst per `shell_hit` by result; dust (range / bounds) or wall sparks (obstacle / low_cover) per `shell_expired`;
explosion + wreck smoke and fire on `tank_destroyed`. **Ricochet bounce** is cosmetic: the event carries no normal, so the
view reflects the shell's launch direction (remembered from `shot_fired`) about the hit face's outward normal taken from the
target's current hull / turret orientation and the event's `face` (side: the side the shell came at), turns it by
+-`turn_jitter_deg` from the view RNG, and flies a white streak off for `bounce.duration_s`.

**HUD** (`Hud`, one custom-drawn Control, `hud.json`): bottom-centre HP bar with ammo ("AP"); reticle + range text; reload ring
around the cursor (fills `1 - reload_left_s / reload_s`, ready colour when full); enemy name + HP bar over living enemies
(unprojected; faded to `fade_min_alpha` when the cursor or reticle is within `fade_near_px`, full at `fade_far_px`, so it never
hides the reticle at close range); hit markers at the impact point ("PEN" orange, "PARTIAL" yellow, "CHIP" grey, "RICOCHET" white, with
`-damage`), drawn with a thick dark outline, rising and fading; markers of hits within `stack_radius_m` of a live marker
stack upward by `stack_step_px` instead of overprinting; kill feed top right ("<killer name> destroyed <victim name>"); bottom-left indicator line (scheme,
camera, reverse steering) and a toast when F1 / F2 change it; end banner ("TARGET DESTROYED" / "YOU WERE DESTROYED", R restarts; not drawn while the pause menu or start panel is open;
`Hud.menu_open`). The indicator line reads "Controls A | follow camera | reverse steering normal | Esc menu ...".

**Armour outline** (`ArmourOutline`): eight strips (hull and turret x front / left / right / rear) on the own tank at roof
height, so the hull does not hide them from the camera, refreshed at `update_hz` (10) from
`Armour.expected_per_face(enemy.def.gun, enemy.pivot(), own, rules.armour)` for every living enemy. Colour = result:
ricochet and chip green, partial yellow, pen red (`hud.json outline.colors`). Rule: a strip is coloured only if its face points
toward an enemy (`visible`; for the side the one nearest the enemy, picked by the sign of the dot with the box's right axis);
the others (rear when the enemy is in front, the far side) are neutral grey (`hidden_color`); with several enemies the worst
result wins. No living enemy: all neutral; own tank dead: hidden. The colours change as the hull is angled (tested).

**Audio** (`DuelAudio`, `audio.json`): `AudioStreamPlayer3D`s with the listener (`AudioListener3D`) on the own tank, so
distance falloff is from the player's tank, not the high camera. `shot_fired` -> `fire_<n>` cue by the nearest key of
`fire_by_caliber_mm` to the gun's `caliber_mm` (75 -> `fire_75` for kwk40 and m3, 88 -> `fire_88`); `shell_hit` -> the result's cue;
`shell_expired` reason `obstacle` / `low_cover` -> `wall`, `range` / `bounds` -> `ground`; `tank_destroyed` -> `tank_destroyed`;
`reload_done` when the own `reload_left_s` crosses to 0 (view-side check each step). Takes picked with a view RNG. Idle and
drive loops per tank run all the time: equal-power crossfade by speed (`drive_full_speed_frac`), drive pitch
`pitch_min..pitch_max` by speed, enemies `enemy_offset_db` quieter. Gains from `audio.json` (= assets/audio/README).

**Pause menu** (Esc, the sim stops stepping): Resume, Restart, control scheme A/B, camera follow / third person, "Reverse steering
inverted (restarts the duel)" (sets `MatchSetup.reverse_steer_inverted_override` to 1 / 0 and restarts at once; it shows the
data value until touched), bot difficulty (disabled: "coming with the bot"), Back to start panel, Quit, and the match seed in small text at the bottom. Scheme, camera and reverse
settings persist over restarts (R, menu, start panel). Every match start (`Duel._start_match`) re-enables the player
controller, hides the menus and resets the HUD banner and the mouse mode (a pause switches the controller off; tested for
Restart, the reverse toggle, back to panel + Start, Esc-Esc and R after a pause). Buttons and option buttons have framed fills
(`UiTheme`, `hud.json menu`). The tank lists are ordered allies then germany, each by id, labelled "<name> [<id>]".

**Match seed.** Printed to the log at every start (`duel: match seed N (...)`) and shown in the pause menu; `--seed=N` repeats a match.

**Frame rate.** Nothing caps the frame rate: no `max_fps` and no physics-tick dependence in `project.godot` (the sim is stepped from
`_process` by its own accumulator); V-Sync is the engine default (enabled, follows the display refresh, so 120 Hz on the
3440x1440 virtual monitor). `duel.json max_fps` (0 = uncapped, now 0) sets `Engine.max_fps` if you ever want a cap.

**MatchSetup override.** `reverse_steer_inverted_override` (-1 data / 0 / 1), see [architecture](architecture.md#sim-core-roadmap-11-13).

**Command line** (after `--`, for screenshots and playtests): `--autostart` (skip the start panel), `--player=<tank>`,
`--target=<tank>`, `--start=<scenario>`, `--seed=N`, `--scheme=a|b`, `--camera=follow|third`, `--demo` (drive toward the
target until `demo_gap_m`, aim at it, fire continuously), `--ff=N` (step N ticks before the first frame), `--pause`.
`tools/shot.sh <scene> <frames> <out.png> -- <those args>` forwards them. Without `--seed` the match seed comes from the clock
(view side; the seed is not logged anywhere yet).

**Deliberate view-side display logic** (derived from sim data, never a rule): the reticle range colour and the "N m" text
compare the aim distance with the `GunDef.max_range_m`; the end banner ("TARGET DESTROYED" / "YOU WERE DESTROYED") comes from
`tank_destroyed` events and the alive state (a sim `match_ended` event comes with Phase 2 and replaces it); the armour outline,
reload ring and HP bars read sim state. **Data rule:** every number that shapes feel or look (particle spread, gravity, flash sizes,
tank proportions, marker offsets, fades, theme colours) is in `data/view/*.json`; only pure UI layout constants stay in code
(e.g. text baseline offsets, banner and toast screen fractions, the cursor-dot minimum distance, sphere mesh segment counts,
the tracer's minimum length).

**Ricochet in play.** Needs a hit angle past `rules/armour.json ricochet_deg` (70 deg between the shell's path and the
plate normal, slope included) with pen < 3x the plate: against a hull front it takes a hull turned away from the shooter, and
the line must still enter the front face near its corner. Measured with the sim query at 40 m: M4 glacis (56 deg slope) at
~50-55 deg yaw, Pz IV and Tiger hull fronts at ~65-70 deg yaw; turret side corners clipped at a glancing line (~86 deg) bounce
at any hull yaw. `tests/unit/test_duel_game.gd` drives a real shot into a ricochet (M4 turned 60 deg at 40 m) through the
duel scene and checks the RICOCHET marker and the bounced streak.

**Known limits.** The idle target does not turn its turret (only a command sets the aim). The outline needs a living enemy to
colour. Agent runs are silent (Dummy audio), so the audio mix is untested by ear.

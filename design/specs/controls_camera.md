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
| RMB (hold) | precision aim: camera look-ahead further toward the cursor (no zoom change) |
| Mouse wheel | zoom between a close and a far world rectangle (same limits for everyone) |
| Q / E | role ability / tank ability (`TankCommand.ability`, target = the cursor's ground point; keys in `controls.json`) |
| C | open / close the crew menu (a pick waits; ADR 0048); with it open: 1-3 (or a click) pick its entry, C or Esc closes it |
| 1-6 | use inventory item (Phase 2+; stat items are passive and refuse use); while the crew menu is open 1-3 pick skills instead |
| B | shop drawer (anywhere; buys at the HQ, view only away from it; see [Shop drawer input](#shop-drawer-input-shop-redesign-2026-12-06)) |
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
- **Wide zoom**: the wheel zooms smoothly from close (tanks ~265 px at 1440p) out to a rectangle of at least 200 m across.
  Far out, tanks keep a minimum on-screen size with team-coloured markers, and tracers and hit markers stay
  visible. Look-ahead shrinks as you zoom out.
- Sight: a subtle ring on the ground at the sight range around the own tank, so "out of sight" is visible.
- Off-screen: every enemy in sight that is **on screen** is drawn; enemies in sight whose screen position is outside the
  viewport get an edge arrow only ([ADR 0016](../decisions/0016-fair-view-vision-range.md), 2026-11-30 amendment, B066);
  hits from a shooter you do not see show a direction indicator.
- Look-ahead: camera target = tank + `lookahead * (cursor - tank)` clamped (e.g. 0.25 of the way, max 25 m); RMB raises it.
- Smoothing: critically damped follow, no lag that makes aiming feel late.
- Zoom never changes sight; the zoom limits are the same for everyone (world rectangle sizes in data). No free camera in play (a debug free camera is fine).
- Ultrawide (3440x1440, David's screen) and 16:9 / 16:10 must all see the same rectangle; no horizontal-FOV clamp (built, see As built).
- **Third person (test only)**: behind the turret, ~8 m back, 3 m up; mouse yaw turns the turret. Compare once.

## HUD (Phase 1; superseded by [ADR 0044 as built](#adr-0044-hud-themes-and-the-regrouped-layout-2026-12-01))

- Bottom centre: HP bar, reload ring around the cursor (fills while loading), ammo type.
- Armour outline on the own tank ([tank_combat](tank_combat.md#feedback-game)).
- Enemy HP bars over enemy tanks; hit markers; small kill feed.
- Range indicator in the reticle (in range / out of range colour).
- Pause menu: restart duel, bot difficulty, control scheme, camera, quit.

## Duel scene (Phase 1)

`game/duel/duel.tscn`: arena from `data/maps/duel_arena.json`, player tank and one bot (choose tanks and bot level
in a small start panel), restart key R. Launch: `tools/play.sh res://game/duel/duel.tscn`.

## As built

- **Modular garage entry (task `garage-entry`, 2026-12-14).** The start panel has a small "Modular garage" button beside Start
  (`StartPanel.open_garage`, signal `garage_requested`; frees the mouse, then changes to `game/garage_entry/playground_from_menu.tscn`).
  That scene is the modular garage playground plus a "◀ Main menu" button (top left, below the faction buttons) and Esc = back
  to the start panel (`back_to_menu()`: the project's main scene, duel.tscn without arguments); Esc in the save-name field still only
  leaves the field. The standalone `game/garage/playground.tscn` keeps Esc = quit. Tests: `test_garage_entry`.

- **Start fixes (2026-12-01).** The start panel greys every Teams size a map cannot seat (more seats per team than the map's
  `duel.json` `match_start` start has places for that team; `StartPanel.max_per_team`) and falls back to the largest that fits, with a
  note under the row ("front_01: match not ready yet for bigger teams (1 HQ start place per team)"); the size you picked comes back on
  a map that fits it. Mode Match is offered whenever some map hosts a match: choosing it on a map that cannot host it or the wanted
  Teams size (the default duel_arena) moves the Map to the first that can (lanes_01 for 5v5), so the no-argument Steam start reaches a
  5v5 with Mode -> Match -> Start. Any `_show_error` (data, command line, match setup) is now
  shown as red text on its own canvas layer over the start panel and HUD, not only in the log, and cleared by the next good start.
  Allied bots get `world.json` `tank.ally_marker_color` (light cyan) on their ground plate instead of the enemy red (B179).
  `FxView._remove_unit_fx` no longer errors on a wreck-smoke holder that already freed itself (log spam in David's 5v5).

### Skirmish (ADR 0043)

- **Start panel**: Mode `Skirmish` beside Duel and Match (`duel.json` `skirmish`; offered on a map whose `hq` start has places for both teams). Choosing it
  moves the Map to `skirmish_01` and shows **Teams** (1v1 / 2v2 / 3v3 / 5v5; each mode starts with its own default: 2v2 for Skirmish, `default_teams` for Match) and
  **Tier** (0 / 1 / 2, default 2 = the tier of the default player tank pz4g; the tier of the bots' tanks). The Start option is fixed to the map's `hq`
  start, the player's tank list is the whole sandbox list, the opponent tank pick is not used (bots take role-mixed stock tanks of the Tier; the Opponent
  option is their level, `still` = idle tanks, `none` = the free-roam duel). The player's loadout and crew are the sandbox's; his allies get his crew, the
  other team the opponent seat's. The option row (Map, Mode, Teams, Start, Tier, Range, Opponent) is a wrapping flow: each label stays with its
  option and a row breaks when the panel is too narrow (Skirmish shows seven options; a single row was wider than a 1920 px window), checked at 1920 x 1080 and 1280 x 720.
- **Command line**: `--mode=skirmish [--teams=1v1|2v2|3v3|5v5] [--tier=0..5] [--map=ID] [--start=NAME] [--opponent=...]` (the Mode picks `skirmish_01`
  and 2v2 unless `--map=` / `--teams=` name others).
- **HUD**: the kill score (own team first) and "KILLS TO 9 · 2:15" in the themed top strip (`TopStrip`, ADR 0044); the respawn countdown as the message slot status line; the usual end banner YOU WIN / YOU LOSE / draw on `match_ended`
  (reason `kill_score`), R restarts. No gold counter, item bar, shop, clock, wave line or HQ bars (nothing to show: no economy, waves or structures).
  Tests `tests/unit/test_skirmish_view.gd`.

### Waves option and the match defaults (ADR 0045)

- **Waves** (Mode Match only; `MatchSetup.waves`): **Off (no waves)** / **Light (a few vehicles)** / **Normal** (`duel.json` `waves` `{id, label}`, `default_waves` `light`; the ids are the
  profiles of `rules/match.json`, [progression](progression.md#the-match-at-the-game-scale-adr-0045-task-short-range-match-step-2)); `--waves=off|light|normal` wins as the start entry ([`Duel._waves`](../../game/duel/duel.gd), `StartPanel.selected_waves()`).
  The top strip shows "No more waves" with Off (no countdown). A restart keeps it.
- **Match defaults**: Teams **3v3** (`duel.json` `default_teams`), Map **lanes_02** (first in `duel.json` `maps`, [ADR 0029](../decisions/0029-maps-by-team-size.md) amendment 2026-12-03; lanes_01 stays selectable), Waves **light**, Range **short** (every mode).
  The Range option is shown in every mode, Match included. `ai/match.json` and the other match-only distances are written at the short scale and are **not** scaled by the preset, so a medium / long match is for comparison only, not for tuning.

### Engagement range: the Range option and the default zoom that follows the sight (ADR 0043)

- **Range option**: the start panel's **Range** (Short 50 m / Medium 70 m / Long 100 m; `rules/ranges.json`) in every mode (Duel, Skirmish and Match; ADR 0045);
  `--range=short|medium|long` wins over the mode's default and is the start entry of every mode. Every mode starts with **Short** (`ranges.json` `defaults`): **the data is written at the
  short scale** (sight 50 m, gun ranges 35-50 m), `short` = both multipliers 1.0, nothing scaled; `medium` (x1.4 / x1.4) and `long` (x2.0 / x2.0) multiply gun ranges, sights, the bots' distances
  and the arc gravity over it and are kept for comparison only (what scales: [tank_combat.md](tank_combat.md#engagement-range-presets-adr-0043-0045-rulesrangesjson-simcorerange_presetsgd)).
  A pick is kept per mode while the panel is open. `Duel._range` goes into `MatchSetup.range_preset`; a restart (R, the pause menu's Apply)
  keeps it. Sight ring, fog (`FogView`), minimap and sight view read `vision_m` / the sim's sight, so they follow the preset without code
  (the ring is drawn at `def.vision_m`, the fog from `VisionShape`).
- **Zoom follows the sight** (`camera.json` `follow.default_from_sight`, `CameraMath.rects_from_sight`, `CameraRig.set_sight(sight_m, fit)` called at every match start with the
  own tank's `vision_m` and the preset's `camera_fit`): for **Short and Medium** (`camera_fit`) the three rectangles come from the sight instead of `zoom_rects_m`. Default = the ratio of
  `zoom_rects_m.default` (1.477) and a height of `2 x (sight x fit_frac + margin_m)`: `fit_frac` 1 = the whole sight circle is on a 16:9 screen at the default zoom
  (the screen is tight on the rectangle, so every point of the circle is inside it; at the default Short the sight is 50 m, the follow camera shows ~104 x 70 m), `margin_m` 2 is a little air round it (the sight circle already holds the gun reach: sight 50 / 70 m on Short / Medium, `rules/ranges.json`); far = `far_mult` (1.5) x
  default (wheel-out shows the circle and a good margin more; the whole 180 x 120 m skirmish map fits at Short); close = `zoom_rects_m.close` unless that is more than
  `close_max_frac` (0.5) of the default. **Long keeps the fixed `zoom_rects_m`** (130 x 88 default, 310 x 210 far; the 200 m sight circle does not fit the default zoom:
  look-ahead and the wheel show it). Wheel, look-ahead and map clamp work as before.
- **Hull size** (6 m hull along east-west at the screen centre, 2560 x 1440, default zoom, from the camera math, `tests/unit/test_camera_sight.gd`): Long 94 px (130 x 88 m),
  **Short ~80 px** (153.6 x 104.0 m for the 50 m sight of the game scale, ADR 0045; it was 88 px at 138.9 x 94.0 m with a 45 m reach; B330), Medium 58 px (212.7 x 144.0 m) (`margin_m` 2, sight = gun reach). The goal of ~130 px does not hold with the whole sight circle on screen: it needs `fit_frac` 0.66 on Short
  (a view of ~62 m north-south: the enemies at the far side of the sight circle are then off screen at the default zoom), or a short reach of ~30 m (sight 27 m) with
  `fit_frac` 1. ADR 0043 (everything that can shoot you is on screen) wins; the numbers are data for the play check.

### Target-practice duel (roadmap 1.5)

Launch: `tools/play.sh res://game/duel/duel.tscn` (it is also the project's main scene now). A start panel picks your
tank, the enemy tank, the start (`headon` / `flank`) and the opponent: still target | bot easy | bot normal (default,
`duel.json default_opponent`) | bot hard (see "Bot opponent" below).

**Files.** `game/duel/duel.tscn` + `duel.gd` (scene driver); `game/input/` (`scheme_b.gd`, `seat_controller.gd`,
`idle_controller.gd`, `player_controller.gd`, `bot_controller.gd`, `opponent.gd`); `game/view/` (`camera_math.gd`, `camera_rig.gd`, `world_view.gd`,
`tank_view.gd`, `tank_motion.gd`, `model_outline.gd`, `world_light.gd`, `fx_view.gd`, `view_util.gd`, `sight_view.gd`, `sight_ring.gd`); `game/ui/` (`hud.gd`, `armour_outline.gd`, `start_panel.gd`,
`pause_menu.gd`, `ui_theme.gd`); `game/audio/` (`duel_audio.gd`, `audio_math.gd`); numbers in `data/view/*.json`
([schema](../../data/README.md#viewjson)); tests `tests/unit/test_input_scheme_b.gd`, `test_camera_math.gd`,
`test_audio_math.gd`, `test_tank_motion.gd`, `test_duel_game.gd`, `test_fair_view.gd`, `tests/sim/test_reverse_override.gd`.

**Tank models (2026-11-30).** Tanks listed in `data/view/models.json` draw their glb instead of the greybox
(`TankView`, [art_style: in game](art_style.md#in-game-2026-11-30)); the start panel's default player tank is now `pz4g`
(`duel.json default_player_tank`; every tank stays selectable). Camera, HUD markers, the armour outline and audio only
use the view's `hull_root` / `turret_root` frames and work the same with a model.

**Scene.** `Duel` (Node3D, `duel.gd`) with `WorldEnvironment` and `Sun` from the .tscn; everything else is built in code:
`CameraRig` (+ `Camera3D`), a `CanvasLayer` with `Hud`, `StartPanel`, `PauseMenu`, and per match a `World` node
holding `WorldView` (ground grid, boundary bars, obstacles extruded from the sim polygons: `low` 1 m, `high` 6 m,
heights in `world.json`), one `TankView` per tank, `FxView`, `DuelAudio` and the `ArmourOutline`. A new match frees the
`World` node.

**Fixed step.** `_process(delta)` adds the real delta to an accumulator and calls `Match.step` while it holds a tick
(`rules/sim.json tick_hz`), at most `duel.max_steps_per_frame` (5) per frame and only while the ticks fit `duel.max_sim_ms_per_frame` (10 ms; the first due tick always runs; `StepBudget`); the rest is dropped (an overloaded machine plays in slow motion instead of spiralling). F5 shows the fps readout (`PerfOverlay`: fps, 1 % low of the last 5 s, sim ms per frame; `controls.json fps_key`, `perf.json`). Rendering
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
**Hit-box overlay** (F4, `toggle_hitboxes`, off by default; CLI `--hitboxes`; B067): `game/view/hitbox_overlay.gd`
draws, over every drawn tank (never a hidden enemy), the sim's hull box (green) and turret box (magenta) as
wireframes without depth test, plus yellow crosses at the turret pivot and the muzzle. It builds a scratch `TankState`
at the drawn (interpolated) pose and asks the sim's own `hull_obb()` / `turret_obb()` / `pivot()` / `muzzle()` of
the composed loadout `TankDef`, so it shows exactly what shells hit. Colours and cross size: `hud.json`
`hitbox_overlay`. Tests: `tests/unit/test_hitbox_overlay.gd`. `tools/hitbox_compare.gd` (headless,
`godot --headless --path . --script res://tools/hitbox_compare.gd`) prints the composed boxes of every pz4g / m4_75
configuration and kit next to the glb node extents. Since the view draws the loadout parts (art_style "Loadout parts in
the view"), the crosses sit on the drawn pivot and barrel tip: the drawn `Muzzle` node is within 0.1 mm of
`TankState.muzzle()` at `muzzle_height_m` forward and up (the pz4g model's ring is 6.65 cm off the hull axis, sideways
only); `TankView.muzzle_world()` is that drawn point. Tracers start at the sim point (the same place).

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

**Aim leash** (ADR 0048; `AimLeash` in `game/input/aim_leash.gd`, pure and tested; `controls.json` `aim_leash`): in the follow camera the aim
cursor cannot leave a circle of the own gun's max range x `range_factor` (1.10; the same `own.def.gun.max_range_m` the HUD's range check
uses, so arcing guns, casemates and magazine guns each follow their own gun) around the own tank's pivot, on the ground plane. Zoom does not
change the circle (world space): zoomed out it shrinks on screen. Leash off = exactly the old cursor (visible OS dot, no clamp, `leash off`
test).
- **Method `virtual`** (default): the leash needs the *cursor itself* to stop, so in the fight the mouse is `MOUSE_MODE_CAPTURED` and the duel keeps
  a **virtual cursor** (`AimLeash.pos`, viewport px). `Duel._input` adds `InputEventMouseMotion.relative` (already in viewport units, so 1 physical
  px of the OS cursor = the same px as before under the canvas stretch); the first event after capture is dropped (captured mode reports a bogus
  `relative` equal to the position) and so is any single event longer than `max_event_px` (400; an absolute pointer jump read as relative
  motion). Every frame `Duel._leash_cursor` (twice: before the camera moves, for the look-ahead, and after, for the aim point) projects the cursor
  to the ground, and when it is beyond the circle puts it on the circle `inset_m` (0.3 m) inside and **stores that back**, so a reverse movement
  works from the first pixel (no dead travel), also while the tank or the camera moves. The result feeds the aim point, the camera look-ahead
  and (`Hud.cursor_override`) the reticle, reload ring and shot preview; the HUD draws the dot (`os_cursor_dot` false). Mouse clicks are taken
  in `_input` and handed to the fire / zoom actions, because the captured pointer's own position is frozen and a HUD control under it would
  swallow them.
- **Entering / leaving** (`Duel._apply_mouse_mode`): the cursor starts from the OS pointer (the screen centre at a match start); any menu (Esc,
  the shop drawer B (it keeps the fight playable, see below), the crew menu C, the start panel) sets `MOUSE_MODE_VISIBLE` and warps the OS pointer to the virtual cursor once, so it appears where
  the reticle was; closing the menu captures again from the pointer's position. F2 third person keeps its own capture (no virtual cursor).
- **Method `warp`**: the OS pointer stays visible (the dot image); each frame, when it is beyond the circle, `warp_mouse` puts it on the circle.
  Works the same on the desktop, but over an absolute-pointer stream it fights the client's pointer; the switch is data only.
- **Setting**: Esc menu "Aim leash: the cursor stays within the gun's range", default `aim_leash.enabled_default` (on), stored in
  `user://settings.cfg` section `controls` (`UserSettings.read_bool / write_bool`); `--aim-leash=on|off` for one run. Not active with `--demo` /
  `--aim-at` (scripted screenshot paths) or for bots / headless runs. `--leash-debug` prints the cursor, the aim point and its distance to the
  tank whenever the cursor moves, and each capture / release.
- **Checked on the real desktop** (fullscreen window, XTest relative motion like Steam Remote Play injects; 1948 x 1080 viewport): pushed far
  beyond the circle (radius 110 m) the cursor holds at 109.7 m (= radius - `inset_m`) and does not creep; the first reverse event moves it
  immediately; Esc / B / C free the pointer (OS pointer = reticle position x window scale) and the leash resumes after closing; the `warp`
  method holds the same distance. Not checked: a real Steam Remote Play client (see B017 above: a captured pointer over an absolute stream is
  the unknown; `method: "warp"` is the fallback).

**Scheme B** (`SchemeB.map`, pure, tested): keys give one of 8 screen directions (screen up = north = heading 0, S alone
= reverse). `err` = signed shortest angle from the hull heading to the wanted heading. `steer = sign(err) *
min(|err| / full_steer_deg, 1)`, 0 inside `deadband_deg`; `throttle` 1 up to `slow_start_deg`, falling linearly to
`min_throttle` (0) at `stop_deg` (big angles pivot on the spot, it never drives backwards toward a key behind it). S alone
= throttle -1, steer 0 (along the current heading). **Reverse steering:** the sim flips steer while `speed < 0` when
`reverse_steer_inverted` is set; scheme B flips it back in that case so the hull still turns toward the key (also tested
against the real sim for both settings). Scheme A is plain W/S throttle, A/D steer; with reverse inversion on, reversing
steers like a car.

**Camera** (`CameraRig` + `CameraMath`, `camera.json`; [ADR 0016](../decisions/0016-fair-view-vision-range.md)): follow =
`focus = tank + offset`. **It fits one world rectangle.** `CameraMath.fit_distance(rect, focus_h, pitch, fov, aspect)` is the
smallest camera distance (back along the 55 deg pitch, vertical fov 40 deg, always `KEEP_HEIGHT`) at which all four ground corners
of the east-west x north-south rectangle (centred under the focus) project inside the screen: exact closed form of the pinhole
projection (`ground_ndc`), tested to be tight on one axis for 3440x1440, 2560x1440, 1920x1080 and 1920x1200. A wider screen is
bound by the rectangle's depth (same camera, so the same vertical view, plus terrain at the sides), a narrower one by its width.
There is **no horizontal-fov clamp** (`max_h_fov_deg`, `KEEP_WIDTH` are gone, also for the third-person camera). **Zoom** is a
position 0..1 (`zoom` on the rig, wheel steps of `zoom_step` 0.1, smoothed with `zoom_smooth_time_s`) between three rectangles
(`zoom_rects_m`): close 45 x 30.5 m at 0 (was 85 x 57; David 2026-12-01: "zoom in a little closer to see your model"), default 130 x 88 m at `zoom_default` 0.5, far 310 x 210 m at 1 (log interpolation of both
sides); far is >= 200 m across so the whole 200 m sight circle fits around the tank; a rectangle is about 1.48:1 because the
ground trapezoid then fills a 16:9 screen on both axes. Numbers (6 m hull along east-west, centre of the screen): default 94 px
at 2560x1440 (and 3440x1440), 71 px at 1920x1080, 56 px at 1440x1080 (4:3), 50 px at 1280x1024; close ~265 px at 1440p; far 40 px
at 1440p (the HUD adds team markers there). The same rectangle fits on every screen; RMB no longer zooms (the old slight zoom
conflicted with seeing further), it only blends the look-ahead.
`offset` = look-ahead from the cursor's **screen** position: the offset from the screen centre normalised to -1..1 per axis
times `lookahead_x_m` (20) / `lookahead_z_m` (30) (RMB blends to `precise_lookahead_*` 45 / 45 over `precise_blend_time_s`), all
times `lookahead_scale` at the zoom (keys close 0.5 (was 0.8, David 2026-12-01, so the own tank is not pushed to the edge zoomed right in) / default 1 / far 0.1, so far out the own tank stays near the centre). It
deliberately does not use the ground point under the cursor, which moves with the camera and made a feedback loop. The target
offset is then limited by `CameraMath.limit_offset` so the own tank stays at least `safe_margin` (0.12 of the half screen) inside
the screen for any cursor, zoom and aspect (bisection on the offset scale; tested for the four aspects at five zooms), and
smoothed with a critically damped spring (`offset_smooth_time_s` 0.14, limit applied again after smoothing); the tank itself is
not smoothed, so following a fast tank has no lag. **What you see at the default zoom on a 16:9 screen with the cursor at the
edge** (tested): ~101 m east / west of the own tank, ~106 m north, ~74 m south (the near ground is compressed, the safe margin
would allow ~40 m of offset north and ~64 m south); with RMB 126 m east, 116 north, 89 south. An ultrawide sees ~129 m to the
sides, 4:3 ~97 m east and ~126 m north. Third person (F2): camera `back_m` 11 behind the hull centre / `up_m` 3.6 up, looking
`look_at_m` ahead along the mouse yaw; the yaw is the turret aim; fov 65 (vertical). Screen shake: trauma added per own shot / hit
taken / own death, offset = `max_offset_m * trauma^2` (view RNG), decays per second. The sun's `shadow_max_distance_m` is 420 so
shadows still reach the far side of the screen from the camera distances above.

**What is drawn: sight, then the screen (B066, 2026-11-30).** The shared world rectangle is only a camera-fit guarantee
(`CameraRig.rect_at()`); it decides nothing about what is drawn. (B031 briefly hid enemies in sight outside it and drew edge
arrows there; withdrawn by the [ADR 0016](../decisions/0016-fair-view-vision-range.md) 2026-11-30 amendment because an enemy
visible at the screen edge vanished.) `SightView.tank_shown(t)` is friendly, wreck, or seen; every view (hull / plate /
model outline, HP bar, team marker, muzzle flash / smoke / tracer, hit / death effects, shell dust) follows sight
alone, and the engine draws what is on screen. The HUD adds the screen test: `enemy_bar_ids()` and `tank_markers()` list a
seen enemy only while some part of its hull projects inside the viewport (B073: not its ground point; `Hud.hull_screen_rect`), and `edge_arrows()` gives an alive seen enemy whose
hull is wholly outside it an arrow on the inset screen edge (`edge_arrow.margin_px`), the direction from the screen centre.
A wider screen therefore shows a bit more width at the default zoom; anyone can zoom out to the whole sight circle. Tests:
`tests/unit/test_view_fairness.gd` (on screen beyond the old rectangle: drawn, bar, no arrow; off screen: arrow, no bar; unseen:
neither), `test_fair_view.gd`.

**HULL-DOWN tag (ADR 0018): removed** with hull-down ([ADR 0032](../decisions/0032-readable-damage-curve-no-hull-down.md)); `hud.json hull_down_tag` and `Hud.hull_down_tags()` are gone.

**End banner (B023 / B040).** `Hud.end_banner_text()`: "YOU WIN" / "YOU LOSE"; "TARGET DESTROYED" only when the opponent is a still
target (`Hud.bot == null`, `--opponent=still`). Baseline at `hud.json end_banner.y_frac` (0.12) of the screen height, sizes also in `end_banner`
(40 / 18), so it stays off the wreck at the centre.

**Tank view.** Tracks, hull body, nose strip, turret box and barrel from the `TankDef` (sizes, pivot offset, muzzle
height; barrel radius from the gun's calibre), colours by the tank's side, a flat team plate under it (blue = yours, red =
enemy). Dead tank: dark colours, burning smoke emitter; the model disappears on `wreck_expired`.

**Effects** (`FxView`, `effects.json`): muzzle flash + smoke puff and a tracer per `shot_fired`; hit flash + particle
burst per `shell_hit` by result; dust (range / bounds) or wall sparks (obstacle / low_cover) per `shell_expired`;
explosion + wreck smoke and fire on `tank_destroyed`. **Ricochet bounce** is cosmetic: the event carries no normal, so the
view reflects the shell's launch direction (remembered from `shot_fired`) about the hit face's outward normal taken from the
target's current hull / turret orientation and the event's `face` (side: the side the shell came at), turns it by
+-`turn_jitter_deg` from the view RNG, and flies a white streak off for `bounce.duration_s`.

**Fair view drawing** (ADR 0016; player team = seat 0's team). `SightView` (`game/view/sight_view.gd`) caches the player's personal `Vision.visible_enemies_for`
(the team union, masked while the player is blinded) once per sim tick (the duel refreshes it after each step and at match start) plus the previous tick's answer (`was_seen`: a
shooter that fired or a target that died in that tick still counts for its events); `team_sees_point` asks about shells and
impacts. The game never computes sight itself. Per rendered frame `TankView.apply_visibility` shows a tank when it is friendly,
a wreck (dead; `TankView.expired` keeps an expired wreck hidden) or an enemy in sight: mesh and team plate. The HUD draws enemy name /
HP bars only for living seen enemies (`Hud.enemy_bar_ids`), team markers and edge arrows likewise, and hit markers only when the hit is
shown (`SightView.hit_shown`: target friendly, owner friendly, or the target was seen). **Own blind hits** (`SightView.hit_generic`: our shot
hit an enemy the team does not see) show only a generic marker (`hit_marker.generic_text` "HIT", `generic_color`; no result text, no
damage, hull height whatever the part) and, in `FxView`, only the impact dust - no flash, burst, ricochet streak or explosion at the target. `FxView` (given the `SightView`): an
enemy tracer is drawn while its shooter is seen or the shell itself is in the team's sight; enemy muzzle flash / smoke only
while the shooter is seen; hit effects, ricochet streaks and the explosion only when `hit_shown`; dust and wall sparks of an
enemy shell only where the team sees the point; own shots, hits on a friendly tank and wreck fires are always drawn. The armour
outline uses only the seen enemies (`ArmourOutline.refresh(match, own, seen)`). The F3 bot overlay still shows everything.
**Zoomed-out readability:** `Hud.tank_markers()` draws a team-coloured square (`tank_marker`: blue own / allies, red seen enemies)
on every living tank whose hull projects shorter than `min_px` (40, in 1080p-base units; measured as `px_per_m x hull_length_m`
so it does not flicker when the hull turns), fading in over `fade_px`; tracers keep `tracer.min_px` / `min_len_px` on screen
(`FxView.render(alpha, px_per_m)`); HUD text and hit markers are screen-sized already. **Sight ring** (`SightRing`,
`hud.json sight_ring`): a flat translucent ring on the ground at the own tank's `vision_m`, never thinner than `min_px` on
screen, hidden when the own tank is dead. **Indicators:** `Hud.edge_arrows()` - an arrow on the inset screen edge (`edge_arrow.margin_px`)
pointing at each seen enemy whose screen position is outside the viewport, with its distance (`size_px` 44 triangle, `font_size` 20 text with outline, inset `margin_px` 44 so the whole arrow stays on screen; the label sits inside the screen next to it); a seen enemy's shot flashes its arrow
(`flash_s`; this is the optional off-screen muzzle-flash marker). `Hud.hit_indicators()` - when a `shell_hit` has the own tank as
target and an **enemy** shooter (never an ally: team check) is not seen, a red arc of `arc_deg` at `radius_px` around the own tank towards where the shell came from
(the flight direction remembered from `shot_fired`, reversed, projected through the camera; never the shooter's true position),
fading over `duration_s`. **Turret box offset (B018):** `TankView` places the turret box, and `ArmourOutline` its turret strips, `TankDef.turret_box_offset_m` ahead of the pivot along the turret axis (the barrel stays on the pivot). Tests: `tests/unit/test_fair_view.gd`, `test_camera_math.gd`. **Audio** (`DuelAudio.update(views, sight)`): the idle and drive loops
of an enemy tank the team does not see are muted (`silent_db`, no fade: the loops are set every frame), so an engine never gives a
hidden tank's position or speed away; gunfire, hit and explosion cues stay positional and audible at any distance (gunfire carries;
decided by the orchestrator, not an oversight).

**HUD** (`Hud`, one custom-drawn Control, `hud.json`): bottom-centre HP bar with ammo ("AP"); reticle + range text; reload ring
around the cursor (fills `1 - reload_left_s / reload_s`, ready colour when full); enemy name + HP bar over living enemies
(unprojected; faded to `fade_min_alpha` when the cursor or reticle is within `fade_near_px`, full at `fade_far_px`, so it never
hides the reticle at close range); hit markers at the impact point ("PEN" orange, "PARTIAL" yellow, "CHIP" grey, "RICOCHET" white, with
`-damage`), drawn with a thick dark outline, rising and fading; markers of hits within `stack_radius_m` of a live marker
stack upward by `stack_step_px` instead of overprinting; kill feed top right ("<killer name> destroyed <victim name>"); bottom-left indicator line (scheme,
camera, reverse steering) and a toast when F1 / F2 change it; end banner ("YOU WIN" / "YOU LOSE"; "TARGET DESTROYED" only against a still target, i.e. no bot; R restarts; not drawn while the pause menu or start panel is open;
`Hud.menu_open`; see "End banner" below). The indicator line reads "Controls A | follow camera | reverse steering normal | Esc menu ...".

**Abilities, crew, blinded view, smoke (roadmap 2.5, view side).** All of it only reads sim state / events; sizes, colours, texts:
`hud.json` (`ability_ui`, `blinded_tag`, `blind_overlay`, `crew_menu`), `effects.json` (`smoke_cloud`), `controls.json` (`abilities`, `crew_menu_key`).
- **Input** (`PlayerController`): `press_ability("Q" | "E")` queues the slot, the next command carries `ability` and
  `ability_target = aim_point` (once per press; at most one per tick, a second press waits one tick; the queue holds 2);
  `queue_pick(i)` makes the next command carry `crew_pick = offers[i]` (nothing when no offer / out of range; kept, never times out). `ability_slot_for(event, keys)` /
  `pick_index_for(event, pick_keys)` map fresh key presses (not echoes, physical keys) to a slot / card; the duel calls them from
  `_unhandled_input` while playing (`crew_menu_key` C opens / closes the crew menu; 1-3 pick **only while the menu is open**, otherwise they are the item keys; Esc closes the menu before the shop and the pause menu). A paused /
  disabled controller drops queued presses. Tests: `tests/unit/test_ability_hud.gd`.
- **`AbilityInfo`** (pure, `game/ui/ability_info.gd`): `slot_info` (state `ready | cooldown | active | locked | disabled | unavailable | blocked | none`, all decided by `Abilities.refusal` (`blocked` = prepared / moving / no_ammo / dead, with its `reason`; the icon shows an orange ring and `ability_ui.blocked_texts.<reason>`, never the green ready ring),
  cooldown left / fraction from `Abilities.ready_tick` and `abilities.json` `cooldown_s`, running time left / fraction of the status,
  unlock level), `status_progress`, `status_icons`, `ambush_info`, `shimmer_wanted` (ambush **active**, not arming), `blind_info`, `seconds_text`,
  `refusal_text(reason)` (templates `hud.json ability_ui.texts` with `{s}` seconds of cooldown left at the event tick, `{level}`, `{name}`),
  `crew_info`, `offer_cards` (skill name / member / `line` from `crew.json`), `offer_left_s / _frac`.
- **`AbilityBar`** (child of `Hud`): Q left and E right of the HP bar (circles `icon_px`: glyph from `ability_ui.icons.<id>` drawn by `AbilityIcons`,
  key bubble, short name above; ring = cooldown left (yellow, dark pie over the part still cooling) / running time left (blue); seconds in the
  middle (`10+` whole seconds, below one decimal); "Lv N" while crew level < unlock level; OFF when the match has abilities off; N/A for
  `implemented: false`); the status icon row above the bar (every running status but ambush / blinded, ring + seconds, `xN` charges of HVAP);
  the crew line on the bar's top edge ("Crew Lv N", with `MatchSetup.crew_xp` also "xp / needed XP" and a thin XP bar, MAX at the top level; with XP
  off just the set level); the "AMBUSH 9.6 s" / "AMBUSH (arming 1.2 s)" label; a refused use blinks the ring and floats the reason text above the name for
  `flash_s` ("Cooldown 12 s", "Locked: level 3", "Must stand still", "No HVAP ammo" ...) on a dark plate with a dark outline (`flash_plate_*`, `flash_outline_*`). Glyph line widths, ring / pie segment counts and the key badge are `ability_ui` keys too. Hidden while the own tank is dead.
- **`CrewMenu`** (ADR 0048, replaces the centre-screen level-up cards and their timeout bar; `game/ui/crew_menu.gd`, `hud.json` `crew_menu`): **C** opens a
  small panel just above the tank cluster (`gap_px`), one row per entry of the open offer (number key badge, skill name and member, "Rank n -> n+1 / max",
  the skill's `line`) with a "n more waiting" note when level-ups are queued; a click on a row (`pick_requested` -> `Hud.crew_card_clicked` -> `queue_pick`)
  or its number key picks. It stays open while another offer follows and closes itself (`closed`) when nothing is pending; C or Esc closes it by hand.
  C with nothing to pick shows the toast `crew_menu.texts.none`. While open the duel frees the mouse (`_apply_mouse_mode`: `playing` is false, like the
  shop) and a click on the panel is swallowed (no shot; elsewhere it still fires). Pause / the shop close it. The tank cluster shows `+n [C]`
  (`ability_ui.crew.pending_format`, amber) next to the crew line while `AbilityInfo.pending_picks` (open offer + queued level-ups) is above 0. Toast
  "<skill>: rank n" on `crew_skill_picked`. Debug: `--open-crew-menu[=levels]` grants XP and opens the menu (screenshots). Tests: `test_ability_hud.gd`
  (layout, keys, Esc, pause), `test_hud_layout.gd` (marker).
- **`BlindOverlay`** (behind the HUD): while the own tank is blinded: dimmed screen, an elliptical dark vignette (`vignette_inner` .. `_outer`),
  procedural cracks (`make_cracks`, seeded from `crack_seed`, `crack_origins` impact points), "BLINDED", the seconds left and a hint line. The
  **personal view**: `SightView.new(team, viewer_id)` uses `Vision.visible_enemies_for(state, player)`, so every enemy beyond the blind range
  disappears (mesh, bar, marker, arrow, armour outline, audio mute); without a viewer it is still the team union. Shell / impact points keep
  using `team_sees_point`. A blinded **enemy** you can see gets "BLINDED 2.1" over its bar (`Hud.blinded_tags`, `blinded_tag`).
- **Smoke** (`SmokeView`, in the world): one cloud per `SmokeArea` of the sim state: `puffs_per_m2` x area billboard puffs (soft radial
  texture, `puff_min`..`puff_max`) inside the sim circle (puff size = `puff_size_frac` x radius, so the cloud never leaves the circle) plus a faint flat disc
  of the exact radius (what blocks sight). It grows / fades in from the spawn (`smoke_spawned` event tick) to the sim's `form_tick`
  (`envelope`, pure) and fades out over the last `fade_out_s` before `end_tick`; everyone sees it (world, no sight check).
- **Ambush**: the duel calls `TankView.set_shimmer(AbilityInfo.shimmer_wanted(own))` on change.
- **Ammo label (B059)**: `Hud.ammo_label(tank)` = the prepared shot's ammo (`mods.prep_ammo`, `APCR` for HVAP) else the gun's `default_ammo`
  (`HEAT` for the L/24), right from the first frame.
- **Edge arrows (B073)**: `Hud._on_screen` is now "any part of the hull is on screen" (the projected hull box corners at ground and turret
  top, `Hud.hull_screen_rect`), used for bars, markers and arrows alike: a tank half over the edge is drawn with its bar and has **no**
  arrow; only a tank wholly outside gets the arrow. Test: `test_a_hull_half_over_the_screen_edge_has_no_edge_arrow_b073`.
- **Duel switches**: one `SandboxSettings` (`Duel.settings`, see "Tank sandbox panel" below) holds `abilities_enabled`, `bot_abilities`, `crew_xp` and
  each seat's crew level (defaults `data/view/sandbox.json`); CLI `--abilities=on|off`, `--bot-abilities=on|off`, `--crew-level=N` (both seats),
  `--crew-xp=on|off`, `--pen-spread=on|off`; debug `--use-ability=[b:]Q|E@tick` (seat 0, `b:` = the opponent; repeatable).
  `Duel._make_setup()` (`SandboxSettings.apply_to_setup`) is the one place the `MatchSetup` is built; `Duel.build_setup` is gone.
- **Not done**: B060 (landing ring vs cursor at short aims: needs a design call, left open).

**Armour outline** (`ArmourOutline`): four strips (front / left / right / rear; one ring on the hull since ADR 0023, 2.2) on the own tank at roof
height, so the hull does not hide them from the camera, refreshed at `update_hz` (10) from
`Armour.expected_per_face(enemy.def.gun, enemy.pivot(), own, rules.armour)["hull"]` for every living enemy the team sees. Colour = result:
ricochet and chip green, partial yellow, pen red (`hud.json outline.colors`). Rule: a strip is coloured only if its face points
toward an enemy (`visible`; for the side the one nearest the enemy, picked by the sign of the dot with the box's right axis);
the others (rear when the enemy is in front, the far side) are neutral grey (`hidden_color`); with several enemies the worst
result wins. No living enemy: all neutral; own tank dead: hidden. The colours change as the hull is angled (tested).

**Audio** (`DuelAudio`, `audio.json`): `AudioStreamPlayer3D`s with the listener (`AudioListener3D`) on the own tank, so
distance falloff is from the player's tank, not the high camera. `shot_fired` -> `fire_<n>` cue by the nearest key of
`fire_by_caliber_mm` to the gun's `caliber_mm` (feedback-1204, gun sounds by calibre class: 12.7-20 mm -> `fire_20`, 37-40 mm ->
`fire_37` (same OGsoundFX clip, 0.9 pitch, its own cue so it can change), 50-81 mm -> `fire_75` (kwk40, m3, 6-pounder, 5 cm), 88 mm and up ->
`fire_88`; the 8 mm halftrack MG still `fire_75`; wave units and structures use the same map via their weapon calibre). Every shot is its
own player (no voice cap, no cut-off), so the small-gun clip has a 1.2 s tail and `fire_20` sits at -7 dB for the 0.13 s twin .50; a cue's
optional `pitch` is honoured by world cues too; `shell_hit` -> the result's cue;
`shell_expired` reason `obstacle` / `low_cover` -> `wall`, `range` / `bounds` -> `ground`; `tank_destroyed` -> `tank_destroyed`;
`reload_done` when the own `reload_left_s` crosses to 0 (view-side check each step). Takes picked with a view RNG. Idle and
drive loops per tank run all the time: equal-power crossfade by the engine **load** (`drive_full_speed_frac`), drive pitch
`pitch_min..pitch_max` by the load, enemies `enemy_offset_db` quieter. Gains from `audio.json` (= assets/audio/README).
**Engine load** (audio-levels, 2026-12-06; `AudioMath.engine_load`): 0..1 = max(`|speed| / max_fwd` (`max_rev` when reversing), yaw rate
fraction x `engine.turn_load` (0.45), `max(|throttle|, |steer|)` x `engine.command_load` (0.4)); the yaw fraction is `|angle between
prev_heading and heading|` (shortest way round, so +-PI wraps) per tick over `turn_rad_s` x the match's tick dt (read from the sim rules, not
hard-coded). A tank turning on the spot at full rate is past `drive_full_speed_frac` (0.35): the drive loop is fully in, pitch about 1.14,
not idle. The command part is only looked at for tanks whose engine is audible anyway (an unseen enemy stays silent, fair view). `DuelAudio`
smooths the load per tank with `AudioMath.smooth_load` (`engine.load_smooth_s` 0.15 s, exponential, frame-rate independent) so steer taps do
not flutter. Profiles may overlay the three keys (validated: `turn_load` / `command_load` 0..1, `load_smooth_s` >= 0).
**Mix and volume sliders** (audio-levels, 2026-12-06; [ADR 0059 amendment](../decisions/0059-opt-in-audio-profiles.md#amendment-2026-12-06-audio-levels); `AudioMix`,
`audio.json` `mix`, global: a profile cannot overlay it): the buses **Guns**, **Engines**, **Effects**, each sending to Master, are created at runtime
(idempotently; no `default_bus_layout.tres`) with one `AudioEffectHardLimiter` on Master at `limiter_ceiling_db` (-0.3). `DuelAudio` sets the bus of
every player: cues by `cue_bus_by_prefix` (`fire_` -> Guns, so a sound set's own `fire_50` / `fire_128` too) else `default_cue_bus` (Effects: pen / partial /
chip / ricochet / ground / wall / tank_destroyed / reload_done / own-hit cues); the idle and drive loops -> `engine_bus` (Engines). Esc -> Settings -> **Sound**
(built whenever `audio.json` has `mix`, also without profiles) has, below the sound set option, one compact row per `mix.buses` entry (Master, Guns,
Engines, Impacts & explosions): a label "Guns  +6 dB" (sign always, "0 dB" at zero) and an HSlider (`slider_min_db` -24 .. `slider_max_db` 18, step
`slider_step_db` 1; the wheel scrolls the page, it does not move a slider), plus **Reset levels** (every bus back to `default_db`, 0). The value is the bus volume in
dB, an offset on top of each cue's own `volume_db`, so it acts live (also on sounds already playing) and for every sound set; **Master** is applied as the
limiter's `pre_gain_db` (the Master bus volume comes after the bus effects and would bypass the limiter, so the loudest setting still cannot clip).
`PauseMenu` emits `audio_level_changed(id, db)` (the duel applies via `AudioMix.apply_levels` and saves) and `audio_level_preview_requested(id)` on
drag release or a keyboard step (not while dragging, not on Reset); `DuelAudio.preview` plays a flat `PROCESS_MODE_ALWAYS` sound through that bus so
it is audible while paused: Guns / Master the own tank's fire cue, Effects `mix.preview_cue_by_bus` ("pen"), Engines the drive loop for
`mix.preview_engine_s` (1.5 s). Saved in `user://settings.cfg` section `audio`, key `<id>_db` (`UserSettings.read_float` / `write_float`); loaded,
clamped and snapped to the data range (`AudioMix.snap_db`) at duel start and re-applied whenever the audio is rebuilt (sound-set switch, restart).
Validated by `AudioMix.validate` through `AudioProfiles.validate` (min < max, step > 0, defaults in range, unique ids, one `master` on "Master", every routed id
exists). `DataDB` does not know the new keys (view-only change, no sim edit). Tests: `test_audio_mix.gd`, `test_audio_math.gd`.
**Sound sets** (opt-in audio profiles, [ADR 0059](../decisions/0059-opt-in-audio-profiles.md); `AudioProfiles`, `audio.json` `profiles`, as built; first set `ai` / `ai_alt`, [assets/audio](../../assets/audio/README.md#ai-sound-set-2026-12-06)): the original bank is the default and what runs
unless a set is chosen. A profile is an independent overlay on the base (no inheritance) of `cues` (change `files` / `volume_db` / `pitch`
of a cue or add a new one with `files` + `volume_db`), `fire_by_caliber_mm` (replaced wholesale) and `engine`; `resolve` deep-copies, so the
base data is never mutated. Unknown name, bad overlay or ANY unloadable stream -> the complete original bank plus a `push_warning`, never
half a profile. Choose it with `--audio-profile=<name>` (user args after `--`, e.g. `tools/play.sh -- --audio-profile=ai`; the flag
wins over the saved choice for that run and is never saved) or in the Esc menu Settings page "Sound set: Original / AI ..." (options =
`original` + the profile names in `audio.json`, hidden without profiles; applies at once: `Duel._on_audio_profile_changed` rebuilds
`DuelAudio` with the new bank and engines for the live tanks; saved in `user://settings.cfg` `audio/profile`). The effective profile is
printed (`duel: Audio profile: <name>`); restarts and new matches keep it for the session. `tools/validate_data.sh` validates every profile
(`AudioProfiles.validate`). Tests: `tests/unit/test_audio_profiles.gd`.

**Pause menu** (Esc, the sim stops stepping): Resume, Restart, control scheme A/B, camera follow / third person, "Reverse steering
inverted (restarts)" (sets `MatchSetup.reverse_steer_inverted_override` to 1 / 0 and restarts at once; it shows the
data value until touched), bot difficulty (disabled: "coming with the bot"), Back to start panel, Quit, and the match seed in small text at the bottom. Scheme, camera and reverse
settings persist over restarts (R, menu, start panel). Every match start (`Duel._start_match`) re-enables the player
controller, hides the menus and resets the HUD banner and the mouse mode (a pause switches the controller off; tested for
Restart, the reverse toggle, back to panel + Start, Esc-Esc and R after a pause). Buttons and option buttons have framed fills
(`UiTheme`, `hud.json menu`). The tank lists are ordered allies then germany, each by id, labelled "<name> [<id>]".

**Tank sandbox panel (roadmap 2.5, view side).** The start panel (your tank / opponent tank columns, then Start and Opponent) and
the pause menu (second column to the right, "Apply loadouts and restart") share one [`SandboxPanel`](../../game/ui/sandbox_panel.gd):
two [`LoadoutPanel`](../../game/ui/loadout_panel.gd) columns (player, opponent) and three switches (abilities on, bot uses abilities,
pen spread +-N %). Each column: tank (every tank with a data file, allies then germany; `pz4h` / `tiger1` have the implicit `stock`
configuration), configuration (name, role, E ability; `planned` ones greyed and not selectable), gun (the configuration's `guns`
line, each option shows the **flat pen** of its default ammo (ADR 0045: one number, no distance; B190 closed: the readout takes the Range option's preset, so a long gun's `range` line and the Eagle Eye `sight +n m` tooltip show the preset's values; the start panel's Range pick and the pause menu's match preset reach the columns through `SandboxPanel.set_range_preset`), damage, reload, shell speed, flat / arcs x gravity), (later hull step and round; the kit and engine
columns were removed by `cleanup-old-paths`), crew level (SpinBox 1..`crew.json max_level`) and a rank SpinBox per implemented skill (max rank 3, the maximum shrinks
with the points left; the tooltip is the skill's data line), and a readout of the composed tank (role, HP, speed, face armour,
gun line, Q and E with their descriptions and unlock levels from `abilities.json`, the picked skills). The choices
live in one [`SandboxSettings`](../../game/duel/sandbox_settings.gd) (pure, no nodes): `defaults(db)` (duel.json tanks and
`default_loadouts`, `view/sandbox.json`), setters (`set_tank`, `set_configuration` -> stock gun,
`set_gun`, `set_level` -> trims ranks, `set_rank` -> capped by level - 1 minus the other ranks;
`set_loadout_arg` = the `--loadout-*` rule) that refuse invalid picks, so a combination the panel can reach always passes
`TankConfigs.loadout_problems` and `Match.check_setup`; `apply_to_setup(setup, player_team, bot_team)` adds the two seats with
loadouts and `set_seat_crew`, sets `abilities_enabled` and `crew_xp` (false in the sandbox); `apply_to_match(match)` sets
`rules.armour.pen_spread_frac` to `duel.json sandbox_pen_spread_frac` when the switch is on (the default, `sandbox.json pen_spread`), 0 when it is off (written explicitly: the data value is 0.10 now);
`bot_abilities` goes to the bot controller. **In the duel:** `Duel.settings` is the one instance (start panel, pause menu and CLI all edit it);
the CLI applies `--player` / `--target` (an unknown id is a command-line problem shown by the error label), then `--loadout-*`
(`set_loadout_arg`, problems shown the same way), then the switches. `_start_match` builds the setup from it, calls `apply_to_match` after
`Match.new`, and passes `bot_abilities` to the bot controller; the HUD's ability bar already reads `state.abilities_enabled`. The pause
menu's **Apply** (`apply_requested`) is a restart: the settings were edited in place, the new match gets new tank views (loadout variants
and all), controllers and HUD binding. Edits in the pause menu do nothing until Apply (or R / Restart, which also uses them). The panel
tanks of `start_requested` are only applied when they differ from the settings (so a panel loadout is not reset). Tests:
`tests/unit/test_sandbox_settings.gd` (settings, panel, duel scene: Apply, panel edits, bot switch), `test_data_db.gd` (the two duel.json keys).

**Match seed.** Printed to the log at every start (`duel: match seed N (...)`) and shown in the pause menu; `--seed=N` repeats a match.

**Frame rate.** Nothing caps the frame rate: no `max_fps` and no physics-tick dependence in `project.godot` (the sim is stepped from
`_process` by its own accumulator); V-Sync is the engine default (enabled, follows the display refresh, so 120 Hz on the
3440x1440 virtual monitor). `duel.json max_fps` (0 = uncapped, now 0) sets `Engine.max_fps` if you ever want a cap.

**MatchSetup override.** `reverse_steer_inverted_override` (-1 data / 0 / 1), see [architecture](architecture.md#sim-core-roadmap-11-13).

**Command line** (after `--`, for screenshots and playtests): `--autostart` (skip the start panel), `--player=<tank>`,
`--target=<tank>`, `--start=<scenario>`, `--seed=N`, `--scheme=a|b`, `--camera=follow|third`, `--zoom=<0..1>` (start zoom position, 0 close, 1 far), `--demo` (drive toward the
target until `demo_gap_m`, aim at it, fire continuously), `--ff=N` (step N ticks before the first frame), `--pause`, `--abilities=on|off`, `--bot-abilities=on|off`, `--crew-level=N`, `--crew-xp=on|off`, `--use-ability=[b:]Q|E@tick`, `--hold-depots=0|1` (match: that team holds every depot from tick 0, `MatchSetup.depot_start`, to see a super wave at once).
`tools/shot.sh <scene> <frames> <out.png> -- <those args>` forwards them (`PL_SHOT_RES=1920x1080` sets the window size; the movie
writer still writes the 1920x1080 project viewport, so an ultrawide image has to be rendered in a SubViewport of that size). Without `--seed` the match seed comes from the clock
(view side; the seed is not logged anywhere yet).

**Deliberate view-side display logic** (derived from sim data, never a rule): which things are drawn follows `Vision` (the sim's
sight rule; the view only asks); the camera's fit math, look-ahead limits and the marker / edge-arrow geometry are pure view
maths; the reticle range colour and the "N m" text
compare the aim distance with the `GunDef.max_range_m`; the end banner ("YOU WIN" / "YOU LOSE" / "TARGET DESTROYED") comes from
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

### Screen feedback (2026-11-30, David's sandbox feedback, APPROVALS A10 -> A11)

Shots: `review/2026-11-30_feedback_view/` (numbered). Tests: `tests/unit/test_feedback_view.gd`, `test_spread_preview.gd`,
`test_fog_view.gd`, `test_hitbox_overlay.gd`, `tests/sim/test_vision_shape.gd`.

- **Forward marker** (`game/view/forward_marker.gd`, `hud.json forward_marker`): a flat chevron with a dark rim, a child of the own
  tank's `hull_root` (so it follows the interpolated hull), `ahead_m` beyond the nose, never shorter than `min_px` on screen, hidden
  when the tank is dead.
- **Hit numbers** (`HitFeedback`, `hud.json hit_marker.templates`, `show_numbers` default on): the marker text is the result plus
  a number line from the `shell_hit` fields: "PEN 120" (damage), "PARTIAL 62 % · 54" (`r` x 100 = pen as % of the effective
  armour of the plate hit at that angle, spread included, capped at 99 for a partial; then damage), "CHIP · 6", "RICOCHET". Hits
  dealt and taken; an own hit on an unseen enemy stays "HIT" without numbers. CHIP is light blue-grey for contrast on the ground.
- **Hit log** (`HitLog`, `hud.json hit_log`, `enabled` default on): right-aligned under the kill feed, the last `max_lines` (5)
  hits dealt and taken ("You -> Tiger I   hull front   PARTIAL 62 % · 54"), fading; an unseen shooter / target is "?". Tank names
  (`Hud._name_of`) now are the tank name, also in the kill feed and enemy bars.
- **ALT stat cards** (`StatCards`, `StatCardsLayer`, input action `show_stats` = Alt, CLI `--show-stats` keeps them on;
  `hud.json stat_cards`): over every drawn tank (own, allies, seen enemies on screen; never a hidden one): name + HP, the
  configuration / kit / engine line, armour front / side / rear as effective mm square-on (`Armour.expected(...).effective_mm`
  at h = 0), the tank's gun with its flat pen (`GunDef.pen_of`, ADR 0045: one number, "G: pen 88 mm · dmg 100", no distance, no aim point) and damage. On an enemy card each
  face is green (your gun pens) / yellow (partial) / red (chip or ricochet) from `Armour.expected` with your gun (no distance
  term). Pen and damage use the gun's `default_ammo` for every tank but your own (no leak of a prepared shot). Overlapping
  cards stack upward (`StatCards.separate`); the cards draw behind the hit markers and the aim line.
- **Reticle and reload ring** smaller (`reticle` ring 10 px, line 1.5, cross 5, range text 13 px; `reload_ring` radius 16, width
  2; cursor dot 2 px), at the 1080p base: readable at 1920x1080 and 3440x1440 (`04a`, `04b`).
- **Spread preview** (`SpreadPreview`, `hud.json spread_preview`; **band only** since 2026-12-03, [ADR 0048 amendment](../decisions/0048-hud-round-2-minimal-plates-alt-overlay-leashed-aim.md):
  the "Line + %" variant, the pause menu switch "Spread preview: Line + % / Band" and `Hud.spread_mode` are gone; the CLI
  `--spread-preview=` was removed (cleanup-old-paths, 2026-12-04); David 2026-11-30: the earlier A-D variants
  were dropped). The ground ellipse is drawn with it. **The readout** (three short rows at the cursor,
  ADR 0048 amendment 2026-12-04, David: the one line was too long: pen `PEN 118 %` / damage `DMG 96` / bounce `BOUNCE 12 %`; a partial `74 %` /
  `DMG 31`, `CHIP` / `DMG 6`, `RICOCHET` with nothing below; an empty slot (no bounce chance) keeps its row so the text does not jump;
  `SpreadPreview.result_rows`, `texts` + `row_dy_px`; the small grey `clear 80 %` goes as a 4th line under the rows only while the cone is partly
  blocked) is shown at the reticle **always**, as before the band-only change (corrected 2026-12-03, David: only
  the Line + % variant was meant to go): `spread_preview.readout` = `always` (default) | `alt` (only while Alt is held) |
  `off` (never). The band no longer carries a number at its far end. The artillery reticle's range and flight-time text are not the readout and stay.
  **The colour is the predicted armour result on the target**
  (`ShotPreview.predict_hit`: the tank the aim line ends on, part / face / angle from `Ballistics.fly`'s `hit_*`, the pen of the ammo
  the shot would fire at the flight distance, `Armour.resolve`; base pen and damage, so no `pen_spread_frac` / `damage_spread_frac`
  luck and no Brace; an unseen enemy is absent from the view, ADR 0016):
  - legend (`result_colors`): `pen` (r >= 1) green; `partial` yellow at r = 1 blending to orange at r = `partial_r_min` (HE partials
    the same, clamped); `chip` grey; `ricochet` blue-white; no hit on a visible enemy (ground, wall, ally, nothing) neutral white;
  - **readout** (always by default, see above): three rows to the right of the reticle, from the range line's height down (the range text
    stays right of the first row): 1 `PEN 118 %` (round(r x 100); a partial `PEN 74 %`; `CHIP`; `RICOCHET`), 2 `DMG 96` (expected damage; empty for
    a ricochet), 3 `BOUNCE 12 %` (ricochet chance, empty at 0: side / rear, HE); HE non-pen as partial / chip; nothing without a visible
    enemy hit. Texts in `texts`, spacing `row_dy_px`;
  - **band**: a translucent band along the path (half-width = horizontal distance x tan(yaw cone), at least `band_min_half_m`) in
    the result colour at `band_alpha`, the line in the same colour;
  - **obstruction is not the line colour**: a blocked centre path ends in the red X (`aim_line.blocked_color`) at the blocker, the
    line neutral and solid only up to it; a partly blocked cone (centre clear, some sampled ray stopped) adds a ring mark (light
    warm white `obstruction_color` with a dark outline and centre dot, David 2026-11-30: a circle, never purple) where the nearest
    blocked ray ends plus a dashed segment of `obstruction_color` (dark rim) on the line around that
    distance, and a second smaller line `clear 80 %` (the share of the sampled cone rays that reach the aim point, rounded down; a
    sample share, not a hit probability).
  `SpreadPreview.sample` flies a deterministic `yaw_rays` x `vertical_rays` grid (11 x 3) with the gun's current cones (bloom)
  through `ShotPreview.view_state` (unseen tanks absent) using `ShotPreview.ray`, which launches as `Gun.update` does (with
  the yaw / elevation error) and judges by the `ShotPreview.preview` block rule, one private rule in `sim/` (**B085 closed**: game/
  no longer copies sim rules; parity tests in `test_spread_preview.gd` / `test_shot_predict.gd`, which also checks `predict_hit`
  against a real shell's `shell_hit`). Cached per tick + aim point, resampled at most every `resample_ms`; ~3-5 ms per full sample.
  Screenshot hooks: `--aim-at=x,z`, `--bloom-deg=N`.
- **Fog of war** ([ADR 0016](../decisions/0016-fair-view-vision-range.md) amendment; `data/view/fog.json`, CLI `--fog=on|off`, default
  on). `VisionShape` (`sim/world/vision_shape.gd`, pure, deterministic) builds per living allied tank its sight circle
  (`Vision.own_range`, around the hull centre) cut by shadows behind `high` obstacles (not wrecks, David 2026-12-01) seen from the turret pivot (rays
  to blocker corners +- epsilon plus `circle_segments` round the circle (the fog view casts 32 with `refine_tol_m` 0.5: a cast 0.9 -> 0.57 ms, outline within 0.2 m of the fine one), rays tested only against blockers in their angular
  span); it agrees with `Vision.team_sees_point` on test grids except within 0.5 m of an edge. Smoke is cut approximately (no
  hull-corner lines); the ambush cap does not apply (it is about targets, not ground). `FogView` fills the shapes into a
  world-aligned SubViewport mask (`mask_px_per_m` 3), blurs it once per update into a second viewport (`edge_soft_m`), redrawn
  only when a tank moved, a wreck / smoke changed or the blind state changed, at most `update_hz` (20), and each update casts only the own tank plus the `shape_budget` (3) other viewers that moved farthest since their shape was cast (`FogShapeCache`; the others are drawn shifted by their movement, edge error mean 0.25 m / p99 1.5 m against the 2.5 m soft edge, measured on a 5v5 bot match); a full-screen shader
  rebuilds each pixel's world position from depth and darkens it (`strength` 0.65), so houses and wrecks outside sight dim too;
  the HUD stays undimmed. Lit house / wreck footprints are grown by `lit_grow_m` so their own walls are not dimmed. Blinded: the
  team shapes under a `blind_sight_m` circle (the personal view); dead: the team union. The **sight ring is hidden** while the
  fog is drawn (`hide_sight_ring`: the fog edge shows the same range). Cost at 3440x1440 on the GTX 1080 Ti: GPU 7.3-7.9 ms vs
  6.4-7.1 ms without fog, mask update ~1.1 ms at <= 20 Hz; 118-120 fps (vsync 120) with one dip to 114 in 30 s (B086).
  `--fps-log` prints fps, mask update time and GPU / CPU render ms once a second.
- **F4 hit boxes** draw the sloped hull: `TankDef.hull_profile()` (side profile, ADR 0030) extruded across `hull_width_m` in the
  hull OBB frame (B082).
- **Sandbox pen spread** (B081): the switch defaults on (`sandbox.json pen_spread`), off writes 0 into the match's armour rules.

### ADR 0032: damage curve and no hull-down in the view (2026-11-30)

- The HULL-DOWN tag is gone (enemy and own tank), with `hud.json hull_down_tag`; the ALT cards had no hull-down hint.
- The spread preview's % (`r` with base pen) and damage come from `ShotPreview.predict_hit`, which uses `Armour.resolve`, so they
  follow the new curve and the HE floor directly ([tank_combat as built](tank_combat.md#adr-0032-damage-curve-he-floor-no-hull-down-2026-11-30)).
- Low walls and hedges no longer give a "blocked" X or a "partly obstructed" ring: shells ignore `low` obstacles, so only `high`
  obstacles, cliffs, wrecks and allies do. `game/audio` and `game/view/fx_view.gd` lost the `low_cover` expiry reason.
  (`PreviewCull` still lists low obstacles in its cut map; harmless, the sweep skips them.)


### ADR 0043: fight readability - info plates, threat cue, third person (2026-12-01)

View only (`game/ui/`, numbers `hud.json` `info_plates` / `threat_cue`, schema in `DataDB`); no sim rule changed. Tests:
`tests/unit/test_info_plates.gd`, `test_threat_cue.gd`, `test_readability_hud.gd`.

- **Info plates** ([`InfoPlates`](../../game/ui/info_plates.gd) content and layout, pure; [`InfoPlatesLayer`](../../game/ui/info_plates_layer.gd)
  drawing, a child of the HUD behind its own drawing). Every living ally and every enemy in `SightView.seen` (fair view, ADR 0016),
  never the own tank, gets a plate over it. **Full**: 2 px top line in the team colour (`tank_marker` ally blue / enemy red), short
  name (`short_names` by tank id, else the data name cut to 12 characters) tinted with the `name_tag` colour, the tank's own gun's
  flat pen (`GunDef.pen_of`, ADR 0045) / damage per shot (per round for a magazine gun), HP as grey segments (one per
  100 HP; one per 200 above 800 max HP) with the HP number, and armour `F / S / R` in mm (the effective square-on numbers of the
  ALT cards, the same `Armour.expected` call). An **enemy's** armour numbers are green / yellow / red = your gun pens / partial /
  does not pen (chip or ricochet); the verdict does not depend on the distance (flat pen: the distance band and `ref_pen_range_m` keys are gone); no pen also gets a strike-through. Allies' armour is plain. **Compact**: segments + HP number.
  Sizes are the 1440p mockup x ~0.75 (name 12, numbers 13 px at the 1080 base; plate ~100 x 50, compact ~65 x 17).
- **Crowding** (`InfoPlates.layout`, pure): follow camera at zoom >= `far_zoom` (0.7) and mode `compact` draw compact plates (third
  person: tanks farther than 45 m); the **aimed enemy** (the aim line's intended target, else the enemy nearest the reticle within
  80 px) is always full, placed first, on top with a white border; a plate that would cover the own tank flips below its tank; of
  two overlapping plates the one farther from the reticle collapses to compact, then moves up (a flipped one down); a plate under
  the cursor / reticle fades to 40 %. **While the ALT cards show, the plates are hidden** (the cards carry the same and more, over
  the same anchor; keeping both overprinted). The plates **replace** the enemy HP bar and the bot name tags (`plates_mode` `full` /
  `compact`); `off` brings them back. The BLINDED tag lifts by `blinded_lift_px` above the plate.
- **Cost**: content is rebuilt at `update_hz` (10) and cached with the measured widths (a plate re-measures only when its `key`
  changes); per frame only two projections per tank, the layout and `draw_string` of cached strings. Floating hit text (CHIP / PARTIAL / PEN) that would print over a plate moves sideways beside it (`InfoPlates.clear_of`, `hit_text_gap_px`; right of the plate, left at the screen edge); it keeps its height and animation. Measured on the dev box, 5v5:
  content rebuild 0.7 ms (10 Hz), per-frame placement 0.2 ms.
- **Threat cue** ([`ThreatCue`](../../game/ui/threat_cue.gd) rules, pure; [`ThreatCueLayer`](../../game/ui/threat_cue_layer.gd) drawing).
  A solid arrowhead (not the forward marker's thin chevron) on a ring around the own hull points at every **visible** enemy whose gun bears on you: you are within its range, its
  gun yaw (`turret_yaw`, a casemate's gun too) points at you within `bearing_tol_deg` (3) plus the angular half-size of your hull
  (bound radius) at that distance, and one `ShotPreview.preview` flight from its muzzle to you is not stopped by a house or wreck
  (one ray, culled map, cheap angle test first). Colour = `Armour.expected_per_face` of its gun (default ammo) on your hull from where it
  stands, the visible face most square to it: red pen, yellow partial, **dark with a light outline (hollow) = cannot hurt**; pen / partial have a thick dark outline. An arrowhead within `forward_clear_deg` (30) of the hull's forward direction on the screen moves `forward_push_px` (60) outward, clear of the forward marker ahead of the nose (playtest: the grey chevron read as the white marker). Evaluated at 10 Hz and cached; the screen
  direction is projected per frame (`CameraRig.screen_angle`); arrowheads closer than 14 deg move outward. Not built: the faint marker for
  enemies in range that do not yet bear on you (clutter), the soft highlight of the exposed face on the armour outline.
- **Settings**: pause menu "Info plates: full / compact / off" and "Threat cue" switch; CLI `--info-plates=full|compact|off`,
  `--threat-cue=on|off` (defaults `info_plates.default_mode`, `threat_cue.default_on`). Kept across matches in the session.
- **Third person (F2, `--camera=third`)**: aiming (mouse yaw, aim point 90 m ahead along it), reticle at the screen centre, turret
  follow, plates, threat cue, fog / sight, minimap, pause / resume and the respawn (`_cam.reset()`, yaw from the new turret) work in a
  3v3 lanes_01 match and the duel. Fixed: an enemy behind the camera had no edge arrow and a hit from behind no hit arc (their
  points cannot be projected); both now point the way they lie on the camera's axes (`CameraRig.screen_angle`). Feels off, not
  changed: the camera clips into nearby ally vehicles (B182); enemies behind you are only an edge arrow at the bottom of the screen; the own tank fills a third of the screen so the threat chevrons sit at the ring clamp (`ring_max_px`).

### ADR 0044: HUD themes and the regrouped layout (2026-12-01)

View only (`game/ui/`); numbers in `data/view/hud_themes.json` (skins), `data/view/hud_layout.json` (layout) and `hud.json`
(world layer), schema in `DataDB`. Tests: `tests/unit/test_hud_skin.gd`, `test_hud_layout.gd`, `test_hud_wiring.gd`.
Target look: `review/hud_mockups_ww2_2026-12-01/` (A28), [design note](../concepts/hud_redesign_ww2_2026-12-01/README.md),
layout from [round 1](../concepts/hud_redesign_2026-12-01/README.md#2-layout-proposal-shared-by-a-and-b).

- **Themes** ([`HudSkin`](../../game/ui/hud_skin.gd), one shared instance, created by the autoload `HudSkinBoot` before any UI
  node): `map_table` (E: walnut frame, crackle-paint radio panel with a backlit clock dial, map paper, telegram slips, tin
  counters, grease-pencil marks; Oswald numbers, Special Elite type, Permanent Marker), `faction_german` (panzer grey, white
  stencil bars, black number blocks; Allerta Stencil labels) and `faction_allied` (olive drab planks, crate-stencil
  brackets; Stardos Stencil labels). A theme = font roles (`body`, `numbers`, `label`, `accent`, `marker`), colours with one
  meaning each (team own / ally / enemy and their `*_ink` variants for light paper, gold, the pen result scale equal to
  `hud.json` in every theme, warning amber, text, halo), panel styles (StyleBoxTexture nine-patches, borders baked into the
  PNGs), icon style, number field and minimap colours. Fonts and textures: [CREDITS](../../CREDITS.md); textures are our own
  (`assets/source/ui/make_hud_textures.py`, deterministic numpy noise, ≤ 132 px).
- **Live switch**: one `FontVariation` per role (`ThemeDB.fallback_font` = the `numbers` role) and one StyleBox per panel are
  mutated in place, so every control follows without a restart; HUD parts redraw once on `HudSkin.changed`.
- **Settings** ([`UserSettings`](../../game/ui/user_settings.gd), `user://settings.cfg`, the first persisted settings; the other
  Esc options stay per session): pause menu section HUD, "HUD theme: Map table / Faction" (`hud/theme`; Faction resolves to
  `faction_german` / `faction_allied` by the side of the own tank at `Hud.bind`, allied before a match) and "HUD width: Screen
  edges / 16:9 frame" (`hud/width`, default screen edges). `PL_HUD_THEME=map_table|faction_german|faction_allied` forces a theme for screenshots
  without saving.
- **Layout** ([`HudFrame`](../../game/ui/hud_frame.gd)): corner panels sit at the real screen corners (**the default**, `hud/width`
  = `edges`, `data/view/hud_themes.json` `width_default`; David 2026-12-08: on a 3440x1440 screen, a ~2580x1080 canvas, the HUD
  belongs in the screen corners) or, as the option "16:9 frame", in a centred 16:9 band (1920 px wide in that canvas; the canvas
  of a 16:9 screen is the band). Centred parts (top strip clock + depot row, message slot) stay centred and keep their own size;
  the pause menu is capped to the 16:9 band's width minus `pause.side_safe_px` on both sides in either mode
  ([`PauseMenu.width_cap`](../../game/ui/pause_menu.gd)), so nothing stretches across the whole canvas.
  - Bottom centre, [`TankCluster`](../../game/ui/tank_cluster.gd): one panel on one baseline, HP bar with the number inside and
    the shell kind, Q / E tiles (key badge top left, cooldown sweep, ready neutral white), item slots 1-6 (ADR 0040;
    click or keys), crew level + XP as a 2 px line along the top edge, status icons and the ambush / refusal text above.
  - Top centre, [`TopStrip`](../../game/ui/top_strip.gd) (in `MatchHud`): own HQ bar | clock dial + next wave | enemy HQ bar,
    depot counters under it; `set_score` for a score. Under it ONE [`MessageSlot`](../../game/ui/message_slot.gd): every
    toast (`Hud.show_toast`, match / economy notices, refusals) is queued there, kinds info / warning / banner.
  - Top left: economy panel (gold, bounty, own tank), only in modes with gold.
  - Bottom right: minimap in the skin's frame on the cluster baseline, ONE [`EventFeed`](../../game/ui/event_feed.gd) above it
    (kills in team ink, own kills with gold, 4 lines).
  - Reticle: the reload as an arc around the reticle, one pip per round for magazine guns; the predicted result
    (three rows `PEN 118 %` / `DMG 96` / `BOUNCE 12 %`) is the only coloured text there, range beside it in neutral. Hit markers: 18 px condensed caps in
    neutral with a result-coloured tick, shorter.
  - Alt only: [`AltPanel`](../../game/ui/alt_panel.gd) (hit log + crew skills; the item-bonus list moved to its own block at the left edge, [Dock HUD](#dock-hud-shop-redesign-2026-12-06)) beside the feed, kept left of the widest feed
    line; the ALT stat cards as before. The developer controls line is gone; the keys are listed in the pause menu
    (`hud.json` `menu.help_lines`).
  - Info plates and threat cue (ADR 0043 rules unchanged) in the skin: number-field plate, 2 px team line, label font, neutral HP
    segments; the threat cue keeps red / yellow (pen / partial) and uses the skin's ink and halo for "cannot hurt".
- **Cost**: the new parts ([`HudPart`](../../game/ui/hud_part.gd)) draw static panels on resize / skin change only, poll at
  `refresh_hz` (10) and redraw only when a shown value changed (animations only while active); the world layer in `hud.gd`
  caches its strings. Real GPU, lanes_01 5v5: render GPU 3.10 vs 3.16 ms, CPU 0.59 vs 0.59 ms, fps within run-to-run noise
  (the fog mask update dominates the frame).
- Pause menu: sections Controls and camera / Aim and readability / Opponent / HUD, keys list at the bottom. Start panel,
  pause menu and shop get the skin through [`UiTheme`](../../game/ui/ui_theme.gd); the shop's layout rework waits (ADR 0044).

### ADR 0048: HUD round 2 - HP bars only, stats on Alt, own damage only (2026-12-02)

View only, apart from a read-only prediction helper in `sim/combat/shot_preview.gd`; numbers in `hud.json`, `hud_layout.json`,
`hud_themes.json`, `models.json` (`aim_outline`), `effects.json` (`shake.own_hit_min`), `audio.json` (`own_hit`), schema in `DataDB`.
Direction (David): less on screen by default, detail only on request. Tests: `tests/unit/test_info_plates.gd`, `test_tank_stats.gd`,
`test_hud_round2_cluster.gd`, `test_aim_outline.gd`, `test_readability_hud.gd`, `test_feedback_view.gd`, `test_hud_wiring.gd`,
`tests/sim/test_shot_preview_creeps.gd`. Evidence: `review/hud_round2_2026-12-02/`.

- **Shared numbers**: [`TankStats.of`](../../game/ui/tank_stats.gd) gives F / S / R effective mm square-on (`Armour.expected`, h = 0) with
  the verdict of your gun for an enemy, flat pen, base damage (your prepared shot on the own tank, the default ammo elsewhere), top speed
  km/h and the magazine size. The Alt plate, the cluster's stats line and the loadout readout (start panel / pause, B204: "armour mm
  (effective, square-on)") all use it, so they agree (Stuart F 45 S 25 R 27 everywhere).
- **Own damage only** (`HitFeedback.is_own_hit`): floating hit texts and hit-log lines only for shells the own tank fired or took.
  Other fights show only as HP bars dropping.
- **HP bars** ([`InfoPlatesLayer`](../../game/ui/info_plates_layer.gd), `hud.json hp_bar`): over every living ally and every enemy in
  `SightView.seen`, never the own tank: one fixed-size bar (84 x 8 px at the 1080 base) in the skin's ally / enemy colour on a dark
  track, a thin divider every `divider_step_hp` (100), a stronger one every `strong_divider_step_hp` (1000). No name, no number,
  never faded. A bar that would touch `Hud.reticle_keepout()` (ring + magazine number) moves above it (B200). Wave units and
  structures keep `match.unit_bar`. The name tags show only with F3. Esc "HP bars over tanks" (default on, saved), `--hp-bars=on|off`.
- **Alt held**: the bars become compact plates over every visible tank but the own (its stats are in the cluster): name (team tint)
  and top speed, bar + HP number, F / S / R (an enemy's coloured pen / partial / none by your gun, none struck through), `PEN n DMG n`.
  Content rebuilt at 10 Hz only while Alt is held. Crowd rules of ADR 0043 kept (aimed plate first, farther ones collapse to bar + HP
  then stack, flip below when covering the own tank); no plate covers the reticle box or the own tank grown to the threat ring (B196).
  The ALT stat cards (`StatCards`, `StatCardsLayer`, gun names, loadout line) are gone, with `hud.json stat_cards`, `enemy_bar`,
  `own_marker` and the plates' full / compact modes (`--info-plates` became `--hp-bars`).
- **Bottom cluster** ([`TankCluster`](../../game/ui/tank_cluster.gd), `hud_layout.json cluster.stats` / `gold` / `pick`): a stats row
  under the HP bar and Q / E: `F 45 S 25 R 27 PEN 64 DMG 55 50 km/h` (rebuilt only when a number changes); a magazine gun shows
  `AP 7/10` beside the shell kind. Gold (match only) sits in the same row under the item slots: coin, number in the skin's gold, the
  newest gain line fading; the bounty only while Alt is held. The top-left economy panel is gone (`EconomyHud` keeps wave-gold world
  popups, the shop hint, toasts and the tier notice). A `pick` rect in the header is reserved for the crew-pick marker (task
  aim-creeps-crew). Q / E names: 11 px floor, then the condensed font, then `ability.short_names`, then a clip (B201).
- **Reticle**: the reload ring is 2 px, the skin's pen green when ready, an amber sweep over a faint track while loading; a magazine
  gun shows `7/10` left of the ring (no pips).
- **Own tank**: no ground plate (`TankView`) and no ring (`Hud`); allies and enemies keep their ground markers. The spawn-shield ring,
  the forward chevron, the turret-roof team plate and the sight ring stay.
- **Aimed target contour** ([`AimOutline`](../../game/view/aim_outline.gd), `models.json aim_outline`): `Hud.aimed_target_changed(kind, id)`
  (`tank` / `unit` / `structure` with the unit id / `""`; the enemy the prediction is for: visible, enemy, not an immune HQ) puts a red
  silhouette ring (3 px at 1080, scaled with the screen height) on that one target. Each mesh gets a child shell with smoothed normals
  (cached per mesh; ~25-40 ms the first time per model, ~1 ms per switch), drawn with a stencil mask pass and a clip-space grown back-face
  ring pass, so only the outer silhouette shows and no model material is touched (baked, greybox, units, structures, variant parts).
  Cleared on death and respawn, refreshed on equip. Nothing per frame. Stencil is experimental in Godot 4.7; fallback = the ring without
  the mask (inner part outlines return).
- **Prediction on creeps**: `ShotPreview.predict_unit_hit` / `predict_structure_hit` / `predict_any` (read-only, the steps of
  `Shells._apply_unit_hit` / `_structure_hit`; `Ballistics.fly` now reports face / angle / distance for a unit end too) give the aim
  line colour and the `PEN 118 % · 96` readout on wave units, bunkers, pillboxes and an open HQ; a shut HQ is `immune` (no colour).
  Only units in the view (fair view).
- **Overlay toggles**: Esc "Threat cue on the own tank" and "Armour outline on the own tank", **default off**, saved in
  `user://settings.cfg` section `view` (`threat_cue`, `armour_outline`, `hp_bars`); `--threat-cue=` / `--armour-outline=` override
  for one run without saving. Off costs nothing (the outline's 10 Hz refresh is skipped).
- **Theme**: `hud_themes.json default` = `faction` (a saved choice still wins). Start panel title follows the mode (B205).
- **"You got hit" cue**: an edge bar toward where the shell came from with a glow fading inward (`hud.json hit_direction`, 0.8 s), for
  every enemy hit on the own tank; a camera kick with a floor by result (`HitKick`, `effects.json shake.own_hit_min`: pen 0.5 > partial
  0.4 > ricochet 0.25 > chip 0.15 trauma; only for hits by enemy tanks since 2026-12-03, `shake.own_hit_source_mult` tank 1 / unit 0,
  so a wave unit's or structure's hit keeps the flash, edge bar and sound but does not move the camera, [ADR 0055](../decisions/0055-heal-point-behind-hq-kick-from-tanks-lanes-rework.md)); a flat "taken" sound (deeper pen thump vs ricochet ting) and, for hits you deal, a light
  confirm tick (pen / non-pen), all from the existing CC0 clips re-pitched (`audio.json own_hit`, `AudioMath.own_hit_cue`).
- **Pixel polish of the Faction skins** (critic rounds, `review/hud_round2_2026-12-02/`; rules in
  [art_style UI polish rules](art_style.md#ui-polish-rules-hud-round-2-2026-12-02)): every panel rect snaps to whole screen pixels
  ([`UiPixels`](../../game/ui/ui_pixels.gd)); text centred by cap height (`hud_themes.json fonts.<role>.cap`); the Balkenkreuz, the star,
  the key badges, the depot plates, the dash rows and the corner brackets are drawn in code ([`PanelDecor`](../../game/ui/panel_decor.gd),
  `TankCluster._draw_emblem`) on odd squares (49 px at 1440, 37 at 1080, mirror-exact); the German clock dial has 6 px clear round its
  text (strip 66 -> 72 px, clock 27 -> 25); stats, gold, gain and bounty share one baseline; key badges 20 px; the Esc menu sits between
  the strip and the cluster / minimap and fits 1080 without scrolling (help lines wrap only at `|`). The HP bar works in device pixels
  (84 x 8 at 1080, 112 x 11 at 1440; segments within 1 px; dividers dark on the fill, light on the empty track). The aimed contour
  hides the target's ground plate while aimed (scarlet ring, 2 px at 1080 / 3 at 1440, `depth_bias`). The hit flash is one smooth ramp.

### UI leftovers of 2026-12-03 / 04 and ADR 0057 cues (task `ui-leftovers`, 2026-12-06)

View only, apart from the read-only query `Turret.bears_on` in `sim/tank/turret.gd`; numbers and texts in `hud.json`,
`hud_layout.json` (new keys optional in `DataDB`). Evidence: `review/ui_leftovers_2026-12-06/`.

- **Dead tank (B287)**: the cluster keeps its Q / E tiles, ability names and item slots while dead, under a dark veil
  (`cluster.dead_alpha`).
- **Item slot labels (B289)**: two lines below the key badge (`cluster.items.name_y_frac`); clearer short names
  (`cluster.items.short_names`: "Hull HP", "Capped shot", "Track links", ...), measured in all three skins.
- **State tag (B305)**: DEPLOYING / DEPLOYED / PACKING UP / AMBUSH is a slip plate on the top edge of the cluster panel
  (`TankCluster.tag_rect`, `cluster.ambush`), the status icons above it; it no longer floats over world labels.
- **Off-bearing aim (B303)**: while a ground-aimed gun does not point at the aim point (`Turret.bears_on` within
  `artillery.bear_tol_deg`), the reticle, landing mark and scatter / splash rings are grey (`artillery.off_bearing_color`).
  The rule is unchanged: the shell still flies along the barrel (a deployed casemate pivots its hull first).
- **Enemy Brace (B297, ADR 0057)**: a pale-blue `BRACED 3.2` tag (time left) above the HP bar of every drawn enemy whose
  `mods.ricochet_add > 0` (`hud.json braced_tag`); one line higher when BLINDED is also up.
- **Bounce chance in the outline / threat cue / sandbox (B296, ADR 0057)**: see
  [prediction sites](progression_overhaul.md#prediction-sites-hud).
- **Readout widths (B313)**: the readout's cached row widths reset on a skin change (`Hud`, `skin.changed`).
- **`--loadout-player` with `--tank=` (B302)**: `MatchPick.apply_cli_player` applies the tank first, then the loadout, also on
  the match autostart re-apply, so `--tank=stug3 --loadout-player=configuration=stuh_42` works.

### UI leftovers round 2: David's play feedback (2026-12-06)

[ADR 0057 amendment](../decisions/0057-david-answers-2026-12-06.md#amendment-2026-12-06-david-after-playing-the-builds-of-the-day);
view only. Evidence: `review/ui_leftovers_2026-12-06/` (round 2 shots numbered from 11).

- **Edge arrows (B318)**: an off-screen enemy's arrow stands where its ray from the screen centre meets the inset screen
  edge, or further in along the same ray when a HUD panel (tank cluster, minimap, top strip; `Hud.hud_keepouts`) would
  cover it ([`EdgeArrowPlace`](../../game/ui/edge_arrow_place.gd), `hud.json edge_arrow.place_step_px` /
  `keepout_pad_px`). The direction stays true. The threat chevrons (a ring of at most ~220 px round the hull) are not moved.
- **Hit log**: the Alt panel shows it only with the "Hit log (debug)" setting on (`view/hit_log` in
  `user://settings.cfg`, default off; `--hit-log=on|off` for one run). The log keeps collecting either way.
- **Pause menu, two pages**: main = Resume, Restart, Settings, opponent, back to the start panel, quit, the sandbox tank
  column and the key help; **Settings** = control scheme, camera, reverse steering, HP bars, threat cue, armour outline,
  hit log (debug), aim leash, HUD theme and width, Back. Back or Esc returns; the menu always reopens on the main page.
  Same settings keys as before. Both pages fit 1080p without scrolling (`test_ui_pixels`).
- **Aim leash smoothness (B319)**: the leash circle and the reticle's range clamp are centred on the pivot as drawn
  (interpolated between 30 Hz ticks), not the tick's pivot, so the dot and the reload ring move smoothly at the +10 % edge
  while the tank drives (frame-to-frame jerk of ring-minus-dot 0.40 -> 0.00 px, `test_aim_leash_duel.gd`).
- **Floating hit numbers**: the damage number only, coloured by result (`HitFeedback.number_color`): dealt green pen /
  yellow partial / grey chip (theme colours), taken red pen (`hit_marker.taken_pen_color`) / yellow / grey. Ricochet,
  splash and generic markers keep their words; the hit log and the cursor readout are unchanged.

### Shop drawer input (shop-redesign, 2026-12-06)

ADR 0058: the shop is a drawer on the right edge ([progression as built](progression.md#match-shop-drawer-shop-redesign-2026-12-06)) and **the fight stays playable while it is open**.
- **B** opens / closes it anywhere (not only in the shop radius); Esc closes it before the pause menu; the crew menu (C) and the shop close each other.
- **WASD drives, Q / E and the item keys 1-6 work** as always (the drawer has no row hotkeys and no keyboard navigation: those keys are taken).
- **The mouse is free** (the system pointer; no capture, no aim leash while the drawer is open, with both leash methods): while the pointer is over the **world** (left of the drawer) the
  turret aims at it, the aim dot shows (the custom cursor image, as in the fight) and a click **fires** as usual; over the **drawer** the pointer is the system arrow, a click goes to the drawer
  (it swallows the click, no shot) and the turret **keeps its last aim** (the camera look-ahead and the HUD reticle too: `Duel._shop_held_cursor`). A button pressed in the world and
  released over the drawer still releases the trigger. The wheel over the drawer scrolls it (no zoom).
- Opening the shop with the virtual cursor warps the OS pointer to where the reticle was (as every menu did); closing it captures again from the pointer's position and the leash pulls the cursor back
  inside the circle. In the **third-person camera (F2)** the pointer is free and visible (the arrow) while the drawer is open, a click on the world fires along the view, and the pointer does not turn the view.

### Dock HUD (shop-redesign, 2026-12-06)

[ADR 0058](../decisions/0058-match-ui-side-drawer-shop-dock-hud.md) (David's pick: direction B of the [step 1 mockups](../concepts/shop_redesign_2026-12-06/README.md)): the match HUD is a **corner dock**.
The bottom centre is free; the own-tank plates sit at the bottom left of the HUD frame (`hud/width`: the 16:9 band by default, the screen edges as an option, unchanged), the minimap at the
bottom right where it was. Code: [`TankCluster`](../../game/ui/tank_cluster.gd) (pure geometry `compute_layout`, canvas px), [`TopStrip`](../../game/ui/top_strip.gd), numbers in
`data/view/hud_layout.json` (`cluster`, `strip`, `economy`, `message`, `pause`), `hud.json` (`ability_ui.round_label`, `shop.drawer.bottom_px`), `minimap.json` (`max_px`). Tests: `test_dock_hud`,
`test_hud_layout`, `test_hud_round2_cluster`, `test_readability_hud`.

**Layout at 1920x1080** (margin 24 from the frame, the same 24 above the bottom):

| Plate | Where | What |
|---|---|---|
| Dock | bottom left, 440 x 102 | faction emblem (40 px) with the tank's short name under it; right of it the HP bar (30 px high, the number inside, a divider every 100 HP like the bars over the tanks), an info row (crew level and XP, the crew-pick marker "+2 [C]", shell kind and magazine "7/10"), the own stats row (F S R PEN DMG BNC km/h); the crew XP is the 2 px line on the dock's top edge |
| Tab | on the dock's top edge, 252 x 34 | gold (coin, number, newest gain "+10 depot") and tank XP ("45 XP") as two number cells; the "B: Shop" hint slip stands right of it on the same row; the Alt-only bounty slip above that |
| Q / E | right of the dock, 172 x 80 | two 60 px tiles with the key badge, each ability's name (14 px) under its tile; the status icons, the DEPLOY / AMBUSH tag and the refusal flash stand above this block |
| Item rail | left edge, above the tab, 60 x 368 | six slots top down (60 x 58): key badge top left, short name (up to two lines, 14 px), the count "x2" as its own badge top right, level pips bottom right, cooldown drain with seconds, ON / PASSIVE tags as before |
| HQ plates | the two top corners, 286 x 56 | own HQ left, enemy HQ right: label, HP number, the HP bar (as the old strip's side blocks) |
| Clock plate | top centre, 200 x 76 | clock and "Next wave m:ss" (kills target in a skirmish); the depot markers in a row under it; the message slot under that (`message.top_px` 146) |
| Minimap, feed | bottom right | the minimap box at `max_px` 280 (was 300); the event feed and the Alt panel stand above it as before |

**Area** (plates, % of a 1080p screen): dock 2.16, tab 0.41, Q / E 0.66, item rail 1.06 = **4.31 %** against today's bottom cluster 5.70 % (76 %); the mockup's B was 3.04 % with 11-12 px
text, the 14 px floor costs the difference. A duel without an economy has the dock and Q / E only (2.8 %).

**What moved**: the cluster's single bottom-centre plate is split into dock / tab / Q-E / rail; the items left the plate for a column on the left edge; gold left the strip under the items for the
tab; **tank XP** left the header pick slot for the tab (formats "TANK XP 45" -> "45 XP"); the **top strip** (one 743 px plate) is three plates: HQ plates in the corners and the clock alone
(`wave_text` stays "Next wave"); the "B: Shop" hint left the bottom centre for the tab's row; the crew menu (C) opens above the tab row, right of the rail; the shop drawer now runs down to
`bottom_px` 12; the pause menu's bottom safe band shrank (`pause.safe_bottom_px` 205 -> 60: the bottom centre is free).
**What was dropped**: the header texts "HP" (on the bar) and "ITEMS"; the full-width header row (its content moved into the info row); the emblem gap data; **item names were not shortened**
to four letters (the existing `short_names` stay, wrapped to two lines in the narrower Oswald numbers font so the 14 px floor holds). The B mockup's thin reload bar under the HP bar was **not added** (the ring at the reticle stays the one reload cue).
**Unchanged on purpose**: aim, reticle, reload ring, cursor readout, aim dot, leash ring; **Alt** (the plates over the tanks, the readout at the reticle and the Alt panel with its crew list and item bonuses,
the compact item-bonus block is piece (c), below)); the Q / E ability names stay on screen (the mockup hid them behind Alt).

**Text floor**: nothing a player must read is under **14 px at the 1080 base** (`test_every_text_of_the_hud_is_at_least_14_px_at_the_1080_base` reads every size from the data): stats row 15 -> 14,
ability names 14 (label font, then the condensed numbers font), item names 14, key badges 15 (was 13), count badge 15, strip sub line 14 (was 11), `round_label.min_size` 14 (was 11). The stat labels
(F S R PEN ...) and the item names are drawn in the condensed Oswald numbers font (faction themes' stencil label font is ~35 % wider); the numbers font got `line_trim_px` 2 so two-line item names fit.

**Edge arrows** keep clear of every plate: `Hud.hud_keepouts` = the dock, tab, Q / E, rail (`TankCluster.keepout_rects`), the minimap, the clock plate, both HQ plates and the depot row
(`TopStrip.keepouts`); tested at 1920x1080 and a 3440x1440 frame, arrows from the left edge included (the rail).

**Alt item bonuses (piece c, 2026-12-07).** The summed bonus of the stat items you carry (the old "ITEM BONUSES" section of the Alt panel) is now a **compact block at the left screen edge**,
standing above the item rail (12 px over its top edge, the rail's left edge) and growing upward, so it sits by the dock and never mid-screen or over the minimap
([`AltPanel.bonus_layout`](../../game/ui/alt_panel.gd), numbers in `hud_layout.json` `alt.bonus`). At 1920x1080 it is 200 px wide (24..224) and 34 + 18 per line high: one to seven lines, at most 160 px;
more than seven lines become six and a "+N more" line. Content: the short title "ITEMS" and one line per stat in the condensed numbers font at 14 px, the same texts as the shop's Items tab
("+60 HP", "+10 % HP", "reload -6 %"; `ShopModel.bonus_lines`). Nothing is drawn (no empty box) without stat items, in a duel, or with Alt released. It is a keepout of the edge arrows while it is up
(`Hud.hud_keepouts`). It clears the dock, tab, rail, the hint and bounty slips (right of the tab) and the open crew menu (above the tab, right of the rail; the crew menu starts 588 px down, the block ends at 528 px).
Not done: marking which slot gives each bonus. Everything else Alt shows is unchanged: the plates over the tanks, the readout at the reticle, the bounty slip, the crew skills list
(right, above the event feed, left of it; its `alt.title_size` 13 is below the 14 px floor, left as is) and the debug-only hit log in that panel.
Tests: `test_dock_hud` (left-edge zone, no overlap at 1920x1080 and 3440x1440 frame / edges, empty without items, 14 px floor, line cap), `test_shop_view` (the keepout).

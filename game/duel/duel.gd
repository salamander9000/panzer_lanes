class_name Duel
extends Node3D
## The Phase 1 duel scene: start panel -> a [Match] on `duel_arena` with the player's tank (seat 0) and a target (seat 1).
##
## This script only drives and shows the sim: a fixed-step accumulator calls `Match.step` at the data tick rate,
## the views interpolate between ticks, input becomes [TankCommand]s through [SeatController]s. No rules here.
##
## **Bot hook (roadmap 1.6):** `controllers` maps tank id -> [SeatController]. Every tick the duel calls
## `command_for(match, id)` on each (id order) and passes the non-null answers to `Match.step`. Seat 0 is a
## [PlayerController]; seat 1 is the opponent chosen in the start panel / pause menu ([Opponent]): an
## [IdleController] (still target) or a [BotController] (`easy` / `normal` / `hard`), created fresh for every match
## in [method _make_controllers]. F3 toggles the bot debug overlay in the HUD, F4 the hit box overlay ([HitboxOverlay]), F5 the fps readout ([PerfOverlay], `controls.json` `fps_key`; `--fps-overlay` starts with it on).
## **Frame budget (task perf-60fps):** a frame runs the ticks it owes only while they fit `duel.json` `max_sim_ms_per_frame` (and `max_steps_per_frame`), the first
## due tick always, the rest of the owed time is dropped ([StepBudget]): overload gives slow motion, not a frozen spiral.
##
## Command line (after `--`): `--autostart [--player=pz4g] [--tank=FAMILY (stock configuration; also in a match autostart)] [--target=tiger1] [--start=headon|flank] [--seed=N]
## [--map=duel_arena|front_01|lanes_01|lanes_02|lanes_03|skirmish_01] [--opponent=none|still|easy|normal|hard] [--loadout-player=configuration=ID[,gun=ID][,hull=ID][,ammo=ID] | full[,key=ID...]] [--loadout-target=...] [--botdebug] [--hitboxes] [--show-stats]
## [--mode=duel|match|skirmish] [--teams=1v1|2v2|3v3|5v5] [--waves=off|light|normal] [--tier=0|1|2] [--range=short|medium|long] [--scheme=a|b] [--camera=follow|third] [--zoom=0..1] [--demo] [--ff=N] [--pause]
## [--hp-bars=on|off] [--threat-cue=on|off] [--armour-outline=on|off] [--hit-log=on|off] [--abilities=on|off] [--bot-abilities=on|off] [--crew-level=N] [--crew-xp=on|off] [--pen-spread=on|off] [--use-ability=[b:]Q|E@tick]`.
## `--audio-profile=original|<profile of audio.json>` picks the sound set for this run (over the one saved by the Esc menu; an unknown or
## broken profile falls back to the whole original bank with a warning; see [AudioProfiles]). `--crew-voice=off|<voice set of crew_voice.json>` picks the
## crew voice set for this run (over the one saved by the Esc menu, never saved; a set that is not on this machine falls back to the default set or off; see
## [CrewVoice]); `--crew-voice-verbose` also logs the lines the cap held back.
## **The sandbox (roadmap 2.5):** one [SandboxSettings] ([member settings]) per session holds both seats' tank, loadout and crew and the
## switches (abilities, bot abilities, XP, pen spread). It starts from `duel.json` / `sandbox.json` ([method SandboxSettings.defaults]), the
## command line below edits it, the start panel and the pause menu edit it through the [SandboxPanel], and every match start turns it into
## the [MatchSetup] ([method SandboxSettings.apply_to_setup]; pen spread: [method SandboxSettings.apply_to_match]). `--crew-level` sets
## both seats. `--use-ability=Q@60` sends the player's Q at tick 60 (`b:` =
## the opponent's seat; a debug aid for screenshots and playtests, repeatable). `--loadout-*` with a `configuration` or
## `gun` replaces the tank's `data/view/duel.json` `default_loadouts` entry (configuration long_75 with the L/48 for the
## pz4g), so `gun=kwk37_l24` alone gives the stock configuration with it; a hull- or ammo-only arg is merged over the entry
## ([method SandboxSettings.set_loadout_arg]); the match composes the tank from it ([TankDef.compose]),
## so reticle, aim line, outline and range all use the equipped gun (muzzle = the composed barrel length).
## `--aim-at=x,z` fixes the aim point (and the HUD cursor) on a map point in follow camera, `--bloom-deg=N` gives the
## player's gun that much dispersion bloom after the start (screenshots; it decays as usual).
## **Look-study shots (view only, `tools/look_shots.sh`):** `--cam-focus=x,z` puts the follow camera on that sim-plane point instead of the own tank (no look-ahead; the
## game pitch / fov and the `--zoom=0..1` rectangles stay), `--cam-dist=M` replaces the fitted camera distance (a wider overview than zoom 1), `--no-hud` hides the whole UI layer,
## `--fog=off` (above) shows the whole map, `--look=NAME[+NAME2]` / env `PL_LOOK` merges look presets over `world.json` ([LookPresets], `data/view/look_presets/`).
## `--player-at=x,z[,heading_deg]` / `--target-at=...` put a tank somewhere else after the start (playtests and screenshots,
## e.g. a target behind a low wall; the turret follows the heading; not a rule, a placement like `--ff`). `--demo` drives toward the target (until `demo_gap_m`),
## aims at it and fires continuously; `--fog=on|off` forces the fog of war ([FogView], `data/view/fog.json`); `--fps-log` prints the frame rate
## and the fog's update cost once a second; `--ff=N` steps N ticks before the first frame (screenshots, playtests); `--pause` opens the pause menu at once.
## **Match mode (Phase 3 match core):** the start panel's Mode option (`Match`, offered for maps with lanes, HQs and depots: `lanes_03` (the default, first in `duel.json` `maps`: forest blocks, rock outcrops, front-line pillboxes), `lanes_02`, `lanes_01`,
## `front_01`) or `--mode=match` sets `MatchSetup.match_rules`: waves, structures, depots, the HQ gate, respawn and the match end run in the
## sim; the scene adds the [UnitViews] (wave vehicles), the [MatchHud] (clock, wave countdown, depots, HQ bars, respawn), the destroyed look of
## structures and depot colours ([MapView], [ObjectiveView]). A match starts at the HQs (`duel.json` `match_start`; `--start=` wins) with the
## chosen opponent on team 1 (its tank respawns too). The duel rules are off: a death is no LOSS, the banner comes with `match_ended`.
## `tools/shot.sh` / `godot --path . -- --autostart --mode=match --map=lanes_01 --ff=900 --opponent=none` shows a match after 30 s.
## **Skirmish (ADR 0043):** the start panel's Mode `Skirmish` or `--mode=skirmish` ([member _skirmish]): the match core without waves, structures, gold,
## shop or items (`rules/skirmish.json`), on the skirmish map (`duel.json` `skirmish.map`, `--map=` wins; start `hq`), Teams `NvN` (`--teams=`, default 2v2),
## the player (seat 0, his own tank and loadout) + bot allies vs bots that drive stock tanks of the chosen Tier (`--tier=N`, the Tier option of the panel;
## role-mixed, picked from the seed, [MatchTeams.make_skirmish_setup]). Tanks respawn after a fixed time; the first team to the kill score wins
## (`match_ended`, the HUD banner YOU WIN / YOU LOSE, R restarts); the top strip shows the score ([TopStrip]: kills, the target, the clock).
## **Engagement range (ADR 0043, 0045):** the start panel's Range option (every mode) or `--range=short|medium|long` ([member _range]) sets `MatchSetup.range_preset`:
## sight, every gun's range, the bots' distances and the ability distances scale in the sim (`rules/ranges.json`, [RangePresets]); every mode starts with
## `short` (the data's game scale, 50 m sight; `--range=` wins over the mode's default in every mode; medium / long are for comparison). The follow camera's default zoom follows the sight of
## the presets with `camera_fit` ([method CameraRig.set_sight]). A restart (R, the pause menu's Apply) keeps the preset.
## **Waves (ADR 0045):** Mode Match has a Waves option (`duel.json` `waves`, default `light`; `--waves=off|light|normal`, [member _waves]) = `MatchSetup.waves`: `off` = no waves
## (tanks, depots, bunkers and the HQ only), `light` = a few vehicles per lane every 50 s, `normal` = the full stream (`rules/match.json` `wave_profiles`). `--waves=` only applies to Mode Match (the duel and a skirmish have no waves option and ignore it). The match defaults
## are Teams 3v3, Map lanes_03, Waves light, Range short.
## **Teams (B127):** Mode Match has a Teams option (`duel.json` `teams`, default `3v3`; `--teams=1v1|3v3|5v5`): the player is seat 0 on team 0, seat 1 is
## the opponent pick on the other side, the other seats take their side's tier 0 tanks ([MatchTeams], [MatchSeats]); every seat but the player's is a
## [MatchBotController] at the Opponent's level (`still`: idle tanks; `none`: a one-seat match, Teams ignored). 1v1 uses a match bot too.
## **Economy (ADR 0036):** in match mode the HUD adds the gold counter (in the tank cluster, ADR 0048; [EconomyHud] keeps the wave-gold popups, the shop hint and the toasts), the item slots of the tank cluster ([TankCluster], keys 1-6) and the HQ shop ([ShopPanel],
## B anywhere: at the HQ it buys, away from it the drawer is view only (the panel follows the tank live); Esc or B or dying closes it. **The fight stays playable:** WASD drives,
## the item keys and Q / E work, the mouse is free (the system pointer) and while it is over the world (left of the drawer) it aims and a click fires
## as usual, over the drawer it clicks the drawer and the turret keeps its last aim ([member _shop_held_cursor]); the aim leash is off while the drawer is open). Clicks
## and keys become one shop action / item use in the next tick's [TankCommand] ([PlayerController.queue_shop], `queue_item`). `equipped` (a bought
## tank or gun) sets the tank's [TankView] up again. `--tank=<family>` starts the player in that family's stock configuration (match autostart),
## `--open-shop[=0|1|2]` opens the shop (and its tab) after the start (screenshots; with `--player-at=` away from the HQ it opens view only). `--open-crew-menu[=N]` turns crew XP on, gives the player's
## crew N levels' worth of XP (default 1), steps once and opens the crew menu (screenshots).
## **Perf tool hooks (task perf-60fps, `tools/perf_match.sh --desktop`):** `--perf-autoplay` gives seat 0 a [MatchBotController] too (match mode only: the
## match plays itself, the camera and HUD still follow seat 0); [member perf_probe] (set by `tools/perf_match_game.gd` before the scene enters the tree)
## gets `frame_begin / mark / frame_end` calls around the sim steps and the render and is the `profiler` of the match and the bots, and `match_started(match)`
## once the match is built (before `--ff`). In a skirmish (`--mode=skirmish`) `--perf-autoplay` works too: seat 0 gets the bot that plays a skirmish seat. Nothing else changes.
## **Maps:** the start panel's Map option (`duel.json` `maps`) picks the map, `--map=<id>` does the same from the command line (the
## `--start=` default is then that map's `default_start`). Opponent `none` builds a one-seat match (nobody to shoot at). The minimap
## ([Minimap], key `controls.json` `minimap_key`) and the follow camera's map bounds belong to the map.

enum Phase { START, PLAYING, PAUSED }


var _db: DataDB = DataDB.new()
var _cfg: Dictionary = {}
var _sim_rules: SimRules = null   # built once in _ready from the data (map defaults); the match builds its own
var _phase: Phase = Phase.START
var _tick_dt: float = 1.0 / 30.0
var _tick_hz: float = 30.0
var _accumulator: float = 0.0

## The sandbox choices of the session (tanks, loadouts, crews, switches); the panels edit it in place.
var settings: SandboxSettings = null
var _start_name: String = ""
var _start_arg: bool = false      # --start= given: it wins over the map's default start
var _map_id: String = ""
var _maps: Array[Dictionary] = []   # MapMath.map_choices of duel.json
var _opponent: String = "normal"
var _teams: String = "3v3"        # Mode Match: Teams (`NvN`, MatchTeams); 1v1 = one seat per team
var _waves: String = "normal"     # Mode Match: the waves profile of the next match (start panel Waves option, --waves=, `duel.json` `default_waves`)
var _depot_start: int = -1        # --hold-depots=0|1: that team holds every depot from tick 0 (MatchSetup.depot_start; review aid)
var _waves_arg: String = ""       # --waves= given: it is the start panel's entry
var _skirmish: bool = false       # Mode: Skirmish (start panel / --mode=skirmish): MatchSetup.skirmish, no lanes match
var _range: String = RangePresets.DEFAULT   # the engagement-range preset of the next match (start panel Range option, --range=)
var _range_arg: String = ""       # --range= given: it is the start panel's entry in every mode
var _tier: int = 2                # Mode Skirmish: the tier of the bots' tanks (`duel.json` `skirmish.default_tier`, --tier=N)
var _map_arg: bool = false        # --map= given: it wins over the map a mode picks
var _teams_arg: bool = false      # --teams= given: it wins over the default of the mode
var _match_mode: bool = false     # Mode: Match (start panel / --mode=match); the next match gets MatchSetup.match_rules
var _place_arg: Dictionary = {}   # tank id -> Vector3(x, z, heading_deg) from --player-at / --target-at
var _seed_arg: int = -1
var _reverse_override: int = -1
var _demo: bool = false
var _fast_forward: int = 0
var _break_scenery_arg: String = ""   # --break-scenery=all|trees|walls|houses|id,id: breaks those destructible obstacles at the start (look shots; debug only)
var _open_pause: bool = false
var _bloom_arg_deg: float = 0.0   # --bloom-deg=N: the player's dispersion bloom after the start, for screenshots
var _no_hud: bool = false                # --no-hud: the whole UI layer (HUD, minimap, readouts, panels) hidden, for clean look shots
var _aim_at_arg: Vector2 = Vector2.INF   # --aim-at=x,z: the aim point (and the HUD cursor) fixed there, for screenshots
var _scripted_abilities: Array[Dictionary] = []   # --use-ability: {seat, slot, tick}
var _cli_problems: PackedStringArray = PackedStringArray()   # bad command-line values, shown by _ready
var _audio_profile_arg: String = ""        # --audio-profile=<name>; only meaningful when _audio_profile_arg_given
var _audio_profile_arg_given: bool = false
var _audio_profile: String = AudioProfiles.ORIGINAL   # the sound set in effect (after a fallback: "original")
var _crew_voice_arg: String = ""           # --crew-voice=<set id>; only meaningful when _crew_voice_arg_given
var _crew_voice_arg_given: bool = false
var _voice_sets: Array[Dictionary] = []    # the crew voice sets on this machine (CrewVoiceBanks.discover); "off" first
var _crew_voice_id: String = CrewVoiceBanks.OFF   # the voice set in effect
var _view_seed: int = 0   # the seed of the view-side RNGs of this match (effects, audio)

var _match: Match = null
var _player_id: int = 0
var controllers: Dictionary[int, SeatController] = {}
var _player: PlayerController = PlayerController.new()
var _views: Array[TankView] = []
var _world_root: Node3D = null
var _fx: FxView = null
var _audio: DuelAudio = null
var _crew_voice: CrewVoice = null
var _audio_levels: Dictionary = {}   # bus id -> dB of the Settings sliders (AudioMix); loaded at start, saved on every change
var _outline: ArmourOutline = null
var _sight: SightView = null
var _smoke: SmokeView = null
var _shimmer_on: bool = false   # the ambush shimmer of the own tank, as last set
var _ring: SightRing = null
var _fog: FogView = null   # the fog of war (fog.json): darkens what the team does not see
var _fog_arg: int = -1     # --fog=on|off: 1 / 0, -1 = the data's `enabled`
var _fps_log: bool = "--fps-log" in OS.get_cmdline_user_args()   # prints fps and the fog update cost once a second
## Perf tool hook (see the header): an object with `frame_begin(delta, tick)`, `mark(name)`, `frame_end(steps)`; null in the game.
var perf_probe: Object = null
var _fps_overlay: PerfOverlay = PerfOverlay.new()   # F5 (`controls.json` `fps_key`): fps, 1 % low, sim ms per frame
## Milliseconds the last frame's sim ticks took (the fps overlay shows it).
var sim_ms_frame: float = 0.0
var _perf_autoplay: bool = "--perf-autoplay" in OS.get_cmdline_user_args()   # seat 0 is a match bot too (perf runs)
var _fps_acc: float = 0.0
var _units: UnitViews = null          # match mode: the wave vehicles
var _map_view: MapView = null         # match mode: structures (destroyed look, team colour) and depot rings
var _wrecks_root: Node3D = null       # match mode: the wrecks of tanks that stood up again (their old hull frames)
var _parked: Dictionary = {}          # tank id -> Array[Node3D]: those wrecks, oldest first (each expires on its own)
var _depot_seen: Dictionary = {}      # depot id -> [owner, progress, locked, gates_alive] last given to the ObjectiveView
var _econ_hud: EconomyHud = EconomyHud.new()   # match mode: wave-gold popups, shop hint, tier notice, shop toasts (the gold counter is in the cluster)
var _shop: ShopPanel = ShopPanel.new()         # match mode: the HQ shop (B)
var _tank_arg: String = ""                     # --tank=: the player's family in stock configuration
var _loadout_player_arg: Dictionary = {}       # --loadout-player=, applied after --tank= ([method MatchPick.apply_cli_player])
var _open_shop_arg: int = -1                   # --open-shop[=tab]: open the shop after the start (screenshots)
var _shop_pointer_over: bool = false           # the free pointer is over the open shop drawer (not the world beside it)
var _shop_held_cursor: Vector2 = Vector2.INF   # the aim cursor of the world side, kept while the pointer is over the drawer
var _open_crew_arg: int = 0                    # --open-crew-menu[=levels]: grant XP and open the crew menu after the start (screenshots)
var _forward: ForwardMarker = null   # the chevron ahead of the own tank's nose, a child of its hull_root
var _hitboxes: HitboxOverlay = null   # F4: the sim's hit boxes over the drawn tanks (B067)
var _hitboxes_on: bool = false        # kept across matches
var _outline_acc: float = 0.0
var _outline_mat: StandardMaterial3D = null   # the optional far-zoom model outline (models.json `outline`), one for all tanks
var _outline_on: bool = false
## Where the view switches of the Esc menu are saved (a seam for tests; [member UserSettings.PATH] in the game).
var user_settings_path: String = UserSettings.PATH
var _hit_log_on: bool = UserSettings.DEFAULT_HIT_LOG   # the hit log in the Alt panel (debug; Settings page, saved; --hit-log= for one run)
var _armour_outline_on: bool = UserSettings.DEFAULT_ARMOUR_OUTLINE   # the coloured hull outline (Esc menu, saved; --armour-outline= for one run)
var _hp_bars_on: bool = UserSettings.DEFAULT_HP_BARS                 # the HP bars over the tanks (Esc menu, saved; --hp-bars= for one run)

var _cam: CameraRig = CameraRig.new()
var _hud: Hud = Hud.new()
var _aim_outline: AimOutline = null   # the red contour of the aimed target (ADR 0048); made with the world, driven by `Hud.aimed_target_changed`
var _match_hud: MatchHud = MatchHud.new()
var _minimap: Minimap = Minimap.new()
var _start_panel: StartPanel = StartPanel.new()
var _pause_menu: PauseMenu = PauseMenu.new()
var _ui: CanvasLayer = CanvasLayer.new()
var _error_label: Label = null

var _precise_held: bool = false
## What the follow camera's default zoom fits now (m): the own tank's sight, or while its artillery gun is deployed the gun's reach ([method CameraMath.fit_reach_m]).
var _cam_reach_m: float = 0.0
var _tp_yaw: float = 0.0
var _cursor_ground: Vector2 = Vector2.INF
## Screen position the camera and the aim use instead of the mouse (`Vector2.INF` = the real mouse). A seam for tests
## (a headless window has no mouse).
var cursor_override: Vector2 = Vector2.INF
var _cursor_dot: Image = null
## The aim leash (ADR 0048, [AimLeash]): [member _leash_on] = the Esc menu setting (kept in user://settings.cfg), [member _virtual_on] = the mouse is
## captured and the virtual cursor [member _aim_leash] is the aim cursor, [member _leashed] = the leashed cursor of this frame (`Vector2.INF` = none).
var _aim_leash: AimLeash = AimLeash.new()
var _leash_cfg: Dictionary = {}
var _leash_on: bool = true
var _virtual_on: bool = false
var _leashed: Vector2 = Vector2.INF
## `--leash-debug`: prints the virtual cursor, the aim point and its distance to the tank whenever the cursor moved.
var _leash_debug: bool = "--leash-debug" in OS.get_cmdline_user_args()
var _leash_debug_last: Vector2 = Vector2.INF
var _virtual_was: bool = false
## `--mouse-debug` (user arg, after `--`): prints mouse position, mouse mode and aim point once a second.
var _mouse_debug: bool = "--mouse-debug" in OS.get_cmdline_user_args()
var _mouse_debug_acc: float = 0.0


func _ready() -> void:
	var errors := _db.load_dir("res://data")
	if not errors.is_empty():
		_show_error("Data problems:\n" + "\n".join(errors))
		return
	for n in ["duel", "camera", "controls", "world", "hud", "effects", "audio", "models", "sandbox", "fog", "minimap", "perf"]:
		if not _db.has_view(n):
			_show_error("data/view/%s.json is missing" % n)
			return
		_cfg[n] = _db.view(n)
	_cfg["world"] = LookPresets.apply(_cfg["world"])   # `--look=` / `PL_LOOK`: a look preset merged over world.json (view only)
	Engine.max_fps = int(_cfg["duel"]["max_fps"])   # 0 = uncapped; V-Sync (project default) follows the display
	_tick_hz = float(_db.rules("sim")["tick_hz"])
	_tick_dt = 1.0 / _tick_hz
	_apply_light()
	add_child(_cam)
	_cam.setup(_cfg["camera"], _cfg["effects"]["shake"])
	add_child(_ui)
	_fps_overlay.setup(_cfg["perf"]["overlay"])
	_hud.setup(_db, _cfg["hud"], _cfg["world"]["tank"], _cfg["controls"]["abilities"]["keys"], _cfg["controls"]["item_keys"],
		str(_cfg["controls"]["crew_menu_key"]), _cfg["controls"]["abilities"]["pick_keys"])
	_hud.crew_card_clicked.connect(func(i: int) -> void: _player.queue_pick(i))
	_leash_cfg = _cfg["controls"]["aim_leash"]
	_leash_on = UserSettings.read_bool("controls", "aim_leash", bool(_leash_cfg["enabled_default"]))
	_aim_leash.max_event_px = float(_leash_cfg["max_event_px"])
	_aim_leash.inset_m = float(_leash_cfg["inset_m"])
	_hud.crew_menu.closed.connect(_apply_mouse_mode)   # the last pick was taken: the menu closed itself, the mouse follows
	_hud.item_slot_clicked.connect(func(slot: int) -> void: _player.queue_item(slot))
	_ui.add_child(_hud)
	_hud.aimed_target_changed.connect(_on_aimed_target_changed)
	_match_hud.setup(_cfg["hud"], _cfg["world"]["map"]["objective"]["team_colors"])
	_match_hud.toast_requested.connect(_hud.show_toast)
	_ui.add_child(_match_hud)   # over the HUD: its respawn line and HQ bars; the end banner is the HUD's
	_econ_hud.setup(_db, _cfg["hud"], str(_cfg["controls"]["shop_key"]))
	_econ_hud.toast_requested.connect(_hud.show_toast)
	_ui.add_child(_econ_hud)
	_minimap.visible = false
	_minimap.placed.connect(_hud.place_above_minimap)
	_ui.add_child(_minimap)   # before the start panel and the pause menu: they draw over it
	_shop.setup(_db, _cfg["hud"])
	_shop.action_requested.connect(func(action: String, kind: String, id: String, slot: int) -> void:
		_player.queue_shop(action, kind, id, slot))
	_shop.close_requested.connect(_close_shop)
	_ui.add_child(_shop)
	settings = SandboxSettings.defaults(_db)   # duel.json tanks and loadouts, sandbox.json switches and crew level
	_player.scheme_b_tune = _cfg["controls"]["scheme_b"]
	var duel_cfg: Dictionary = _cfg["duel"]
	_start_name = duel_cfg["default_start"]
	_map_id = String(duel_cfg["default_map"])
	_maps = MapMath.map_choices(duel_cfg, _map_id, _start_name)
	_opponent = String(duel_cfg["default_opponent"])
	_match_mode = String(duel_cfg["default_mode"]) == "match"
	_skirmish = String(duel_cfg["default_mode"]) == "skirmish"
	_teams = String(duel_cfg.get("default_teams", "3v3"))
	_waves = String(duel_cfg.get("default_waves", "normal"))
	var skirmish_cfg: Dictionary = duel_cfg.get("skirmish", {})
	_tier = int(skirmish_cfg.get("default_tier", _tier))
	_load_view_settings()   # the saved switches first: the command line (below) overrides them for this run
	var autostart := _parse_args(OS.get_cmdline_user_args())
	_select_audio_profile()
	_select_crew_voice()
	if _range_arg == "":   # the preset follows the final mode (--mode= came with the other arguments); `--range=` wins in every mode (ADR 0045)
		_range = RangePresets.default_for(_db, "skirmish" if _skirmish else ("match" if _match_mode else "duel"))
	if _skirmish and not skirmish_cfg.is_empty():   # the Mode picks its map and Teams default unless the command line named them
		if not _map_arg:
			_map_id = String(skirmish_cfg["map"])
		if not _teams_arg:
			_teams = String(skirmish_cfg["default_teams"])
	if not _db.has_map(_map_id):
		_cli_problems.append("unknown map '%s'" % _map_id)
	elif not _start_arg:
		_start_name = String(MapMath.choice_of(_maps, _map_id).get("default_start", _start_name))
	if not _cli_problems.is_empty():
		_show_error("Command line problems: " + ", ".join(_cli_problems))
		return
	_sim_rules = SimRules.from_dicts(_db.rules("sim"), _db.rules("armour"))   # once: the start panel's map and every later use
	var map_def := MapDef.from_dict(_map_id, _db.map(_map_id), _sim_rules)
	_start_panel.match_start = String(duel_cfg["match_start"])   # the Teams sizes a map can host (its HQ places per team)
	_start_panel.skirmish_cfg = skirmish_cfg
	_start_panel.skirmish_tier = _tier
	_start_panel.range_override = _range_arg
	_start_panel.waves_choices = duel_cfg.get("waves", [])
	_start_panel.default_waves = _waves_arg if _waves_arg != "" else _waves
	_start_panel.setup(_db, map_def.start_names(), settings.player.tank_id, settings.bot.tank_id, _start_name, _opponent,
		_cfg["hud"]["menu"], settings, _cfg["controls"]["abilities"], _maps, _map_id,
		"skirmish" if _skirmish else ("match" if _match_mode else "duel"), _cfg["duel"].get("teams", []), _teams)
	_start_panel.start_requested.connect(_on_start_requested)
	_ui.add_child(_start_panel)
	_pause_menu.setup(_cfg["hud"]["menu"], _db, settings)
	_pause_menu.visible = false
	_pause_menu.resume_requested.connect(_resume)
	_pause_menu.restart_requested.connect(_restart)
	_pause_menu.apply_requested.connect(_restart)   # the panel already edited `settings`; a restart builds the new match from it
	_pause_menu.scheme_changed.connect(func(i: int) -> void: _set_scheme(i as PlayerController.Scheme))
	_pause_menu.camera_changed.connect(func(i: int) -> void: _set_camera_mode(i as CameraRig.Mode))
	_pause_menu.reverse_inverted_changed.connect(_on_reverse_changed)
	_pause_menu.hp_bars_changed.connect(func(on: bool) -> void: _set_hp_bars(on, true))
	_pause_menu.threat_cue_changed.connect(func(on: bool) -> void: _set_threat_cue(on, true))
	_pause_menu.armour_outline_changed.connect(func(on: bool) -> void: _set_armour_outline(on, true))
	_pause_menu.hit_log_changed.connect(func(on: bool) -> void: _set_hit_log(on, true))
	_pause_menu.aim_leash_changed.connect(_on_aim_leash_changed)
	_pause_menu.audio_profile_changed.connect(_on_audio_profile_changed)
	_pause_menu.crew_voice_changed.connect(_on_crew_voice_changed)
	_pause_menu.audio_level_changed.connect(_on_audio_level_changed)
	_pause_menu.audio_level_preview_requested.connect(func(id: String) -> void:
		var mix: Dictionary = _cfg["audio"].get("mix", {})
		if not mix.is_empty() and AudioMix.preview_cue(mix, id) == AudioMix.PREVIEW_VOICE:
			if _crew_voice != null:
				_crew_voice.preview()
		elif _audio != null:
			_audio.preview(id))
	_pause_menu.opponent_changed.connect(_on_opponent_changed)
	_pause_menu.back_requested.connect(_back_to_start)
	_pause_menu.quit_requested.connect(func() -> void: get_tree().quit())
	_ui.add_child(_pause_menu)
	_ui.add_child(_fps_overlay)   # last: over the start panel and the menus
	if "--fps-overlay" in OS.get_cmdline_user_args():
		_fps_overlay.set_on(true)
	_ui.visible = not _no_hud   # `--no-hud`: no HUD, minimap, readouts or panels in the picture
	if autostart:
		if _tank_arg != "" and _match_mode:   # the start panel's setup puts a match back on a tier 0 tank: `--tank=` (a higher tier, e.g. brummbaer) wins for this run, with its `--loadout-player=` (B302)
			MatchPick.apply_cli_player(_db, settings.player, _tank_arg, _loadout_player_arg)
		_start_match()
	else:
		_show_start_panel()


## Logs [param text] and shows it on screen on its own canvas layer over the start panel and the HUD (one label, replaced by the
## next error), so a failed start is never silent.
func _show_error(text: String) -> void:
	push_error(text)
	if _error_label == null:
		var layer := CanvasLayer.new()
		layer.layer = 100
		add_child(layer)
		_error_label = Label.new()
		_error_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
		_error_label.offset_top = 12.0
		_error_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_error_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_error_label.add_theme_font_size_override("font_size", 22)
		_error_label.add_theme_color_override("font_color", Color(1.0, 0.45, 0.4))
		_error_label.add_theme_color_override("font_outline_color", Color.BLACK)
		_error_label.add_theme_constant_override("outline_size", 6)
		layer.add_child(_error_label)
	_error_label.text = text


func _apply_light() -> void:
	WorldLight.apply($Sun, ($WorldEnvironment as WorldEnvironment).environment, _cfg["world"]["light"])


## Reads the user arguments [param args] (`OS.get_cmdline_user_args()`); returns true for `--autostart`.
func _parse_args(args: PackedStringArray) -> bool:
	var autostart := false
	var loadout_player_arg: Dictionary = {}   # --loadout-*: applied after the loop, once the tanks are known
	var loadout_target_arg: Dictionary = {}
	for arg in args:
		if arg == "--autostart":
			autostart = true
		elif arg.begins_with("--audio-profile="):
			_audio_profile_arg = arg.substr(16)
			_audio_profile_arg_given = true
		elif arg == "--audio-profile":   # no value: an empty name, a warning and the original bank
			_audio_profile_arg = ""
			_audio_profile_arg_given = true
		elif arg.begins_with("--crew-voice="):
			_crew_voice_arg = arg.substr(13)
			_crew_voice_arg_given = true
		elif arg == "--demo":
			_demo = true
		elif arg == "--botdebug":
			_hud.bot_debug = true
		elif arg.begins_with("--fog="):
			_fog_arg = 1 if parse_on_off(arg.substr(6), true) else 0
		elif arg == "--hitboxes":
			_hitboxes_on = true
		elif arg == "--show-stats":
			_hud.stats_forced = true   # the ALT stats cards stay on (screenshots)
		elif arg.begins_with("--opponent="):
			_opponent = arg.substr(11)
		elif arg.begins_with("--teams="):
			if MatchTeams.is_known(_cfg["duel"], arg.substr(8)):
				_teams = arg.substr(8)
				_teams_arg = true
			else:
				_cli_problems.append("unknown teams '%s' (%s)" % [arg.substr(8), " / ".join(MatchTeams.ids(_cfg["duel"]))])
		elif arg.begins_with("--mode="):
			if arg.substr(7) in ["duel", "match", "skirmish"]:
				_match_mode = arg.substr(7) == "match"
				_skirmish = arg.substr(7) == "skirmish"
			else:
				_cli_problems.append("unknown mode '%s' (duel, match or skirmish)" % arg.substr(7))
		elif arg.begins_with("--hold-depots="):
			_depot_start = int(arg.substr(14)) if arg.substr(14) in ["0", "1"] else -1
		elif arg.begins_with("--waves="):
			if MatchRules.wave_profile_ids(_db.rules("match")).has(arg.substr(8)):
				_waves_arg = arg.substr(8)
				_waves = _waves_arg
			else:
				_cli_problems.append("unknown waves '%s' (%s)" % [arg.substr(8), " / ".join(MatchRules.wave_profile_ids(_db.rules("match")))])
		elif arg.begins_with("--range="):
			if RangePresets.has(_db, arg.substr(8)):
				_range_arg = arg.substr(8)
				_range = _range_arg
			else:
				_cli_problems.append("unknown range '%s' (%s)" % [arg.substr(8), " / ".join(RangePresets.ids(_db))])
		elif arg.begins_with("--tier="):
			if arg.substr(7).is_valid_int() and int(arg.substr(7)) >= 0 and int(arg.substr(7)) <= 5:
				_tier = int(arg.substr(7))
			else:
				_cli_problems.append("unknown tier '%s' (0 to 5)" % arg.substr(7))
		elif arg.begins_with("--loadout-player="):
			loadout_player_arg = _parse_loadout(arg.substr(17))
		elif arg.begins_with("--loadout-target="):
			loadout_target_arg = _parse_loadout(arg.substr(17))
		elif arg.begins_with("--player-at="):
			_place_arg[0] = _parse_place(arg.substr(12))
		elif arg.begins_with("--target-at="):
			_place_arg[1] = _parse_place(arg.substr(12))
		elif arg.begins_with("--hp-bars="):
			_set_hp_bars(parse_on_off(arg.substr(10), _hp_bars_on), false)
		elif arg.begins_with("--threat-cue="):
			_set_threat_cue(parse_on_off(arg.substr(13), _hud.threat_cue_on), false)
		elif arg.begins_with("--hit-log="):
			_set_hit_log(parse_on_off(arg.substr(10), _hit_log_on), false)
		elif arg.begins_with("--armour-outline="):
			_set_armour_outline(parse_on_off(arg.substr(17), _armour_outline_on), false)
		elif arg.begins_with("--bloom-deg="):
			_bloom_arg_deg = float(arg.substr(12))
		elif arg.begins_with("--aim-at="):
			var aim := _parse_place(arg.substr(9))
			if not is_nan(aim.x):
				_aim_at_arg = Vector2(aim.x, aim.y)
		elif arg == "--pause":
			_open_pause = true
		elif arg.begins_with("--abilities="):
			settings.abilities_enabled = parse_on_off(arg.substr(12), settings.abilities_enabled)
		elif arg.begins_with("--bot-abilities="):
			settings.bot_abilities = parse_on_off(arg.substr(16), settings.bot_abilities)
		elif arg.begins_with("--crew-xp="):
			settings.crew_xp = parse_on_off(arg.substr(10), settings.crew_xp)
		elif arg.begins_with("--pen-spread="):
			settings.pen_spread = parse_on_off(arg.substr(13), settings.pen_spread)
		elif arg.begins_with("--crew-level="):
			SandboxSettings.set_level(_db, settings.player, int(arg.substr(13)))
			SandboxSettings.set_level(_db, settings.bot, int(arg.substr(13)))
		elif arg.begins_with("--use-ability="):
			var s := _parse_use_ability(arg.substr(14))
			if not s.is_empty():
				_scripted_abilities.append(s)
		elif arg.begins_with("--ff="):
			_fast_forward = int(arg.substr(5))
		elif arg.begins_with("--break-scenery="):
			_break_scenery_arg = arg.substr(16)
		elif arg.begins_with("--tank="):
			_tank_arg = arg.substr(7)
		elif arg == "--open-shop" or arg.begins_with("--open-shop="):
			_open_shop_arg = int(arg.substr(12)) if arg.length() > 12 else 0
		elif arg.begins_with("--aim-leash="):
			_leash_on = parse_on_off(arg.substr(12), _leash_on)   # this run only (not stored)
		elif arg == "--open-crew-menu" or arg.begins_with("--open-crew-menu="):
			_open_crew_arg = maxi(int(arg.substr(17)) if arg.length() > 17 else 1, 1)
			settings.crew_xp = true
		elif arg.begins_with("--player="):
			_set_cli_tank(settings.player, arg.substr(9))
		elif arg.begins_with("--target="):
			_set_cli_tank(settings.bot, arg.substr(9))
		elif arg.begins_with("--start="):
			_start_name = arg.substr(8)
			_start_arg = true
		elif arg.begins_with("--map="):
			_map_id = arg.substr(6)
			_map_arg = true
		elif arg.begins_with("--seed="):
			_seed_arg = int(arg.substr(7))
		elif arg.begins_with("--scheme="):
			_player.scheme = PlayerController.Scheme.B if arg.substr(9).to_lower() == "b" else PlayerController.Scheme.A
		elif arg.begins_with("--zoom="):
			_cam.zoom = clampf(float(arg.substr(7)), 0.0, 1.0)
		elif arg.begins_with("--cam-focus="):
			var cf := arg.substr(12).split(",")
			if cf.size() == 2 and cf[0].is_valid_float() and cf[1].is_valid_float():
				_cam.focus_override = Vector2(float(cf[0]), float(cf[1]))
			else:
				_cli_problems.append("--cam-focus needs X,Z")
		elif arg.begins_with("--cam-dist="):
			_cam.distance_override_m = maxf(float(arg.substr(11)), 0.0)
		elif arg == "--no-hud":
			_no_hud = true
		elif arg.begins_with("--camera="):
			_cam.mode = CameraRig.Mode.THIRD_PERSON if arg.substr(9).begins_with("t") else CameraRig.Mode.FOLLOW
	_loadout_player_arg = loadout_player_arg
	_cli_problems.append_array(MatchPick.apply_cli_player(_db, settings.player, _tank_arg, loadout_player_arg))   # `--tank=` first, then the loadout over it (B302)
	if not loadout_target_arg.is_empty():
		for problem in SandboxSettings.set_loadout_arg(_db, settings.bot, loadout_target_arg):
			_cli_problems.append("--loadout-target: %s" % problem)
	return autostart


## Picks the sound set once at start: `--audio-profile=` wins, else the one saved by the Esc menu, else the original bank. Never fatal:
## an unknown or broken profile warns and gives the whole original bank ([AudioProfiles]).
func _select_audio_profile() -> void:
	var requested := _audio_profile_arg if _audio_profile_arg_given else \
		UserSettings.read_string("audio", "profile", AudioProfiles.ORIGINAL, user_settings_path)
	_apply_audio_profile(requested)
	var mix: Dictionary = _cfg["audio"].get("mix", {})
	if not mix.is_empty():   # the saved slider levels (clamped and snapped to the data range)
		_audio_levels = AudioMix.load_levels(mix, user_settings_path)


## Picks the crew voice set once at start: `--crew-voice=` wins (not saved), else the one saved by the Esc menu, else `crew_voice.json`'s
## `default_set`; a set that is not on this machine (no readable bank) falls back to the default set, then to off.
func _select_crew_voice() -> void:
	if not _db.has_view("crew_voice"):
		return
	var voice_cfg: Dictionary = _db.view("crew_voice")
	_voice_sets = CrewVoiceBanks.discover(voice_cfg)
	var default_id := String(voice_cfg["default_set"])
	var requested := _crew_voice_arg if _crew_voice_arg_given else \
		UserSettings.read_string("audio", "crew_voice", default_id, user_settings_path)
	_crew_voice_id = CrewVoiceBanks.resolve_set(_voice_sets, requested, default_id)
	print("duel: Crew voice set: %s (requested '%s', on this machine: %s)" % [_crew_voice_id, requested, ", ".join(CrewVoiceBanks.set_ids(_voice_sets))])


## The Esc menu's crew voices: applied at once and saved.
func _on_crew_voice_changed(requested: String) -> void:
	_crew_voice_id = CrewVoiceBanks.resolve_set(_voice_sets, requested, String(_db.view("crew_voice")["default_set"]))
	UserSettings.write_string("audio", "crew_voice", requested, user_settings_path)
	if _crew_voice != null:
		_crew_voice.set_voice_set(_crew_voice_id)
	_pause_menu.sync_crew_voice(_crew_voice_id)


## The crew voice node of the running match (view only; none without `view/crew_voice.json`). Lives in the world root, so a new match drops it.
func _make_crew_voice() -> void:
	_crew_voice = null
	if not _db.has_view("crew_voice"):
		return
	_crew_voice = CrewVoice.new()
	_crew_voice.verbose = "--crew-voice-verbose" in OS.get_cmdline_user_args()
	_world_root.add_child(_crew_voice)
	_crew_voice.setup(_match, _db, _db.view("crew_voice"), _voice_sets, _crew_voice_id, _cfg["audio"].get("mix", {}), _player_id, _view_seed)


## Resolves [param requested] into `_cfg["audio"]` and the effective `_audio_profile`; prints the result.
func _apply_audio_profile(requested: String) -> void:
	var selected := AudioProfiles.resolve(_db.view("audio"), requested)
	_cfg["audio"] = selected["config"]
	_audio_profile = selected["name"]
	if selected["warning"] != "":
		push_warning(String(selected["warning"]))
	print("duel: Audio profile: %s (requested '%s')" % [_audio_profile, requested])


## The Esc menu's sound set: applied at once (the audio of the running match is rebuilt with the new bank) and saved.
func _on_audio_profile_changed(requested: String) -> void:
	_apply_audio_profile(requested)
	UserSettings.write_string("audio", "profile", requested, user_settings_path)
	if _audio != null and _match != null:
		_audio.clear()
		_audio.queue_free()
		_make_audio()
	_pause_menu.sync_audio_profile(_audio_profile)


## A volume slider of the Esc menu moved: applied to its bus at once and saved (`audio/<id>_db`).
func _on_audio_level_changed(id: String, db: float) -> void:
	var mix: Dictionary = _cfg["audio"].get("mix", {})
	if mix.is_empty():
		return
	_audio_levels[id] = AudioMix.snap_db(mix, db)
	AudioMix.apply_levels(mix, _audio_levels)
	UserSettings.write_float("audio", AudioMix.level_key(id), float(_audio_levels[id]), user_settings_path)


## A fresh [DuelAudio] for the running match from `_cfg["audio"]`; the buses and the saved slider levels are in place first.
func _make_audio() -> void:
	var mix: Dictionary = _cfg["audio"].get("mix", {})
	if not mix.is_empty():
		AudioMix.setup_buses(mix)
		AudioMix.apply_levels(mix, _audio_levels)
	_audio = DuelAudio.new()
	_world_root.add_child(_audio)
	_audio.setup(_match, _db, _cfg["audio"], _player_id, _view_seed)


## `--player` / `--target`: picks the tank of [param seat] (an unknown id is a command-line problem, shown at start).
func _set_cli_tank(seat: SandboxSettings.Seat, tank_id: String) -> void:
	if _db.has_tank(tank_id):
		SandboxSettings.set_tank(_db, seat, tank_id)
	else:
		_cli_problems.append("unknown tank '%s'" % tank_id)


## "on" / "off" (also true / false, 1 / 0, yes / no) -> bool; anything else gives [param fallback].
static func parse_on_off(text: String, fallback: bool) -> bool:
	match text.to_lower():
		"on", "true", "1", "yes":
			return true
		"off", "false", "0", "no":
			return false
	return fallback


## `--use-ability` value "Q@60" / "b:E@30" -> {seat, slot, tick} (seat 1 with the `b:` prefix); `{}` when malformed.
static func _parse_use_ability(text: String) -> Dictionary:
	var seat := 0
	if text.begins_with("b:"):
		seat = 1
		text = text.substr(2)
	var p := text.split("@", false)
	if p.size() != 2 or (p[0] != "Q" and p[0] != "E") or not p[1].is_valid_int():
		return {}
	return {"seat": seat, "slot": p[0], "tick": int(p[1])}


## "configuration=short_75,gun=kwk37_l24,hull=x,ammo=y" -> {configuration: ..., gun: ..., hull: "x", ammo: "y"} (an unknown id fails the match setup with a
## message); the word `full` = the tank fully upgraded (last hull step, the line's upgrade gun, [method TankConfigs.resolve_full]), explicit keys win.
static func _parse_loadout(text: String) -> Dictionary:
	var out: Dictionary = {}
	for part in text.split(",", false):
		if part.strip_edges() == "full":
			out["full"] = true
			continue
		var kv := part.split("=", false, 1)
		if kv.size() == 2:
			out[kv[0].strip_edges()] = kv[1].strip_edges()
	return out


## "x,z" or "x,z,heading_deg" -> Vector3(x, z, heading_deg); the heading defaults to NAN (keep the start's).
static func _parse_place(text: String) -> Vector3:
	var p := text.split(",", false)
	if p.size() < 2:
		return Vector3(NAN, NAN, NAN)
	return Vector3(float(p[0]), float(p[1]), float(p[2]) if p.size() > 2 else NAN)


# --- match lifecycle -------------------------------------------------------------------------------------------

func _on_start_requested(player_tank: String, target_tank: String, start: String, opponent: String) -> void:
	if player_tank != settings.player.tank_id:   # the panel normally edits `settings` itself; this keeps the signal usable on its own
		SandboxSettings.set_tank(_db, settings.player, player_tank)
	if target_tank != settings.bot.tank_id:
		SandboxSettings.set_tank(_db, settings.bot, target_tank)
	_start_name = start
	_opponent = opponent
	if _start_panel.selected_map() != "":
		_map_id = _start_panel.selected_map()
	_match_mode = _start_panel.selected_mode() == "match"
	_skirmish = _start_panel.selected_mode() == "skirmish"
	_teams = _start_panel.selected_teams()
	_tier = _start_panel.selected_tier()
	_range = _start_panel.selected_range()
	if _start_panel.selected_waves() != "":   # (no Waves option and no default: the match keeps `normal`)
		_waves = _start_panel.selected_waves()
	_start_match()


## The [MatchSetup] of the next match: the duel's map and start, the reverse-steering override and the sandbox [member settings]
## (seats with loadouts and crews, abilities, crew XP). The one place the match setup is built.
func _make_setup(p_seed: int = 0) -> MatchSetup:
	var duel_cfg: Dictionary = _cfg["duel"]
	var setup: MatchSetup = null
	if _skirmish:
		# a skirmish: the player + his allies against the other side, stock tanks of the chosen tier, on the `hq` start places
		var sk_start := _start_name if _start_arg else String((duel_cfg.get("skirmish", {}) as Dictionary).get("start", "hq"))
		setup = MatchTeams.make_skirmish_setup(_db, settings, _map_id, sk_start, MatchTeams.per_team(_teams), _tier, p_seed)
	elif _match_mode and not Opponent.is_none(_opponent):
		# seats of the chosen Teams: the player + his allies against the other side (1v1: the two picks)
		var start_name := _start_name if _start_arg else String(duel_cfg["match_start"])   # a match starts at the HQs
		setup = MatchTeams.make_setup(_db, settings, _map_id, start_name, MatchTeams.per_team(_teams),
				int(duel_cfg["player_team"]), int(duel_cfg["target_team"]))
	else:
		setup = MatchSetup.new()
		setup.map_id = _map_id
		setup.start = _start_name
		if _match_mode:
			setup.match_rules = true
			if not _start_arg:
				setup.start = String(duel_cfg["match_start"])
		settings.apply_to_setup(setup, int(duel_cfg["player_team"]), int(duel_cfg["target_team"]))
	setup.reverse_steer_inverted_override = _reverse_override
	setup.range_preset = _range
	setup.waves = _waves
	setup.depot_start = _depot_start
	if Opponent.is_none(_opponent):
		setup.seats.resize(1)   # opponent `none`: a one-seat match, nobody on the other side
	return setup


## One log line that says which map file and which project folder this run loaded (view only; out/play.log of tools/play.sh).
func _map_identity_line(map_id: String) -> String:
	var path := "res://data/maps/%s.json" % map_id
	var bytes := FileAccess.get_file_as_bytes(path)
	var hc := HashingContext.new()
	hc.start(HashingContext.HASH_SHA256)
	hc.update(bytes)
	var sha := hc.finish().hex_encode().substr(0, 12)
	var parsed: Variant = JSON.parse_string(bytes.get_string_from_utf8())
	var n_obs := 0
	var n_brk := 0
	if parsed is Dictionary:
		for o: Variant in (parsed as Dictionary).get("obstacles", []):
			n_obs += 1
			if o is Dictionary and (o as Dictionary).get("breakable") is Dictionary:
				n_brk += 1
	return "map: id=%s file_sha256=%s obstacles=%d breakable=%d project=%s" % [map_id, sha, n_obs, n_brk, ProjectSettings.globalize_path("res://")]


func _start_match() -> void:
	_teardown_match()
	if _skirmish and Opponent.is_none(_opponent):
		_show_error("Skirmish needs bots: pick an Opponent other than none")   # no silent duel (the sandbox's none is a duel setting)
		return
	if _match_mode:
		MatchPick.fix_opponent(_db, settings)   # a match needs two sides
	var seed_value := _seed_arg if _seed_arg >= 0 else int(Time.get_ticks_usec() & 0x7fffffff)
	var setup := _make_setup(seed_value)
	_match = Match.new(_db, setup, seed_value)
	if not _match.errors.is_empty():
		_show_error("Match setup failed: " + ", ".join(_match.errors))
		_match = null
		return
	if _error_label != null:
		_error_label.text = ""   # an earlier failed start is fixed
	settings.apply_to_match(_match)   # the pen spread switch
	_match.profiler = perf_probe
	if perf_probe != null and perf_probe.has_method("match_started"):
		perf_probe.match_started(_match)   # perf tool: --endless (skirmish kill target out of reach) before the --ff steps
	_apply_placement()
	print(_map_identity_line(setup.map_id))
	print("duel: %s seed %d (%s vs %s, start %s%s)" % ["skirmish" if _skirmish else ("match mode" if _match_mode else "match"), seed_value, settings.player.tank_id,
		"none" if _match.state.tanks.size() < 2 else settings.bot.tank_id, _match.state.start_name,
		", %d tanks" % _match.state.tanks.size() if _match.state.tanks.size() > 2 else ""])
	_player_id = 0
	_start_panel.visible = false
	_pause_menu.visible = false
	_sight = SightView.new(_match.state.tanks[_player_id].team, _player_id)   # the personal view: a blinded player's mask shows
	_sight.refresh(_match.state)
	_build_world()
	_make_controllers()
	_hud.bind(_match, _player_id, _cam, _player, _views, _sight)
	_on_aimed_target_changed(_hud.aimed_target()["kind"], int(_hud.aimed_target()["id"]))   # whatever the HUD still aims at, outlined in the new world
	_match_hud.bind(_match, _player_id, _cam, _sight, _units)
	_econ_hud.bind(_match, _player_id, _cam)
	_shop.bind(_match, _player_id)
	var choice := MapMath.choice_of(_maps, _match.state.map.id)
	_cam.set_bounds(_match.state.map.bounds_min, _match.state.map.bounds_max, float(choice.get("camera_margin_m", -1.0)))
	_minimap.setup(_cfg["minimap"], _match.state.map)
	_minimap.bind(_match, _player_id, _sight)
	_hud.place_above_minimap(_minimap.canvas_rect())   # the event feed and the Alt panel sit above the minimap
	_minimap.visible = true
	_cam_reach_m = _match.state.tanks[_player_id].def.vision_m
	_cam.set_sight(_cam_reach_m, RangePresets.camera_fit(_db, _range))   # the default zoom follows the sight (ADR 0043)
	_cam.reset()
	_tp_yaw = _match.state.tanks[_player_id].turret_yaw
	_accumulator = 0.0
	_cursor_ground = Vector2.INF
	_precise_held = false
	_player.release_fire()
	_player.clear_queued()
	_player.enabled = true   # every match start: a pause (Restart, reverse toggle) or the start panel left it off
	_phase = Phase.PLAYING
	_apply_mouse_mode()
	var screen_centre := get_viewport().get_visible_rect().size * 0.5
	if _virtual_on:
		_aim_leash.pos = screen_centre   # a new match: the virtual cursor starts at the centre
	else:
		get_viewport().warp_mouse(screen_centre)
	if _break_scenery_arg != "":
		if _demo or DisplayServer.get_name() == "headless":
			push_warning("--break-scenery is refused in --demo and headless runs: it is a look-shot aid that bypasses the sim's rules and is not replayable")
		else:
			_debug_break_scenery(_break_scenery_arg)
	for i in _fast_forward:
		_step_once()
	_fast_forward = 0
	if _bloom_arg_deg > 0.0:   # screenshots: a wide dispersion cone without driving (it decays over the gun's recovery time)
		_match.state.tanks[_player_id].bloom_rad = deg_to_rad(_bloom_arg_deg)
	_refresh_outline(_match.state.tanks[_player_id])
	_render(0.0, 0.0)
	if _open_shop_arg >= 0:
		_shop.select_tab(_open_shop_arg)
		_open_shop()
		_open_shop_arg = -1
	if _open_crew_arg > 0:
		var own := _match.state.tanks[_player_id]
		var xp := 0.0
		for lv in _open_crew_arg:
			xp += _match.state.crew_rules.needed(own.crew.level + lv)
		var granted: Array[SimEvent] = []
		Crew.add_xp(_match.state, own, Crew.KIND_DEPOT_CAPTURE, granted, xp / float(_match.state.crew_rules.xp["depot_capture"]))
		_step_once()
		_open_crew_arg = 0
		if _hud.crew_menu.open():
			_apply_mouse_mode()
	if _open_pause:
		_open_pause = false
		_pause()


## `--player-at` / `--target-at`: moves the tank (previous values follow, the turret points along the heading).
func _apply_placement() -> void:
	for id: int in _place_arg:
		var p: Vector3 = _place_arg[id]
		if is_nan(p.x) or id >= _match.state.tanks.size():
			continue
		var t := _match.state.tanks[id]
		t.pos = Vector2(p.x, p.y)
		t.prev_pos = t.pos
		if not is_nan(p.z):
			t.heading = deg_to_rad(p.z)
			t.prev_heading = t.heading
			t.turret_yaw = t.heading
			t.prev_turret_yaw = t.heading


## One controller per seat: the player on seat 0, the chosen [Opponent] (fresh, for the new [Match]) on seat 1. In match mode every other seat
## is a [MatchBotController] at the Opponent's level too (`still` = idle tanks), the HUD gets them for the F3 overlay and the name tags.
func _make_controllers() -> void:
	controllers.clear()
	controllers[0] = _player
	_hud.match_bots = {}
	if _perf_autoplay and _match.state.match_mode:   # perf runs: the match plays itself (the opponent level of the other seats)
		for seat in _match.state.tanks.size():
			var c := Opponent.make_match_controller(_opponent if _opponent != Opponent.STILL else "normal", _db, _match, seat, settings.bot_abilities)
			controllers[seat] = c
			if c is MatchBotController:
				_hud.match_bots[seat] = c
				(c as MatchBotController).bot.profiler = perf_probe
		_hud.bot = null
		return
	if _match.state.tanks.size() < 2:   # opponent `none`: nobody on seat 1
		_hud.bot = null
		return
	if _match.state.match_mode:
		_hud.bot = null
		for seat in range(1, _match.state.tanks.size()):
			var c := Opponent.make_match_controller(_opponent, _db, _match, seat, settings.bot_abilities)
			controllers[seat] = c
			if c is MatchBotController:
				_hud.match_bots[seat] = c
		return
	controllers[1] = Opponent.make_controller(_opponent, _db, _match, 1, settings.bot_abilities)
	_hud.bot = controllers[1] as BotController


func _build_world() -> void:
	_world_root = Node3D.new()
	_world_root.name = "World"
	add_child(_world_root)
	var wv := WorldView.new()
	_world_root.add_child(wv)
	wv.build(_match.state.map, _cfg["world"], KitPlan.overrides(_db.map(_match.state.map.id)) if _db.has_map(_match.state.map.id) else {})
	_map_view = wv.map_view
	if _map_view.scenery != null:
		_setup_scenery_view(_map_view.scenery)
	_views.clear()
	for t in _match.state.tanks:
		var tv := TankView.new()
		_world_root.add_child(tv)
		_setup_tank_view(tv, t)
		_views.append(tv)
	_parked.clear()
	_depot_seen.clear()
	_units = null
	_wrecks_root = null
	if _match.state.match_mode:
		_wrecks_root = Node3D.new()
		_wrecks_root.name = "Wrecks"
		_world_root.add_child(_wrecks_root)
		_units = UnitViews.new()
		_units.name = "Units"
		_world_root.add_child(_units)
		_units.setup(_match, _cfg["models"], _cfg["world"]["tank"], _match.state.tanks[_player_id].team, _sight)
		_units.update(0.0, 0.0)
		_init_structure_colours()
	var view_seed := _match.seed_value ^ 0x5bd1e995
	_view_seed = view_seed
	_fx = FxView.new()
	_world_root.add_child(_fx)
	_fx.setup(_match, _db, _cfg["effects"], _cfg["world"]["tank"], _player_id, view_seed, _sight)
	_fx.shake_requested.connect(_cam.add_trauma)
	_aim_outline = AimOutline.new()
	_aim_outline.setup(_cfg["models"]["aim_outline"], _match, _views, _units, _map_view)
	_fx.muzzle_provider = func(id: int) -> Vector3: return _views[id].muzzle_world()
	_fx.unit_muzzle_provider = func(id: int) -> Vector3:
		var uv := _units.view_of(id) if _units != null else null
		return uv.muzzle_world() if uv != null else Vector3.INF
	_outline_mat = null
	_outline_on = false
	_smoke = SmokeView.new()
	_world_root.add_child(_smoke)
	_smoke.setup(_match, _cfg["effects"]["smoke_cloud"])
	_shimmer_on = false
	_make_audio()
	_make_crew_voice()
	_outline = ArmourOutline.new()
	_world_root.add_child(_outline)
	_outline.setup(_match.state.tanks[_player_id].def, _cfg["hud"]["outline"], _views[_player_id])
	_outline_acc = 0.0
	_ring = SightRing.new()
	_world_root.add_child(_ring)
	_ring.setup(_cfg["hud"]["sight_ring"], _match.state.tanks[_player_id].def.vision_m)
	_fog = FogView.new()
	_world_root.add_child(_fog)
	_fog.setup(_match, _player_id, _cfg["fog"], _fog_arg)
	_ring.suppressed = _fog.is_active() and bool(_cfg["fog"]["hide_sight_ring"])
	_fog.view_rect_provider = _fog_view_rect
	_fog.refresh()
	_forward = ForwardMarker.new()
	_views[_player_id].hull_root.add_child(_forward)
	_forward.setup(_cfg["hud"]["forward_marker"], _match.state.tanks[_player_id].def.hull_length_m)
	_hitboxes = HitboxOverlay.new()
	_world_root.add_child(_hitboxes)
	_hitboxes.setup(_cfg["hud"]["hitbox_overlay"])
	_hitboxes.enabled = _hitboxes_on


## Sets [param view] up for the tank [param t] as it is now: its composed def (model or greybox, the barrel of its gun) and its configuration.
func _setup_tank_view(view: TankView, t: TankState) -> void:
	view.setup(t.def, _cfg["world"]["tank"], t.def.side, t.id == _player_id, float(_db.gun(t.def.gun.id)["caliber_mm"]), _cfg["models"],
		TankConfigs.get_config(_db.tank(t.tank_id), str(t.def.loadout["configuration"])),
		t.id != _player_id and t.team == _match.state.tanks[_player_id].team)
	if _outline_on:
		view.set_outline(_outline_mat)


func _teardown_match() -> void:
	if _fx != null:
		_fx.clear()
	if _audio != null:
		_audio.clear()
	if _world_root != null:
		_world_root.queue_free()
		_world_root = null
	_fx = null
	_aim_outline = null   # its shells go with the world
	_smoke = null
	_audio = null
	_crew_voice = null
	_outline = null
	_ring = null
	_fog = null
	_forward = null
	_hitboxes = null
	_sight = null
	_units = null
	_map_view = null
	_wrecks_root = null
	_parked.clear()
	_depot_seen.clear()
	_views.clear()
	FairView.set_units(PackedVector3Array())   # no match: nobody to keep clear
	_match = null


func _restart() -> void:
	if _match != null:
		_start_match()


func _back_to_start() -> void:
	_teardown_match()
	_hud.unbind()
	_match_hud.unbind()
	_econ_hud.unbind()
	_shop.unbind()
	_hud.bot = null
	_hud.match_bots = {}
	_minimap.unbind()
	_minimap.visible = false
	_pause_menu.visible = false
	_player.enabled = false
	_show_start_panel()


func _show_start_panel() -> void:
	_phase = Phase.START
	_start_panel.refresh()
	_start_panel.visible = true
	_apply_mouse_mode()


# --- pause and settings -------------------------------------------------------------------------------------------

func _pause() -> void:
	_close_shop()
	_close_crew_menu()
	_phase = Phase.PAUSED
	_pause_menu.sync(int(_player.scheme), int(_cam.mode), _match.defs[_player_id].reverse_steer_inverted,
		_match.seed_value, _opponent)
	_pause_menu.set_range_preset(_range)
	_pause_menu.sync_readability(_hp_bars_on, _hud.threat_cue_on, _armour_outline_on, _hit_log_on)
	_pause_menu.sync_aim_leash(_leash_on)
	_pause_menu.sync_audio_profile(_audio_profile)
	_pause_menu.sync_crew_voice(_crew_voice_id)
	_pause_menu.sync_audio_levels(_audio_levels)
	_pause_menu.visible = true
	_player.enabled = false
	_apply_mouse_mode()


func _resume() -> void:
	_phase = Phase.PLAYING
	_pause_menu.visible = false
	_player.enabled = true
	_player.release_fire()
	_precise_held = false
	_apply_mouse_mode()


func _set_scheme(s: PlayerController.Scheme) -> void:
	_player.scheme = s
	_hud.show_toast("Controls A: W/S drive, A/D turn" if s == PlayerController.Scheme.A else "Controls B: screen-relative WASD")


func _set_camera_mode(m: CameraRig.Mode) -> void:
	_cam.mode = m
	if _match != null:
		_tp_yaw = _match.state.tanks[_player_id].turret_yaw
	_apply_mouse_mode()
	_hud.show_toast("Camera: follow" if m == CameraRig.Mode.FOLLOW else "Camera: third person")


func _on_reverse_changed(on: bool) -> void:
	_reverse_override = 1 if on else 0
	_start_match()


func _on_opponent_changed(opponent: String) -> void:
	_opponent = opponent
	_start_match()


func _toggle_bot_debug() -> void:
	_hud.bot_debug = not _hud.bot_debug
	_hud.show_toast("Bot debug on" if _hud.bot_debug else "Bot debug off")


func _toggle_hitboxes() -> void:
	_hitboxes_on = not _hitboxes_on
	if _hitboxes != null:
		_hitboxes.enabled = _hitboxes_on
	_hud.show_toast("Hit boxes on" if _hitboxes_on else "Hit boxes off")


func _apply_mouse_mode() -> void:
	_hud.menu_open = _phase != Phase.PLAYING
	var third_person := _cam.mode == CameraRig.Mode.THIRD_PERSON
	# the crew menu (C) needs a free mouse (third person captures it); so does the shop drawer, but the fight goes on beside it (ADR 0058)
	var shop_open := _shop.is_open()
	var fight := _phase == Phase.PLAYING and not _hud.crew_menu.is_open()
	var playing := fight and not shop_open
	# the drawer is open: the pointer over the world is the aim dot (a free pointer, no leash), over the drawer the system arrow
	var aim_dot := playing or (fight and shop_open and not third_person and not _shop_pointer_over and CursorMode.mode_of(_cfg["hud"]["cursor"]) == CursorMode.CUSTOM_VISIBLE)
	if _cursor_dot == null:
		_cursor_dot = CursorMode.make_image(_cfg["hud"]["cursor"])
	# the virtual aim cursor (ADR 0048): entering captures the mouse from where the OS cursor is, leaving puts the OS cursor where the reticle was
	var want_virtual := CursorMode.uses_virtual_cursor(_leash_allowed(), str(_leash_cfg["method"]), playing, third_person)
	var back_to := Vector2.INF
	if want_virtual and not _virtual_on:
		_aim_leash.begin(get_viewport().get_mouse_position(), get_viewport().get_visible_rect().size)
	elif _virtual_on and not want_virtual:
		back_to = _aim_leash.pos
		_aim_leash.end()
	_virtual_on = want_virtual
	CursorMode.apply(_cfg["hud"]["cursor"], aim_dot, third_person, _cursor_dot, want_virtual)
	_hud.os_cursor_dot = CursorMode.uses_custom_image(CursorMode.mode_of(_cfg["hud"]["cursor"]), aim_dot, third_person, want_virtual)
	if back_to != Vector2.INF:
		get_viewport().warp_mouse(back_to)
	if _leash_debug and (back_to != Vector2.INF or want_virtual != _virtual_was):
		print("leash-debug: mouse %s (virtual cursor %s), OS cursor warped to %s, viewport %s" % [
			"captured" if want_virtual else "freed", _aim_leash.pos, back_to, get_viewport().get_visible_rect().size])
	_virtual_was = want_virtual
	if not want_virtual:
		_leashed = Vector2.INF
		if _aim_at_arg == Vector2.INF:
			_hud.cursor_override = Vector2.INF


# --- input ------------------------------------------------------------------------------------------------------

## The virtual aim cursor ([AimLeash]) is moved here, before the GUI sees the event: the captured pointer's own position is frozen, so
## the controls under it must not swallow the motion or the clicks (a click goes on to [method _unhandled_input] at once).
func _input(event: InputEvent) -> void:
	if event.is_action_released(&"fire") and _shop.is_open():
		_player.release_fire()   # pressed in the world, released over the drawer (it swallows the event): the gun must not keep firing
	if not _virtual_on:
		return
	if event is InputEventMouseMotion:
		_aim_leash.on_motion((event as InputEventMouseMotion).relative)
	elif event is InputEventMouseButton:
		_unhandled_input(event)
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if _phase == Phase.START or _match == null:
		return
	if _phase == Phase.PLAYING and event is InputEventKey:
		if _handle_ability_key(event):
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed(&"pause"):
		if _phase == Phase.PLAYING and _hud.crew_menu.is_open():
			_close_crew_menu()   # Esc closes the crew menu first
		elif _phase == Phase.PLAYING and _shop.is_open():
			_close_shop()   # then the shop
		elif _phase == Phase.PLAYING:
			_pause()
		elif _pause_menu.is_settings_open():
			_pause_menu.close_settings()   # Esc on the Settings page goes back to the pause menu
		else:
			_resume()
		get_viewport().set_input_as_handled()
		return
	if _phase != Phase.PLAYING:
		return
	if event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo \
			and (event as InputEventKey).keycode == OS.find_keycode_from_string(String(_cfg["controls"]["minimap_key"])):
		_minimap.toggle()
	elif event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo \
			and (event as InputEventKey).keycode == OS.find_keycode_from_string(String(_cfg["controls"]["fps_key"])):
		_fps_overlay.set_on(not _fps_overlay.visible)
	elif event.is_action_pressed(&"restart"):
		_restart()
	elif event.is_action_pressed(&"toggle_scheme"):
		_set_scheme(PlayerController.Scheme.B if _player.scheme == PlayerController.Scheme.A else PlayerController.Scheme.A)
	elif event.is_action_pressed(&"toggle_camera"):
		_set_camera_mode(CameraRig.Mode.THIRD_PERSON if _cam.mode == CameraRig.Mode.FOLLOW else CameraRig.Mode.FOLLOW)
	elif event.is_action_pressed(&"toggle_bot_debug"):
		_toggle_bot_debug()
	elif event.is_action_pressed(&"toggle_hitboxes"):
		_toggle_hitboxes()
	elif event.is_action_pressed(&"zoom_in"):
		_cam.add_zoom_steps(1)
	elif event.is_action_pressed(&"zoom_out"):
		_cam.add_zoom_steps(-1)
	elif event.is_action(&"fire"):
		if event.is_pressed():
			_player.press_fire()   # (a click on the shop drawer never gets here: the drawer swallows it)
		else:
			_player.release_fire()
	elif event.is_action(&"aim_precise"):
		_precise_held = event.is_pressed()
	elif event is InputEventMouseMotion and _cam.mode == CameraRig.Mode.THIRD_PERSON and not _shop.is_open():   # (the free pointer of the drawer does not turn the view)
		var motion := event as InputEventMouseMotion
		_tp_yaw = SimMath.wrap_angle(_tp_yaw + deg_to_rad(motion.relative.x * float(_cfg["camera"]["third_person"]["mouse_deg_per_px"])))


## Q / E (`controls.json` `abilities.keys`) queue the ability; `crew_menu_key` (C) opens / closes the crew menu and, **only while it is open**,
## 1-3 (`pick_keys`) pick its entry (otherwise those keys are item keys as usual, ADR 0048); in match mode `item_keys` use an inventory slot
## and `shop_key` toggles the shop. True when the key was used.
func _handle_ability_key(event: InputEvent) -> bool:
	var keys: Dictionary = _cfg["controls"]["abilities"]
	var slot := PlayerController.ability_slot_for(event, keys["keys"])
	if slot != "":
		_player.press_ability(slot)
		return true
	if event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo \
			and (event as InputEventKey).physical_keycode == OS.find_keycode_from_string(str(_cfg["controls"]["crew_menu_key"])):
		_toggle_crew_menu()
		return true
	if _hud.crew_menu.is_open():
		var i := PlayerController.pick_index_for(event, keys["pick_keys"])
		if i >= 0:
			_player.queue_pick(i)
			return true
	if _match.state.tanks[_player_id].econ != null:
		var ctl: Dictionary = _cfg["controls"]
		if event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo \
				and (event as InputEventKey).physical_keycode == OS.find_keycode_from_string(str(ctl["shop_key"])):
			_toggle_shop()
			return true
		var item := PlayerController.pick_index_for(event, ctl["item_keys"])
		if item >= 0:
			_player.queue_item(item)
			return true
	return false


## C: closes the crew menu, or opens it when a pick waits (the shop closes then), else says there is none.
func _toggle_crew_menu() -> void:
	if _hud.crew_menu.is_open():
		_close_crew_menu()
		return
	if _hud.crew_menu.open():
		_close_shop()
		_player.release_fire()
		_apply_mouse_mode()
	else:
		_hud.show_toast(str(_cfg["hud"]["crew_menu"]["texts"]["none"]))


func _close_crew_menu() -> void:
	if _hud.crew_menu.is_open():
		_hud.crew_menu.close()
		_apply_mouse_mode()


## The aim leash switch of the Esc menu: applied at once (the mouse mode follows when the fight resumes) and stored.
func _on_aim_leash_changed(on: bool) -> void:
	_leash_on = on
	UserSettings.write_bool("controls", "aim_leash", on)


## True when the leash may act: the setting, and not in the scripted screenshot / demo paths (`--aim-at`, `--demo`).
func _leash_allowed() -> bool:
	return _leash_on and not _demo and _aim_at_arg == Vector2.INF


## The camera's default zoom follows the own tank's reach ([method CameraMath.fit_reach_m]): its sight, wider while an artillery gun is deployed. Every
## frame, so a tank or gun change at the HQ and a deploy / pack up ease the rectangles to the new reach (they were only set at the match start).
func _refresh_cam_reach(own: TankState) -> void:
	_cam_reach_m = CameraMath.fit_reach_m(own.def.vision_m, own.def.gun.max_range_m, Abilities.deploy_phase(own), _cam_reach_m)
	_cam.retarget_sight(_cam_reach_m)


## Pulls the aim cursor back inside the leash circle (the own tank's pivot, the gun's max range x `aim_leash.range_factor`): the virtual
## cursor is clamped in place, the `warp` method warps the visible OS cursor onto the circle. [member _leashed] = the cursor to use this frame.
## [param centre] is the circle's centre: the own pivot **as drawn** (the interpolated tank position), not the tick's: the circle then moves with the tank
## on the screen, and the cursor at the edge does not step at the sim's 30 Hz (the reload ring stuttered there, David 2026-12-06).
func _leash_cursor(own: TankState, centre: Vector2) -> void:
	_leashed = Vector2.INF
	if _cam.mode != CameraRig.Mode.FOLLOW or cursor_override != Vector2.INF or not _leash_allowed() or _phase != Phase.PLAYING:
		return
	var warp := not _virtual_on
	_aim_leash.view = get_viewport().get_visible_rect().size
	if warp:
		if str(_leash_cfg["method"]) != CursorMode.LEASH_WARP or Input.mouse_mode != Input.MOUSE_MODE_VISIBLE or _shop.is_open() \
				or _hud.crew_menu.is_open():
			return
		_aim_leash.pos = get_viewport().get_mouse_position()
	var radius := AimLeash.radius_of(own.def.gun.max_range_m, float(_leash_cfg["range_factor"]))
	if _aim_leash.leash(_cam.ground_under, func(g: Vector2) -> Vector2: return _cam.screen_of(ViewUtil.v3(g, 0.0)), centre, radius) and warp:
		get_viewport().warp_mouse(_aim_leash.pos)
	_leashed = _aim_leash.pos


## B: closes the open shop, else opens it (anywhere: view only away from the HQ); a dead tank has no shop.
func _toggle_shop() -> void:
	if _shop.is_open():
		_close_shop()
	elif not _open_shop():
		_hud.show_toast(str(_cfg["hud"]["economy"]["texts"]["shop_refused"]["dead"]))


## Opens the shop for the own living tank; false when it is dead. Whether it can buy is the panel's and the sim's business ([Shop.in_range]).
func _open_shop() -> bool:
	var own := _match.state.tanks[_player_id]
	if own.econ == null or not own.alive:
		return false
	_close_crew_menu()
	_player.release_fire()
	_shop_held_cursor = _frame_cursor()
	_shop_pointer_over = false
	_shop.open()
	_apply_mouse_mode()
	return true


func _close_shop() -> void:
	if _shop.is_open():
		_shop.close()
		_shop_pointer_over = false
		_apply_mouse_mode()


## While the shop drawer is open: tells when the free pointer crosses the drawer's edge (the cursor look and the aim follow, [method _apply_mouse_mode]) and
## keeps the world-side cursor for the time it is over the drawer.
func _update_shop_pointer() -> void:
	if not _shop.is_open():
		return
	var at := get_viewport().get_mouse_position()
	var over := _shop.covers(at)
	if over != _shop_pointer_over:
		_shop_pointer_over = over
		_apply_mouse_mode()
	if not over:
		_shop_held_cursor = at


# --- frame ------------------------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if _phase != Phase.PLAYING or _match == null:
		return
	if perf_probe != null:
		perf_probe.frame_begin(delta, _match.state.tick)
	_accumulator += delta
	var max_steps := int(_cfg["duel"]["max_steps_per_frame"])
	var budget_us := int(float(_cfg["duel"]["max_sim_ms_per_frame"]) * 1000.0)
	var steps := 0
	var sim_start := Time.get_ticks_usec()
	var last_step_us := 0
	while StepBudget.may_step(_accumulator, _tick_dt, steps, max_steps, Time.get_ticks_usec() - sim_start, last_step_us, budget_us):
		var step_start := Time.get_ticks_usec()
		_step_once()
		last_step_us = Time.get_ticks_usec() - step_start
		_accumulator -= _tick_dt
		steps += 1
	_accumulator = StepBudget.leftover(_accumulator, _tick_dt)   # spiral guard: drop the time we could not simulate (slow motion, not a freeze)
	sim_ms_frame = float(Time.get_ticks_usec() - sim_start) / 1000.0
	_fps_overlay.note_frame(sim_ms_frame)
	_pm(&"s.accum")
	_render(clampf(_accumulator * _tick_hz, 0.0, 1.0), delta)
	if perf_probe != null:
		perf_probe.frame_end(steps)
	if _fps_log:
		_fps_acc += delta
		if _fps_acc >= 1.0:
			_fps_acc = 0.0
			var vrid := get_viewport().get_viewport_rid()
			RenderingServer.viewport_set_measure_render_time(vrid, true)
			print("fps-log: %d fps (%s, zoom %.2f), fog %s, last mask update %.2f ms, %d updates, render gpu %.2f ms cpu %.2f ms" % [
				Engine.get_frames_per_second(), _match.state.map.id if _match != null else "-", _cam.zoom, "on" if _fog != null and _fog.is_active() else "off",
				_fog.last_update_ms if _fog != null else 0.0, _fog.updates if _fog != null else 0,
				RenderingServer.viewport_get_measured_render_time_gpu(vrid),
				RenderingServer.viewport_get_measured_render_time_cpu(vrid)])
	if _mouse_debug:
		_mouse_debug_acc += delta
		if _mouse_debug_acc >= 1.0:
			_mouse_debug_acc = 0.0
			print("mouse-debug: pos %s mode %d aim %s turret_yaw %.3f" % [get_viewport().get_mouse_position(),
				Input.mouse_mode, _player.aim_point, _match.state.tanks[_player_id].turret_yaw])


func _step_once() -> void:
	if _demo and _match.state.tanks.size() > 1:
		var enemy := _match.state.tanks[1]
		_player.aim_point = enemy.pos
		_player.fire_held = true
	_pm(&"s.accum")
	var commands: Dictionary = {}
	var ids: Array = controllers.keys()
	ids.sort()
	for id: int in ids:
		var c := controllers[id].command_for(_match, id)
		if _demo and id == _player_id and c != null and _match.state.tanks.size() > 1:
			var far := _match.state.tanks[_player_id].pos.distance_to(_match.state.tanks[1].pos) > float(_cfg["duel"]["demo_gap_m"])
			c.throttle = 1.0 if far else 0.0
			c.steer = 0.0
		if c != null:
			commands[id] = c
	_apply_scripted_abilities(commands)
	_pm(&"s.cmds_tail")
	var events := _match.step(commands)
	for e in events:
		if e.type == &"collision":
			_on_bump(e.data)
		if e.type == &"tank_destroyed" or e.type == &"unit_destroyed":
			_aim_target_died(e)
		if e.type == &"shot_fired":
			_views[int(e.data["tank"])].fire()   # gun recoil
		elif e.type == &"wreck_expired":
			_on_wreck_expired(int(e.data["tank"]))
		elif e.type == &"scenery_broken":
			_on_scenery_broken(e.data)
		elif e.type == &"scenery_damaged":
			_on_scenery_damaged(e.data)
		elif _match.state.match_mode:
			_on_match_event(e)
	_pm(&"s.event_loop")
	_sight.refresh(_match.state)   # once per tick: the views read it until the next one
	_pm(&"s.sight_refresh")
	_smoke.on_step(events)
	_fx.on_step(events)
	_pm(&"s.fx_on_step")
	_audio.on_step(events)
	if _crew_voice != null:
		_crew_voice.on_step(events, _sight.seen)
	_pm(&"s.audio_on_step")
	_hud.on_step(events)
	_pm(&"s.hud_on_step")
	if _units != null:
		_units.on_step(events)
		_match_hud.on_step(events)
		_econ_hud.on_step(events)
		_shop_events(events)
	_pm(&"s.units_hud_on_step")


## Perf hook ([member perf_probe]): marks the end of a phase; a no-op in the game.
func _pm(phase: StringName) -> void:
	if perf_probe != null:
		perf_probe.mark(phase)


## The shop panel follows the own tank's purchases and refusals, and closes when the tank died (away from the HQ it only turns view only).
func _shop_events(events: Array[SimEvent]) -> void:
	for e in events:
		if (e.type == &"bought" or e.type == &"equipped" or e.type == &"shop_refused") and int(e.data["tank"]) == _player_id:
			_shop.mark_dirty()
	if _shop.is_open() and not _match.state.tanks[_player_id].alive:
		_close_shop()


## The wreck of tank [param id] is gone: the oldest wreck left standing (a tank that stood up again leaves its old wrecks parked, oldest
## first) or the dead tank's own.
func _on_wreck_expired(id: int) -> void:
	var parked: Array = _parked.get(id, [])
	if not parked.is_empty():
		(parked.pop_front() as Node3D).queue_free()
		return
	_views[id].expired = true   # the wreck obstacle is gone, so is its model
	_views[id].visible = false


## A destructible tree / wall / house broke (`scenery_broken`, any mode): the map view plays or settles its broken look ([param animate] false = at once), and everything that
## kept a picture of the obstacles takes the change **locally** (the minimap takes one dot or redraws for a wall / house, the fog recasts only the shapes that reach it, the shot
## preview's culling replays the break); the hull that rammed it rocks on its suspension.
func _on_scenery_broken(d: Dictionary, animate: bool = true) -> void:
	var at := Vector2(float(d["pos"][0]), float(d["pos"][1]))
	if _map_view != null:
		_map_view.on_scenery_broken(d, animate)
	_minimap.scenery_broken(StringName(d.get("kind", "")), at)
	if _fog != null:
		var sv: SceneryView = _map_view.scenery if _map_view != null else null
		_fog.scenery_changed(at, sv.reach_of(String(d["id"])) if sv != null else float(_scenery_anim_cfg()["fog_reach_default_m"]))
	_hud.scenery_changed()
	if String(d.get("cause", "")) == "ram":
		_rock_hull(int(d.get("by", -1)), float(d.get("impact_mps", 0.0)), 1.0, String(d.get("id", "")))


## Damage that left the obstacle standing (`scenery_damaged`): the shake / puff in the view, a small rock of the hull for a ram.
func _on_scenery_damaged(d: Dictionary) -> void:
	if _map_view != null and _map_view.scenery != null:
		_map_view.scenery.damage_obstacle(d)
	if String(d.get("cause", "")) == "ram":
		_rock_hull(int(d.get("by", -1)), float(d.get("impact_mps", 0.0)), -0.5, String(d.get("id", "")))


## A tank met an obstacle (`collision`): a hard bump (`impact_mps` from the sim) makes the hull dip on its suspension.
func _on_bump(d: Dictionary) -> void:
	if String(d.get("kind", "")) == "obstacle" and float(d.get("impact_mps", 0.0)) > 0.0:
		_rock_hull(int(d.get("a", -1)), float(d.get("impact_mps", 0.0)), -1.0, String(d.get("obstacle", "")))


## Rocks the hull of tank [param tank_id] ([param sign] +1 nose up as it rides over, -1 nose dips as it stops) by an impact of [param impact_mps]; roll to a hashed side.
## Amplitudes: `models.json` `motion.kick_*`. A tank that is not one of ours (-1, a unit) is ignored.
func _rock_hull(tank_id: int, impact_mps: float, sign: float, key: String) -> void:
	if tank_id < 0 or tank_id >= _views.size() or impact_mps <= 0.0:
		return
	var m: Dictionary = _cfg["models"]["motion"]
	var peak := TankMotion.kick_peak_deg(impact_mps, float(m["kick_deg_per_mps"]), float(m["kick_max_deg"]))
	var roll_side := 1.0 if MapMath.hash01(key + "_roll") < 0.5 else -1.0
	_views[tank_id].kick(peak * sign, peak * float(m["kick_roll_frac"]) * roll_side)


## The scenery view's gate for animations: the break is on screen (camera frustum, a few metres of margin) and the player's team sees the spot.
func _scenery_gate(p: Vector2) -> bool:
	if _match == null:
		return false
	if _sight != null and not _sight.point_seen(_match.state, p):
		return false
	var cam := _cam.camera
	if not cam.is_inside_tree():
		return true
	var a := _scenery_anim_cfg()
	var m := float(a["gate_margin_m"])
	for o: Vector2 in [Vector2.ZERO, Vector2(m, 0.0), Vector2(-m, 0.0), Vector2(0.0, m), Vector2(0.0, -m)]:
		if cam.is_position_in_frustum(ViewUtil.v3(p + o, float(a["gate_height_m"]))):
			return true
	return false


## The part of the ground the camera shows, in world metres (the box of the ground points under the four screen corners; an empty rectangle when a corner looks past the horizon): the fog
## casts no new shape for a viewer whose sight is entirely off it ([member FogView.view_rect_provider]).
func _fog_view_rect() -> Rect2:
	var size := get_viewport().get_visible_rect().size
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for c: Vector2 in [Vector2.ZERO, Vector2(size.x, 0.0), Vector2(0.0, size.y), size]:
		var g := _cam.ground_under(c)
		if g == Vector2.INF:
			return Rect2()
		lo = lo.min(g)
		hi = hi.max(g)
	return Rect2(lo, hi - lo)


## `world.json map.scenery.anim` ({} when a test config has none).
func _scenery_anim_cfg() -> Dictionary:
	return ((_cfg["world"]["map"] as Dictionary)["scenery"] as Dictionary).get("anim", {})


func _setup_scenery_view(sv: SceneryView) -> void:
	var anim: Dictionary = _scenery_anim_cfg()
	sv.anim_enabled = bool(anim.get("enabled", false))
	sv.anim_gate = _scenery_gate
	sv.dust.connect(func(kind: StringName, at: Vector2, size: float) -> void:
		if _fx != null:
			_fx.scenery_dust(kind, at, size))
	sv.cue.connect(func(cue: String, at: Vector2, delay_s: float, gain_db: float, pitch: float) -> void:
		if _audio != null:
			_audio.scenery_cue(cue, at, delay_s, gain_db, pitch))


## Per frame: a hull on fresh rubble (a wall, fence or house that just broke) rattles; nothing is looked up while there is no fresh rubble.
func _update_rubble_rumble() -> void:
	var sv: SceneryView = _map_view.scenery if _map_view != null else null
	var m: Dictionary = _cfg["models"]["motion"]
	var min_speed := float(m["rumble_min_speed_mps"])
	var fresh := sv != null and sv.has_fresh_rubble()
	for t in _match.state.tanks:
		var v := _views[t.id]
		if fresh and t.alive and absf(t.speed) >= min_speed:
			v.rumble = sv.rumble_at(t.pos)
		elif v.rumble != 0.0:
			v.rumble = 0.0


## `--break-scenery=` (debug, look shots): breaks the destructible obstacles named by [param spec] right at the start, through the sim's own break
## ([Scenery], so the map list, the minimap and the fog follow) and the same view handler. `all`, a kind list (`trees`, `walls`, `houses`, any
## mix with commas) or obstacle ids. The shell / contact rules are not involved ([method Scenery.debug_break]); the way it fell is a hash of the id. Not in any
## event log: a run that used it is not replayable (design/specs/destructible_scenery.md), so `--demo` and headless runs refuse it.
func _debug_break_scenery(spec: String) -> void:
	var want: PackedStringArray = spec.split(",", false)
	var kinds := {"trees": &"tree", "walls": &"wall", "houses": &"house"}
	var events: Array[SimEvent] = []
	for ob in _match.state.map.obstacles.duplicate():   # the list changes as obstacles break
		if ob.breakable_kind == &"" or ob.broken:
			continue
		var take: bool = "all" in want or ob.id in want
		for w in want:
			if kinds.get(w, &"") == ob.breakable_kind:
				take = true
		if take:
			events.append_array(Scenery.debug_break(_match.state, ob, MapMath.hash01(ob.id + "_debugdir") * 360.0 - 180.0))
	for e in events:
		_on_scenery_broken(e.data, false)   # a look shot: the settled state at once


## Match mode events that change what is drawn: a tank died (pose it as a wreck now, a respawn can come before the next frame), stood up
## again, a structure fell, a depot's bunker changed hands.
func _on_match_event(e: SimEvent) -> void:
	match e.type:
		&"tank_destroyed":
			var t := _match.state.tanks[int(e.data["tank"])]
			_views[t.id].update(t, 1.0, 0.0)
		&"respawn":
			_on_tank_respawn(int(e.data["tank"]))
		&"equipped":
			_on_tank_equipped(int(e.data["tank"]))
		&"unit_destroyed":
			if bool(e.data["structure"]):
				var u := _match.state.unit(int(e.data["unit"]))
				if u != null and _map_view != null:
					_map_view.mark_destroyed(u.objective_id)
		&"captured":
			var b := _match.state.unit(int(e.data.get("bunker", -1)))
			if b != null and _map_view != null:
				_map_view.set_structure_team(b.objective_id, _team_colour(b.team))
				if _map_view.objectives != null:   # its ring and label follow the new team
					_map_view.objectives.set_depot(b.objective_id, _team_colour(b.team), _team_colour(b.team), 0.0)


## The HUD's aimed enemy changed: its contour goes red, the previous one's goes out (`Hud.aimed_target_changed`; unit / structure id = unit id).
func _on_aimed_target_changed(kind: String, id: int) -> void:
	if _aim_outline != null:
		_aim_outline.set_target(kind, id)


## A tank or unit died: its red contour goes with it (the HUD keeps aiming at the wreck until the aim moves; no contour on a wreck).
func _aim_target_died(e: SimEvent) -> void:
	if _aim_outline == null:
		return
	var dead_kind := "tank" if e.type == &"tank_destroyed" else ("structure" if bool(e.data.get("structure", false)) else "unit")
	var dead_id := int(e.data["tank"]) if e.type == &"tank_destroyed" else int(e.data["unit"])
	if _aim_outline.target_id() == dead_id and _aim_outline.target_kind() == dead_kind:
		_aim_outline.clear()


## The colour of [param team] on the map (`world.json` `map.objective.team_colors`).
func _team_colour(team: int) -> Color:
	return ViewUtil.color(_cfg["world"]["map"]["objective"]["team_colors"][str(team) if team >= 0 else "neutral"])


## Match start: every structure's team marker in its team colour (the glb's own marker colour is a placeholder).
func _init_structure_colours() -> void:
	for u in _match.state.units:
		if u.is_structure() and _map_view != null:
			_map_view.set_structure_team(u.objective_id, _team_colour(u.team))


## The tank [param id] stands again at its spawn ([method _rebuild_tank_view]); the red aim contour is cleared before the old frame is parked
## and put back on the HUD's aimed target after.
func _on_tank_respawn(id: int) -> void:
	_aim_outline.clear()   # before the old frame is parked as a wreck: it must not keep a red shell
	_rebuild_tank_view(id)
	_on_aimed_target_changed(_hud.aimed_target()["kind"], int(_hud.aimed_target()["id"]))   # the HUD may still aim at this tank


## The old wreck stays where it was (a separate frame in the world, expiring on its own) and the view is built new for the revived tank,
## with everything that hung on the old hull frame (the own tank's armour outline, the forward marker).
func _rebuild_tank_view(id: int) -> void:
	var t := _match.state.tanks[id]
	var view := _views[id]
	if id == _player_id:
		_drop_own_parts()
	var wreck := view.detach_wreck()
	if wreck != null:
		_wrecks_root.add_child(wreck)
		if not _parked.has(id):
			_parked[id] = []
		(_parked[id] as Array).append(wreck)
	_setup_tank_view(view, t)
	if id != _player_id:
		return
	_make_own_parts(t, view)
	_cam.reset()   # the camera snaps to the spawn
	_tp_yaw = t.turret_yaw


## The shop gave tank [param id] another tank, configuration or gun (`equipped`): its [TankView] is set up again from the new def (model or
## greybox, the barrel of its gun), the effects and sound follow the new caliber, and for the own tank the armour outline, forward marker and
## sight ring are made again (the stat cards, ability bar and HUD tank line read the def every frame).
func _on_tank_equipped(id: int) -> void:
	var t := _match.state.tanks[id]
	var view := _views[id]
	if id == _player_id:
		_drop_own_parts()
	_setup_tank_view(view, t)
	_aim_outline.refresh()   # the new hull frame has no shells yet
	_fx.refresh_tank(t)
	_audio.refresh_tank(t)
	if id == _player_id:
		_make_own_parts(t, view)


## Loads the saved view switches ([UserSettings]: threat cue, armour outline, HP bars) into the HUD and the duel; the command line wins later.
func _load_view_settings() -> void:
	var skin := HudSkin.shared()
	var us := UserSettings.load_from(skin.choice, skin.width, user_settings_path)
	_set_threat_cue(us.threat_cue, false)
	_set_armour_outline(us.armour_outline, false)
	_set_hit_log(us.hit_log, false)
	_set_hp_bars(us.hp_bars, false)


## Threat arrowheads on / off; [param save] writes it to the settings file (the Esc menu), the command line does not.
func _set_threat_cue(on: bool, save: bool) -> void:
	_hud.threat_cue_on = on
	if save:
		_save_view("threat_cue", on)


## The coloured armour outline on / off (hidden and not updated while off); [param save] as above.
func _set_armour_outline(on: bool, save: bool) -> void:
	_armour_outline_on = on
	if _outline != null and _match != null:
		_refresh_outline(_match.state.tanks[_player_id])
	if save:
		_save_view("armour_outline", on)


## The hit log of the Alt panel on / off (debug, default off); [param save] as above.
func _set_hit_log(on: bool, save: bool) -> void:
	_hit_log_on = on
	_hud.set_hit_log(on)
	if save:
		_save_view("hit_log", on)


## The HP bars over the tanks on / off (the HUD's `set_hp_bars`); [param save] as above.
func _set_hp_bars(on: bool, save: bool) -> void:
	_hp_bars_on = on
	_hud.set_hp_bars(on)
	if save:
		_save_view("hp_bars", on)


func _save_view(key: String, on: bool) -> void:
	var skin := HudSkin.shared()
	UserSettings.save_view(key, on, skin.choice, skin.width, user_settings_path)


## The armour outline of the own tank [param t]: refreshed while the switch is on, hidden while it is off.
func _refresh_outline(t: TankState) -> void:
	if _outline == null:
		return
	if _armour_outline_on:
		_outline.refresh(_match, t, _sight.seen)
	else:
		_outline.hide_all()


## The armour outline and forward marker hang on the own hull frame: they go with the old frame (the outline's strips stay hidden on a wreck).
func _drop_own_parts() -> void:
	if _outline != null:
		_outline.hide_all()
		_outline.queue_free()
	if _forward != null:
		_forward.queue_free()


## New armour outline, forward marker and sight ring for the own tank [param t] on its freshly set up [param view].
func _make_own_parts(t: TankState, view: TankView) -> void:
	_shimmer_on = false
	_outline = ArmourOutline.new()
	_world_root.add_child(_outline)
	_outline.setup(t.def, _cfg["hud"]["outline"], view)
	_refresh_outline(t)   # off: the strips stay hidden
	_forward = ForwardMarker.new()
	view.hull_root.add_child(_forward)
	_forward.setup(_cfg["hud"]["forward_marker"], t.def.hull_length_m)
	_ring.set_radius(t.def.vision_m)


## `--use-ability`: adds the scripted ability of this tick to the seat's command (a seat without a command, the still target, gets a
## neutral one that keeps its aim).
func _apply_scripted_abilities(commands: Dictionary) -> void:
	for s in _scripted_abilities:
		if int(s["tick"]) != _match.state.tick or int(s["seat"]) >= _match.state.tanks.size():
			continue
		var seat := int(s["seat"])
		var t := _match.state.tanks[seat]
		var c: TankCommand = commands.get(seat)
		if c == null:
			c = TankCommand.make(0.0, 0.0, t.aim_point if t.has_aim else t.pos + SimMath.dir(t.turret_yaw) * 50.0)
			commands[seat] = c
		c.ability = str(s["slot"])
		c.ability_target = c.aim_point


## The aim cursor of this frame in viewport px: the test seam, else the leashed one ([member _leashed]), else the real mouse.
func _frame_cursor() -> Vector2:
	if cursor_override != Vector2.INF:
		return cursor_override
	if _shop_pointer_over and _shop_held_cursor != Vector2.INF and _cam.mode == CameraRig.Mode.FOLLOW:
		return _shop_held_cursor   # over the shop drawer: the turret keeps its last aim
	return _leashed if _leashed != Vector2.INF else get_viewport().get_mouse_position()


func _render(alpha: float, delta: float) -> void:
	var own := _match.state.tanks[_player_id]
	_update_rubble_rumble()
	if _match.state.match_mode:
		for t in _match.state.tanks:   # item `dozer_blade`: the blade model on the nose (nothing while its glb is not delivered)
			if t.econ != null:
				_views[t.id].set_dozer_blade(t.alive and t.econ.slot_item.has("dozer_blade"))
	for t in _match.state.tanks:
		_views[t.id].update(t, alpha, delta)
	var shimmer := AbilityInfo.shimmer_wanted(own)   # ambush (active) shimmers the own tank
	if shimmer != _shimmer_on:
		_shimmer_on = shimmer
		_views[_player_id].set_shimmer(shimmer)
	_pm(&"r.tank_views")
	_smoke.update(alpha)
	if _units != null:
		_units.update(alpha, delta)
		_update_depot_view()
	_pm(&"r.smoke_units")
	var own_pos := _views[_player_id].render_pos(own, alpha)
	var vp_size := get_viewport().get_visible_rect().size
	_update_shop_pointer()
	_refresh_cam_reach(own)
	var drawn_pivot := own.pivot() + (own_pos - own.pos)   # the pivot where the tank is drawn this frame (own_pos is interpolated)
	_leash_cursor(own, drawn_pivot)   # with the camera of the last frame: the look-ahead below follows the leashed cursor
	var mouse := _frame_cursor()
	var cursor_ndc := Vector2.INF
	if _cam.mode == CameraRig.Mode.FOLLOW:
		if _aim_at_arg != Vector2.INF:   # look toward the fixed aim point
			cursor_ndc = (_aim_at_arg - own.pos).normalized() * 0.6
		elif _demo and _match.state.tanks.size() > 1:   # look toward the target
			cursor_ndc = (_match.state.tanks[1].pos - own.pos).normalized() * 0.7
		else:
			cursor_ndc = (mouse - vp_size * 0.5) / (vp_size * 0.5)
	_cam.update(delta, own_pos, cursor_ndc, _precise_held, _tp_yaw, vp_size)
	_pm(&"r.camera")
	var fade_units := PackedVector3Array()   # the units the player sees now: tall props dither out in front of them (FairView)
	for t in _match.state.tanks:
		var shown := _sight.tank_shown(t)
		_views[t.id].apply_visibility(shown)
		if shown and t.alive:
			fade_units.append(ViewUtil.v3(_views[t.id].render_pos(t, alpha)))
	if _units != null:
		_units.collect_positions(fade_units)
	FairView.set_units(fade_units, ViewUtil.v3(own_pos))
	_hitboxes.update(_match.state.tanks, _views, alpha)
	_pm(&"r.visibility")
	# the cursor ray with the camera as it is now: the aim point for the next ticks
	if _cam.mode == CameraRig.Mode.FOLLOW:
		_leash_cursor(own, drawn_pivot)   # again with the camera as it is now, so the aim point never lies beyond the circle
		mouse = _frame_cursor()
		if _aim_at_arg == Vector2.INF:
			_hud.cursor_override = mouse if _shop_pointer_over else _leashed   # the HUD reticle / reload ring follow the same cursor (INF = the real mouse; over the shop drawer the held aim)
		_cursor_ground = _cam.ground_under(mouse)
		if _leash_debug and mouse != _leash_debug_last:
			_leash_debug_last = mouse
			print("leash-debug: cursor %s virtual %s aim %s dist %.2f radius %.2f mode %d dropped %d" % [mouse, _virtual_on, _cursor_ground,
				drawn_pivot.distance_to(_cursor_ground) if _cursor_ground != Vector2.INF else -1.0,
				AimLeash.radius_of(own.def.gun.max_range_m, float(_leash_cfg["range_factor"])), Input.mouse_mode, _aim_leash.dropped_events])
		if _aim_at_arg != Vector2.INF:   # screenshots: the aim point and the HUD cursor are fixed on the map point
			_player.aim_point = _aim_at_arg
			var at := _cam.screen_of(ViewUtil.v3(_aim_at_arg, 0.0))
			_hud.cursor_override = at
		elif _cursor_ground != Vector2.INF and not (_demo and _match.state.tanks.size() > 1):
			_player.aim_point = _cursor_ground
	else:
		_cursor_ground = Vector2.INF
		_player.aim_point = CameraMath.third_person_aim(own.pos, _tp_yaw, float(_cfg["camera"]["third_person"]["aim_distance_m"]))
	var ppm := _cam.px_per_m(own_pos)
	_update_model_outline(ppm)
	($Sun as DirectionalLight3D).directional_shadow_max_distance = WorldLight.shadow_range(_cfg["world"]["light"],
		_cam.distance, _cam.mode == CameraRig.Mode.FOLLOW)
	_pm(&"r.cursor_outline_light")
	_fx.render(alpha, ppm)   # after the camera moved: tracers keep a minimum width in screen pixels
	_pm(&"r.fx")
	_ring.update(own_pos, own.alive, ppm)
	_fog.update(delta)
	_pm(&"r.ring_fog")
	_forward.update(own.alive, ppm)
	_audio.update(_views, _sight, delta)
	_pm(&"r.audio")
	_outline_acc += delta
	if _armour_outline_on and _outline_acc >= 1.0 / float(_cfg["hud"]["outline"]["update_hz"]):   # off: no work at all
		_outline_acc = 0.0
		_outline.refresh(_match, own, _sight.seen)
	_pm(&"r.armour_outline")


## Match mode: each depot ring in the colour of its owner, with the capture progress arc of the capturing team and the chain ring + padlock while
## the depot is locked (only redrawn when the owner, the lock, the gates left or the progress moved by 2 % or more).
func _update_depot_view() -> void:
	if _map_view == null or _map_view.objectives == null:
		return
	for team in 2:   # the HQ fountain rings (ADR 0042): gone with the HQ or with the rule off
		var centre := Depots.fountain_centre(_match.state, team)
		var key := "fountain_%d" % team
		if _depot_seen.get(key, Vector2(-1.0e9, 0.0)) != centre:
			_depot_seen[key] = centre
			_map_view.objectives.set_fountain(team, centre, Depots.fountain_radius(_match.state, team), _team_colour(team))
	for d in _match.state.depots:
		var seen: Array = _depot_seen.get(d.id, [-2, -1.0, false, -1])
		if int(seen[0]) == d.owner and absf(float(seen[1]) - d.progress) < 0.02 and not (d.progress == 0.0 and float(seen[1]) != 0.0) \
				and bool(seen[2]) == d.locked and int(seen[3]) == d.gates_alive:
			continue
		_depot_seen[d.id] = [d.owner, d.progress, d.locked, d.gates_alive]
		_map_view.objectives.set_depot_lock(d.id, d.locked, d.gates_alive, _team_colour(d.owner), _team_colour(1 - d.owner), d.progress)   # = set_depot + ADR 0062: a locked depot wears the chain ring and the padlock
		_map_view.set_depot_team(d.id, _team_colour(d.owner))   # B113: the depot prop's team marker takes the owner's colour too
	for u in _match.state.units:   # ADR 0062: a structure that stepped up wears its numeral in its world label ("Front pillbox II")
		if u.is_structure() and u.step != int(_depot_seen.get("step_" + u.objective_id, 0)):
			_depot_seen["step_" + u.objective_id] = u.step
			_map_view.objectives.set_step(u.objective_id, u.step)


## The optional model outline (`models.json` `outline`, off by default): an inverted-hull overlay on every model mesh while the
## wheel zoom is at or beyond `min_zoom`; its width follows the camera so it stays about `grow_px` wide on screen.
func _update_model_outline(px_per_m: float) -> void:
	var o: Dictionary = _cfg["models"]["outline"]
	if not bool(o["enabled"]):
		return
	var want := _cam.zoom >= float(o["min_zoom"])
	if _outline_mat == null:
		_outline_mat = ModelOutline.make_material(ViewUtil.color(o["color"]))
	if px_per_m > 0.0:
		_outline_mat.grow_amount = ModelOutline.grow_m(float(o["grow_px"]), px_per_m, float(o["grow_min_m"]))
	if want != _outline_on:
		_outline_on = want
		for v in _views:
			v.set_outline(_outline_mat if want else null)

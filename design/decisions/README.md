# Decisions (ADRs)

One page per decision: context, what was decided, alternatives, consequences. The [GDD](../GDD.md) says *what* the
game is; the ADRs say *why* and who decided.

## Rules

- David decides direction, feel, look, scope -> ADR "Decided by: David". The architect or an orchestrator decides
  something alone that matters later -> short ADR "Decided by: architect / orchestrator"; David can overrule any.
- File `NNNN-kebab-title.md`, next free number, one page max, in the same commit as the change it decides.
- Never rewrite an accepted decision; write a new ADR and mark the old one `Superseded by [NNNN](...)`.
- Update the GDD decision table and this index in the same commit.

## Template

```
# NNNN. Title
- Status: Accepted | Proposed | Superseded by [NNNN](NNNN-....md) | Rejected
- Date: YYYY-MM-DD
- Decided by: David | architect | orchestrator
- Area: game | tech | art | process
## Context
## Decision
## Alternatives
## Consequences
```

## Index

| ADR | Title | Status | Decided by |
|-----|-------|--------|------------|
| [0001](0001-godot-separate-repo.md) | Godot 4.7 + GDScript, separate repo from hotf | Accepted | David + architect |
| [0002](0002-deterministic-command-sim.md) | Deterministic command-driven sim on a 2D plane, fixed 30 Hz tick | Accepted | architect |
| [0003](0003-numbers-in-data-history-then-fun.md) | All numbers in data; historical baseline, tuned for fun | Accepted | David + architect |
| [0004](0004-elevated-follow-camera.md) | Elevated follow camera, fixed north-up | Accepted | David + architect |
| [0005](0005-tank-controls-mouse-turret.md) | Tank controls: W/S throttle, A/D turn the hull, mouse turret | Accepted | David + architect |
| [0006](0006-armour-faces-damage-curve.md) | Armour faces from geometry, damage curve instead of a hard wall, one HP pool | Accepted | architect |
| [0007](0007-roles-tiers-modules-inventory.md) | Roles x tiers; tier up + modules + inventory; progression resets each match | Accepted (partly superseded by 0019) | David |
| [0008](0008-call-ins.md) | Call-ins: artillery, airstrike, AT-plane overwatch | Accepted | David |
| [0009](0009-sides-allies-vs-germany.md) | Allies (US, UK, USSR) vs Germany, late war; asymmetry model open | Accepted (asymmetry model open) | David |
| [0010](0010-stylised-low-poly-own-builder.md) | Stylised low-poly (not too low) from our own Blender builder; no humans (amended 2026-12-01: textured, weathered, realistic colours) | Accepted | David + architect |
| [0011](0011-vs-ai-first-lan-later.md) | Player vs AI first, AI-vs-AI batches for balance, LAN later | Accepted | David |
| [0012](0012-match-length.md) | Match length target ~40 min | Accepted | David |
| [0013](0013-lean-process-public-repo.md) | Lean process: worktree per task, verification levels; public repo licence rules | Accepted | architect |
| [0014](0014-low-cover-and-shell-resolution.md) | Low cover depth (`shells.low_cover_m`) for hull-down; same-tick shell resolution | Accepted | orchestrator |
| [0015](0015-hull-is-the-main-target.md) | The hull is the main target: per-shell hit height, vertical spread, aim at the turret when hull-down | Accepted | David + architect |
| [0016](0016-fair-view-vision-range.md) | Fair view: sight range is a sim rule, gun range <= sight, camera fits one world area on every screen | Accepted | David + architect |
| [0017](0017-reference-driven-tank-models.md) | Tank models are reference-driven: blueprint-plane method, coordinate specs, fresh-critic rounds; per-tank builder module until the look is approved | Accepted | David (method) + orchestrator |
| [0018](0018-hull-down-smaller-target.md) | Hull-down means a smaller target (extra vertical spread), no armour changes | Superseded by 0032 | David + architect |
| [0019](0019-progression-tiers-upgrades-caps.md) | Progression: start light, buy any unlocked tier (skip allowed), team role caps, tiers 0-5, gun / armour-kit / engine upgrades per tank | Accepted | David + architect |
| [0020](0020-ballistic-shells-heat.md) | Ballistic shells for every gun, arcing HEAT guns, numeric obstacle heights, roof hits, landing preview | Accepted | David + architect |
| [0021](0021-crew-levels-abilities.md) | Crew XP and levels with skill picks; Q role ability + E tank ability; blinded and smoke vision statuses | Accepted | David + architect |
| [0022](0022-support-role-builds.md) | Support role builds AT emplacements, sandbags, tank traps (AA with call-ins), repair aura | Accepted | David + architect |
| [0023](0023-one-armour-set-per-tank.md) | One armour set per tank (front, side, rear, roof) for hull and turret alike | Accepted | David + architect |
| [0024](0024-upgrades-change-the-model.md) | Upgrades can change the model: hull variants (kits), turret variants (guns), matching hit boxes | Accepted | David + architect |
| [0025](0025-model-variants-parts-glb.md) | Model variants ship as `<id>_variants.glb` (swappable `Gun_` / `Turret_` / `Hull_` / `Kit_` nodes) next to the unchanged base glb | Accepted | orchestrator |
| [0026](0026-roster-families-configurations.md) | Roster direction: chassis families per tier with configurations, shared Q / E per configuration, US/UK, prototypes to ~1955 at tiers 4-5, personal blindness, call-in direction (amended 2026-12-01: own-role conversions are separate tanks) | Accepted (first step) | David + architect |
| [0027](0027-arc-gravity-per-gun.md) | Arcade gravity 20 m/s² plus a per-gun `gravity_mult` for arcing guns (L/24 3.5, 105 3.0), B042 targets | Accepted | orchestrator |
| [0028](0028-configurations-inside-the-tank-file.md) | Configurations live inside the tank (family) file; loadout = configuration + gun + kit + engine; rosters list families | Accepted | orchestrator |
| [0029](0029-maps-by-team-size.md) | Maps by team size: lanes_01 (5v5; amended 2026-12-01: lanes_02 with parallel lanes, the Mode Match default; 2026-12-02: a hidden inner route between two cliff walls) and front_01 (8v8-10v10, 3 lanes, supply / repair / observation objectives, no forward respawn) | Accepted (first step) | David + architect |
| [0030](0030-sloped-hull-hit-volume.md) | Hull hit volume leans back at the front (rear optional) by measured per-tank insets, not the armour slope; `TankDef.hull_profile()` for the overlay | Accepted | orchestrator |
| [0031](0031-map-terrain-objectives-schema.md) | Map terrain and objectives in the map file: `terrain` water (blocks tanks only) / cliff (high, blocks all), view-only `look` / `ground`, `lanes`, `objectives`; repair yard heals, observation drawn only; maps generated point-symmetric | Accepted | orchestrator |
| [0032](0032-readable-damage-curve-no-hull-down.md) | Readable damage curve (100/90/80/70 % breaks, chip 10 %); HE always does >= 30 %; hull-down removed, low walls block movement only | Accepted | David + architect |
| [0033](0033-magazine-guns.md) | Magazine guns: `magazine {rounds, interval_s}`, `reload_s` is the clip reload, hold fire for a burst, no manual reload, damage per round | Accepted | David + orchestrator |
| [0034](0034-match-units-in-the-sim.md) | Match units in the sim: match mode switch; one `UnitState` for waves and structures; structures are their map obstacle; kinematic waves, team-sight wave brain; HQ gate, match end freezes the sim; respawn reuses the tank | Accepted | orchestrator |
| [0035](0035-shared-tank-surface-shader.md) | Shared tank surface shader (`tank_surface.gdshader`: steel grain, cast grain, dust / mud, tread) on the shared palette / track materials; builders bake a weathering mask into vertex alpha (`paint.weathering`) | Accepted (look pending David, A19) | orchestrator |
| [0036](0036-match-economy-and-shop.md) | Match economy and shop: gold per tank (waves near you, bounty + assists, depots, passive), ownership instead of refunds (owned tanks / kits switch for free), shop and item commands validated by the sim with `Shop.check` for the UI and bots, caps by map team size, items on keys 1-4, crew XP on in matches | Accepted (questions in A20) | orchestrator |
| [0037](0037-casemate-model-gun-mount-as-turret.md) | Casemate tank models: the superstructure is `Hull`, the glb's `Turret` node is the gun mount on the real traverse pivot (yaws within the gun arc), `Gun_` variants carry their mantlets; `check_variants.gd` casemate mode measures the muzzle from the hull centre | Accepted | orchestrator |
| [0038](0038-conversion-models-as-family-variants.md) | Conversion models (Jagdpanzer IV, Brummbär, M10) are `Hull_` / `Turret_` / gun parts in the family variants glb selected by the configuration `model` key; a gun id the base turret uses gets `Gun_<gun>_<turret variant>`; check_variants checks casemate configurations in casemate mode | Accepted | orchestrator |
| [0039](0039-baked-tank-textures.md) | Baked per-tank textures: generic Blender post-process `texture_bake.py` on the builder glbs (one 2048² atlas per family, albedo / normal / ORM, camo albedo option), `tank_baked.gdshader` + `<id>_body.tres`, camo per model in models.json; amends 0035 | Accepted (look pending David, A25) | orchestrator |
| [0040](0040-stat-items-and-recipes.md) | Stat items with flat and percent bonuses, recipes (components combine), 6 shared slots, caps per stat | Proposed | David + architect |
| [0041](0041-match-bots.md) | Match bots: `MatchBot` match brain over the duel brain (modes advance / units / fight / capture / assault / defend / recall / heal / trip / shop), roles and lanes by team slot, shop plans per side and role in `ai/builds.json` with caps fallback and no refused requests, heal at held depots, 5v5 seats (`MatchSeats`), `tools/batch.sh match`; matches stall (design levers open) | Accepted (questions in A24) | orchestrator |
| [0042](0042-match-pacing-respawn-super-waves-fountain.md) | Match pacing: respawn grows with match time, stronger waves while holding the enemy depot, HQ heals like a fountain, items as gold sink | Accepted | David |
| [0043](0043-small-fights-first-fight-fits-the-screen.md) | Small fights first: skirmish NvN without waves, engagement range fits the screen (presets), 60 fps required, wrecks do not stop shells, waves cannot push tanks, no trucks; one gameplay layer per play check | Accepted (experiment) | David + architect |
| [0044](0044-hud-themes-map-table-and-faction.md) | HUD themes E (map table / radio) and F (faction skins), switchable in the settings, on the regrouped round-1 layout | Accepted | David |
| [0045](0045-short-range-is-the-game-scale-flat-penetration.md) | Short range is the game's scale (sight ~50 m, gun ranges 35-50 m by class), flat penetration per gun, match distances and wave units at the same scale, 3v3 with light waves on lanes_01 as the next test | Accepted | David |
| [0046](0046-bot-think-phase-stagger-and-frame-budget.md) | The game drops sim time under overload (frame budget) instead of spiralling; bot think stagger built but off (it shifted duel / match outcomes); sim stays on the main thread for now | Accepted | orchestrator |
| [0047](0047-data-at-game-scale-presets-as-multipliers.md) | The data holds the game-scale numbers (50 m sight, class gun ranges, bot distances); range presets short / medium / long are multipliers 1 / 1.4 / 2.0 over it | Accepted | orchestrator |
| [0048](0048-hud-round-2-minimal-plates-alt-overlay-leashed-aim.md) | HUD round 2: HP bars only (100-HP dividers), stats on Alt, own stats and gold in the bottom cluster, own damage only, cursor leashed to range + 10 %, red contour on the aimed target, green thin reload ring, crew picks on C without timeout, wave units pass a blocking tank, Faction default | Accepted | David |
| [0049](0049-world-kit-blocking-look-and-fair-view.md) | World kit: the sim obstacle is the prop silhouette (stretch / tile to the box, deterministic choice by look / aspect / id), props dither out in front of a visible unit (fair view) | Accepted | orchestrator |
| [0050](0050-progression-overhaul.md) | Progression overhaul: tiers by gold (no timers), tank upgrades by XP + gold (hull steps, guns, ammunition), sell tanks at 60 %, farm income, gun power and DPS by tier, flat ricochet chance by class, items with optics | Accepted (numbers first guesses) | David |
| [0051](0051-artillery-mode-on-howitzer-tanks.md) | Artillery mode: the howitzer versions of tanks we have (StuH 42, Pz IV 105, Brummbär, Sherman 105, Churchill 95) deploy with E and shell ~100 m in a high arc with splash; each shot reveals them; a deployed gun may reach past sight; bots do not deploy but react | Accepted (numbers first guesses) | David |
| [0052](0052-face-damage-reduction-item-depots-super-wave-paint.md) | Damage by face front 100 % / side 120 % / rear 150 %; a three-level damage-reduction item (10 / 20 / 30 % overall); depots do not heal (only the HQ); super wave units told apart by paint, not a yellow ring | Accepted | David |
| [0053](0053-tank-upgrade-tree-data-form.md) | Tank upgrade trees in data: hull steps absolute on the family, rounds keyed by id with a kind and a damage multiplier, unlock costs (XP + fee) on the tank, bot buying by a per-role policy, reload share on the tank | Accepted | orchestrator |
| [0054](0054-tank-xp-switch-and-sale-worth.md) | Tank XP is on only when the data has XP costs (old data bit-identical), tree state hashed only when not default, one family worth (price or free-tank price + fees + old upgrade prices) for bounty and sale, no tier timers when `tier_unlock_min` is absent or zero | Accepted | orchestrator |
| [0055](0055-heal-point-behind-hq-kick-from-tanks-lanes-rework.md) | Heal point a little behind the HQ instead of at it; the hit camera kick only from enemy tanks; purposeless low obstacles go; the parallel-lanes map is reworked (bigger, bending lanes, more routes) from a proposal David picks | Accepted (direction) | David |
| [0056](0056-fair-mirrored-skeleton-per-side-map-detail.md) | Maps: a fair mirrored skeleton (lanes, HQs, heal points, bunkers, depots) with per-side detail allowed (inner area, side routes, dressing); a generator fairness check (10 %) replaces strict point symmetry for such maps (amends 0031) | Accepted | orchestrator |
| [0057](0057-david-answers-2026-12-06.md) | David's answers of 2026-12-06: tier 3 howitzers stay mobile, bots hunt arty first, Alt plate shows your bounce chance, Brace not vs splash, keep `clear N %` and F2; build bounce / Brace cues and a nicer shop viewable in the field; items to a separate agent; super waves / wave make-up to a proposal | Accepted | David |
| [0058](0058-match-ui-side-drawer-shop-dock-hud.md) | Match UI: side-drawer shop viewable anywhere (buy at HQ), corner-dock HUD bottom left, Alt plates and reticle readout unchanged with a compact item-bonus block at the edge, reticle unchanged, 1080p judged first; A / B mockups kept for an out-of-match garage | Accepted | David |
| [0059](0059-opt-in-audio-profiles.md) | Opt-in audio profiles: named overlays on the original bank in `view/audio.json` (cues, calibre map, engine), any problem = whole original bank, `--audio-profile=<name>` or Esc -> Settings -> Sound set, default original; first profile `ai` | Accepted | orchestrator |
| [0060](0060-terrain-splat-baked-per-map.md) | Terrain splat baked per map (`tools/bake_splat.sh`, `assets/maps/splat/<id>.res`, staleness key = map JSON + splat config + `BAKE_VERSION`), runtime rasterise as fallback; `gen_maps.py` bakes what it writes | Accepted | orchestrator |
| [0061](0061-crew-voices-local-reference-sets.md) | Crew voice lines of the own crew (view only, `view/crew_voice.json`, Voice bus), Esc -> Settings -> Sound -> Crew voices or `--crew-voice=<id>`; our sets in git (provisional picks), Red Orchestra 2 / War Thunder reference sets local only (never in git, `tools/check_local_only.sh`); default Ours (intercom) | Accepted | orchestrator |
| [0062](0062-front-line-pillboxes-structure-scaling-lanes03-v2.md) | lanes_03 v2 is the Match default (forest blocks, winding flank tracks, 2 x 2 m trees on every generated map); a front line of 4 pillboxes per team gates the depots of its half (never flip); `tank_damage_mult` per structure (front pillbox 0.5, HQ AT bunker 0.75); pillboxes and HQ AT bunkers scale every 5 min; front pillbox hp 600 interim (bot matches don't end yet: open decision) | Accepted (tuning interim) | David / orchestrator |
| [0063](0063-wave-roles-siege-autocannons.md) | Wave roles with identical numbers per slot on both sides: fast car (Kübelwagen / jeep), armoured car, autocannon half-track (replaces MG), AT half-track, light siege (251/9 / M3 75 mm HMC), heavy siege rockets (Maultier / CCKW rocket truck); siege outranges pillboxes only with team vision; splash + bonus vs structures; stand-ins first, models after the play check | Accepted (numbers first guesses) | David |
| [0064](0064-modular-progression-playground.md) | Modular progression playground: own multiple builds, equip within hull capacity, cosmetic factions | Accepted (experiment) | David |
| [0065](0065-modular-visual-progression.md) | One modular starter per side, common Allied paint, T1–T5 hull progression and T3 production cutoff | Accepted (experiment) | David |
| [0066](0066-garage-visual-joins.md) | Modular garage parts are joined by actual mesh contact (turret drops onto the hull, gun slides onto the turret face); overwide mantlets narrowed at the wings only, no uniform scaling | Accepted | orchestrator |
| [0067](0067-garage-only-game-design-models.md) | Garage-only `gx_*` game-design models (own glb, textures, spec; casemates as whole models) fill all 22 T1-T3 garage placeholders; fictional names end "(game design)"; no match / sim use; T4-T5 deferred | Accepted | David / orchestrator |
| [0068](0068-destructible-scenery-villages-lanes03.md) | Destructible scenery (opt-in `breakable` per obstacle, lanes_03 only): lone trees break on tank contact or a direct hit, wall spans breach to an opening, houses collapse to authored ruin remnants with a drive strip; hp per kind in `rules/scenery.json`, direct hits only; lanes_03 centre opened and two village clusters added | Proposed (prototype, waiting on David) | David / orchestrator |
| [0069](0069-village-kit-r2-broken-state-convention.md) | Village kit r2: own Normandy village props (houses, barns, walls, fences, yard) in a separate kit with a view-only manifest `data/view/village_kit.json`; breakable houses / barns ruin at a gable end (`_broken_xn` / `_broken_xp` glbs matching the sim remnant box), broken wall rubble tiles | Proposed (waits on David) | orchestrator |
| [0070](0070-crushing-forest-trees-town-lanes03.md) | lanes_03 round 3: crushing by hull weight and impact speed (class thresholds, shared hit points, dozer blade item), forests as individual destructible trees (trunk colliders, canopy sight / shell blockers, spatial index), animated view-only destruction, a central town with a market square | Accepted for play (merged 2026-12-16) | David / orchestrator |
| [0071](0071-garage-t4-game-design-models.md) | Modular garage tier 4: ten garage-only `gx_*4` models (one per faction and family with hull, turret, gun; autocannon / howitzer as variants-glb parts; four casemates) on David's approved period-inspired themes, fictional names ending "(game design)"; T4 tested not to be a recolour / scaled copy of another tier; T5 deferred | Accepted | David / orchestrator |
| [0072](0072-attached-details-rule.md) | Attached details: markings lie on one flat plate, doors / hatches / visors sit on the armour along their whole outline, stand-offs declared on the spec part (`standoff`); `check_attached.py` checks it, critic packs add grazing close-ups (MODEL_GUIDE 2 rule 19) | Accepted | David / orchestrator |
| [0073](0073-garage-t5-game-design-models.md) | Modular garage tier 5: ten garage-only `gx_*5` models on looks David picked next to real photos (photos lead over the illustrations; Allied heavy hull redesigned; the turretless Allied casemate has its own hull); generic names; photos stay out of git; no placeholder left in T0-T5 | Accepted | David / orchestrator |

# Progression, economy and the match

- Status: ready for the tier 2 sandbox (roadmap Phase 2: tank upgrades); ready for the match loop (Phase 3) except
  the parts marked "later". Numbers below are first guesses for data (`"source": "estimated"`), not code.
- Decisions: [ADR 0019](../decisions/0019-progression-tiers-upgrades-caps.md) (tiers, upgrades, caps), [0021](../decisions/0021-crew-levels-abilities.md) (crew, abilities), [0022](../decisions/0022-support-role-builds.md) (support), [0020](../decisions/0020-ballistic-shells-heat.md) (arcing guns), [0009](../decisions/0009-sides-allies-vs-germany.md), [0012](../decisions/0012-match-length.md), [0016](../decisions/0016-fair-view-vision-range.md)
- Crew and abilities in detail: [crew_abilities](crew_abilities.md).
- **Replaced in live data since 2026-12-03** by the progression overhaul ([progression_overhaul](progression_overhaul.md#steps-1e-1h-tu-flip-data-flip-shop-tree-bots-loadouts-2026-12-03)): tier timers, kits, engines,
  gold-priced gun lines and refunds (sections "Tiers" (the timers), "Buying tanks" (no timers; selling), "Upgrades inside a tank", the
  income values of "Gold"). Those sections are history: the old code paths were removed by `cleanup-old-paths` ([cleanup](progression_overhaul.md#cleanup-of-the-old-paths-cleanup-old-paths-2026-12-04)).

## Goal

A match where every few minutes there is a real decision:
- upgrade the tank you have, or save for the next tier, or skip a tier;
- which gun or armour kit;
- which crew skill;
- which role the team still needs.

It should stay easy to read: gold for being where the fight is, no last-hitting, no armour tables to memorise. A
well-upgraded tank beats a fresh tank of the next tier, but the next tier has the higher ceiling.

## Tiers

**Draft roster: [ROSTER_PROPOSAL](../ROSTER_PROPOSAL.md)** (adopted 2026-11-30, [ADR 0026](../decisions/0026-roster-families-configurations.md)):
chassis families per tier with configurations, Germany vs US/UK, prototypes up to ~1955 at tiers 4-5. The table below
is the older historian grid, kept until `data/rosters/` is rewritten from the proposal.

Tiers 0-5, from 1940 to 1945 (ADR 0009 amendment). Tank lists are data (`data/rosters/<side>.json`: tier -> role ->
tank ids, plus `planned` tanks without a data file yet). Draft grid, researched:

| Tier | Germany | Allies (US / UK / USSR) |
|---|---|---|
| 0 | light Pz II F | light M3 Stuart, Crusader III, BT-7 |
| 1 | light Pz 38(t); medium Pz III J; TD Marder III; support Sd.Kfz. 251/7 Pionier | light M5A1 Stuart, T-70; medium M3 Lee, Valentine III; heavy Matilda II, KV-1; TD M3 GMC, SU-76M; support Matilda Scorpion |
| 2 | light Puma (Sd.Kfz. 234/2); medium **Pz IV G**; heavy Brummbär (game role call); TD StuG III G; support Bergepanzer III (gun game-made) | light M8 Greyhound; medium **M4A1 (75)**, Cromwell, T-34-76; heavy Churchill VII; TD M10, SU-85; support M32 ARV |
| 3 | light Sd.Kfz. 234/4; medium Panther A; heavy **Tiger I**; TD Jagdpanzer IV; support Bergepanther | light M24 Chaffee; medium Comet, Firefly, T-34-85; heavy M26 Pershing, IS-1; TD M36, SU-100; support Churchill AVRE |
| 4 | light Leopard (game-made, VK 16.02 cancelled 1943); medium Panther II (prototype); heavy Tiger II; TD Jagdpanther; support Bergepanzer Tiger (P) | light T-80 (game-made numbers); medium T-44, Centurion I; heavy IS-2, Super Pershing; TD ISU-152; support Pershing ARV (game-made) |
| 5 (rare) | heavy Maus (prototype); TD Jagdtiger | heavy IS-3; TD T28/T95, Tortoise (prototypes) |

Bold = has a data file; the rest are `planned` entries in [data/rosters](../../data/rosters/germany.json) (historian
2026-11-30, refs per entry). Moved from the first draft: Cromwell and T-34-76 to tier 2, Firefly and SU-100 to
tier 3, Bergepanther to tier 3, Pershing to heavy. Empty cells (no fitting vehicle): Germany heavy 0-1, medium 0/5,
TD 0, support 0/5, light 5; Allies TD / support 0, light / medium 5.

- **Roles**: light/scout, medium, heavy, TD, support. Every role continues up the tiers where history allows. Gaps
  may be filled with variants or game-made versions (`"source": "game"`).
- **Unlock** (superseded: since `timers-off`, 2026-12-03, the live data has no tier timers, every tier is open from the start, [as built](progression_overhaul.md#tier-timers-off-in-live-data-timers-off-2026-12-03)): `tier_unlock_min` per tier on the match clock. First guesses for a ~40 min match: 0, 4, 9, 15, 22 and
  30 min. Prototype matches of 15-20 min stop at tier 2-3.
- **Price** per tank (`price`) rises steeply by tier; tier 5 is very expensive.

## Buying tanks

Since [ADR 0026](../decisions/0026-roster-families-configurations.md): you buy a **family** (its stock configuration);
its other configurations (gun lines, engineer variants that keep the hull) are bought inside it and swapped at the HQ
for free; caps check the active configuration's role; owned earlier tanks stay usable. A **conversion with its own role and
hull is a family of its own** (ADR 0026 amendment 2026-12-01: Jagdpanzer IV, Brummbär, M10 now; M32, M36, Bergepanther and
the like later): its own tier, price, role cap and configurations, bought with `buy_tank` like any tank; owning the parent
family does not own it.

- Everyone starts in a **tier 0 light tank** (pick one of the side's tier 0 tanks).
- At the HQ shop you can buy **any tank of an unlocked tier, in any role**. Skipping tiers is allowed.
- A new tank starts **stock**:
  - its own default gun, hull step 1, the default round;
  - full HP, at the HQ.
- Earlier tanks and their upgrades stay owned; you switch back at the HQ for free, so there is no refund (the old 60 %
  `upgrade_refund` was dropped, [ADR 0036](../decisions/0036-match-economy-and-shop.md)). The crew carries over ([crew_abilities](crew_abilities.md)).
- **Team composition caps** (`data/economy.json` `caps`, by team size): first guess per 5 players 1 heavy, 1 TD,
  2 medium, 1 light-or-support; tier 5 at most 1 per team; light and medium uncapped at tier 0-1. A tank over the cap
  is greyed out with the reason. Caps count tanks currently owned, including dead players waiting to respawn.

## Upgrades inside a tank

> Replaced: hull steps, XP + fee gun lines and rounds ([progression_overhaul](progression_overhaul.md#steps-1e-1h-tu-flip-data-flip-shop-tree-bots-loadouts-2026-12-03)). The text below is history: kits, engines and gold gun lines were removed from code and data by `cleanup-old-paths`.

Each tank's data lists its upgrade options (`upgrades` in `data/tanks/...`). Their items live in `data/guns/` (guns),
`data/kits/` (armour kits) and `data/engines/` (engines). All are bought with gold at the HQ.

- **Guns**:
  - A **line** in order (e.g. Pz IV: 7.5 cm KwK 37 L/24 HEAT, arcing -> KwK 40 L/48; the L/43 left the game
    2026-11-30, its data file is unused), plus **sidegrades** where they change the style (e.g. M4: 75 mm M3 -> 76 mm M1,
    or the 105 mm M4 howitzer firing HE, arcing).
  - Owned guns can be swapped at the HQ for free.
  - Guns may be invented for balance (`"source": "game"`); the model builder makes the barrel.
- **Armour kit**, one slot, pick **front** or **side**:
  - front: bolted plates, spare track links, sandbags; adds mm to the front faces;
  - side: Schürzen, side plates; adds mm to the side faces, and later more vs HE/HEAT.
  - Each adds weight: -speed / -acceleration (data). Swap at the HQ for free (both kits stay owned, ADR 0036).
- **Engine**: one or two levels: +speed, +acceleration, a small +turn rate.
- **Visible on the model** ([ADR 0024](../decisions/0024-upgrades-change-the-model.md)): the gun barrel, and where history did it a
  whole **turret variant** (e.g. M4 76 mm -> T23 turret). Kit parts (Schürzen, plates, sandbags) are visible, or a
  whole **hull variant** (e.g. M4 front kit -> welded M4A2 hull). Hit boxes follow the variant. Armour is one set
  per tank ([ADR 0023](../decisions/0023-one-armour-set-per-tank.md)); kits add to its front or side.
- **Elite vs next tier** (batch targets):
  - **elite tier N vs stock tier N+1**: 55-65 % for the elite tank;
  - **elite tier N+1 vs elite tier N**: >= 70 %;
  - **stock vs elite of the same tank**: >= 75 % for elite.

## Gold

All values in `data/economy.json`.

- **Waves**: gold for every enemy wave unit destroyed within `wave_share_radius_m` (60 m) of you, split among the
  allied tanks in that radius. No last-hit needed.
- **Kills**:
  - the victim's **bounty** goes to the killer;
  - tanks that dealt damage within `assist_window_s` (15 s) share `assist_share` (50 % of the bounty).
  - Bounty = `bounty_base + bounty_worth_mult * worth`, where worth = tank price + upgrades owned.
- **Depots**: each held depot pays every tank of the holding team `depot_income` every `depot_tick_s`.
- **Passive**: the `passive` block: whole gold every `tick_s`, rising by steps with the clock, capped.
- **Pacing target** (prototype, 15-20 min): tier 1 soon after it unlocks; a gun upgrade or a tier 2 tank by ~10 min.
  Batches report the gold curve per player.

## Shop

You buy at your HQ (inside `shop_radius_m`); depot shops come later. B opens the drawer anywhere, but away from the HQ it is view only ([as built](#match-shop-drawer-shop-redesign-2026-12-06)). Shop actions are discrete sim
commands, validated by the sim (range, gold, gates, caps) and logged:
- `buy_tank`
- `buy_upgrade`
- `equip_gun`
- `equip_kit`
- `buy_item`
- `sell_item`

Shop panel tabs: **Tanks**, a tier x role grid with lock reasons; **Upgrades** for this tank (guns line and
sidegrades, kit, engine); **Items**.

## Inventory items

Generic, **6 shared slots**, keys 1-6 (`data/items.json`), with stat items and recipes ([ADR 0040](../decisions/0040-stat-items-and-recipes.md); as built: [overhaul spec, step 3](progression_overhaul.md#step-3-match-items-sim-2026-12-03)); the first items were:
- **Repair kit**: heals over a few seconds, cancelled when hit.
- **Binoculars**: +sight while standing still, after a short delay.
- **Mines** (later).
- **Call-ins** (later, [call_ins](call_ins.md)).

Smoke is an ability now ([crew_abilities](crew_abilities.md)).

## Support builds

Detail: [ADR 0022](../decisions/0022-support-role-builds.md).

- **Who builds**: support tanks only, from a build menu (keys 5-8, or the ability wheel). Data:
  `data/builds.json` gives cost, build time, HP, cap per player and decay.
- **What**:
  - an AT gun emplacement: a static gun with arc, sight and armour;
  - a sandbag wall: low cover;
  - tank traps: block movement only;
  - an AA emplacement (later, with call-ins).
- **Build rules**: placement on free ground in sight of the builder, not inside the enemy half's depot radius.
- **Gold**: destroying an emplacement gives gold like a wave unit.

## Death and respawn

You respawn at your HQ after `respawn_s[tier]` (first guess 8 s at tier 0, up to 25 s at tier 5). You keep tank,
upgrades, crew, items and gold. The killer gets the bounty. The wreck stays as an obstacle (existing rule).

## Waves

Every `wave_interval_s` (30 s) each HQ sends a wave along each lane path. Units live in `data/units/` and use the
same combat rules (armour, ballistics, sight). **Wave roles ([ADR 0063](../decisions/0063-wave-roles-siege-autocannons.md),
2026-12-09, sim + data built in task `wave-roles`, see [As built](#wave-roles-adr-0063)):** each slot has a role and **identical numbers on both sides** (only model,
paint and sound differ):
- **Fast**: Kübelwagen / Willys jeep, MG; arrives first, soaks structure fire, cheap gold.
- **Armoured car**: Sd.Kfz. 222 / M8 Greyhound.
- **Autocannon half-track** (replaces the MG half-track): Sd.Kfz. 251/17 (2 cm) / M15A1 (37 mm); magazine bursts,
  clears waves, chips light tanks and sides.
- **AT half-track**: Sd.Kfz. 251/22 (PaK 40) / T48 GMC (57 mm), every 3rd wave. Drives with the wave, stops when an
  enemy is in sight and fires; slow traverse, narrow arc, fragile (David 2026-11-30: guns on half-tracks instead of
  towed guns).
- **Light siege**: Sd.Kfz. 251/9 Stummel / M3 75 mm HMC, every 3rd wave (offset from the AT half-track): HE with
  splash, bonus damage vs structures.
- **Heavy siege**: Panzerwerfer 42 Maultier / 4.5 in rocket truck (CCKW), from minute 7 (data `from_s` 420; ADR said ~8-10, balancer pass): rocket salvo, wide
  scatter, big splash, heavy bonus vs structures, weak vs one tank.
- **Siege reach:** siege weapons outrange the pillboxes (~60-65 m vs 50 m) but see only ~40-45 m; past their own sight
  they fire only at targets their team sees.
- Every new slot has its own model (task `wave-models`, 2026-12-10; [art_style](art_style.md#as-built)); a unit without a model entry draws a def-sized box.

Before ADR 0063 (the old slots; their unit defs and `sides` entries stay, no composition spawns them):
- **Half-track**: Sd.Kfz. 251 / M3, MG only; hurts waves and open tops.
- **Truck**: Opel Blitz / GMC CCKW, unarmed supply vehicle; gives gold when destroyed. **Out of the waves for now** (ADR 0043: not in `composition`; def, model and slot stay).

Waves grow with the clock (`wave_growth`) and get later-war units in later tiers' time bands. The **wave brain**
(sim/ai) is simple:
- follow the lane path;
- stop and shoot when an enemy is in sight and in range;
- target priority: wave units, then emplacements, then tanks (per role the order can differ: `weapon.target_priority`, see As built).

Waves give gold, not bounty.

## Depots and HQ

- **Depot** (one per lane per side half):
  - **Capture**: only your tanks within `capture_radius_m` for `capture_s`; contested pauses it, leaving decays it.
  - **Effects**: pays income (and XP, super waves). It does **not** heal since [ADR 0052](../decisions/0052-face-damage-reduction-item-depots-super-wave-paint.md) (`depot_heal_per_s` 0 = off; the code path stays); only the HQ fountain heals.
  - **Defence**: one AT bunker.
- **HQ**: big HP and two AT bunkers. It can only be damaged once its side's depot on that lane is lost (data switch
  `hq_needs_depot`). The shop and respawn are at the HQ. Destroying it wins.

## Map (Phase 3)

Maps by team size ([ADR 0029](../decisions/0029-maps-by-team-size.md)): `lanes_02` (two parallel lanes, the match default since 2026-12-01) and
`lanes_01` for 5v5 ([proposal](../proposals/map_lanes_01.md)),
`front_01` for 8v8-10v10 with supply / repair / observation objectives ([proposal](../proposals/map_sizes.md)). The HQ
can be attacked once one of its side's depots is lost; no forward respawn at first.

- `data/maps/lanes_01.json`: ~600 x 300 m.
- **Lanes**: one main lane (road, hedges, houses, low walls) and one flank route (open fields), joining at each HQ.
- **Points**: depots and HQs; lane paths as polylines; spawn and shop radius at the HQ.
- **Cover**: spaced for 40-70 m fights; heights per obstacle (ADR 0020); mirrored for fairness; greybox first.
- **Terrain** ([ADR 0031](../decisions/0031-map-terrain-objectives-schema.md)): water blocks tanks only (fords and
  bridges are gaps), cliffs block movement, sight and shells; canyons and ridges give hidden flanks under the fog.
- **Objectives in the map file**: HQ, depot, supply, repair, observation, bunker and spawn sites with a team (or
  neutral), a radius and a label; lanes as named polylines. Built greybox state: [As built](#maps-31--31b-greybox-2026-11-30).

## View (game/)

- **HUD**: gold, match clock, tier, crew level; Q/E and 1-6 with cooldowns.
- **Shop panel**: as above.
- **Minimap**: lanes, depots (owner, capture progress), HQs, allies, emplacements, waves. Enemies show only while
  your team sees them.
- **World**: capture ring, respawn timer, kill feed with bounty, gold and XP pop-ups.

## Bots (match brain)

- **Build data** (`data/ai/builds.json`): which tank to buy at which gold and tier, the upgrade order, crew skill
  picks, ability use and support builds.
- **Lanes and fights**: lane choice by role. They follow their waves and retreat to heal below `retreat_hp_frac`.
- **Depots and targets**: capture and contest depots; focus the lowest-HP visible enemy.
- **Fairness**: the same sight, commands, caps and shop rules as players. The duel brain still runs the tank
  fight; arcing guns aim through the shared ballistic helper.
- **Built (3.7)**: [Match brain as built](ai_and_balance.md#match-brain-37-sim) (`MatchBot`, `data/ai/match.json`, `builds.json` `shop`).

## Sim additions

- **Tank composition**: `TankDef` built from base data plus equipped gun, kit, engine and crew modifiers. It is
  rebuilt at the HQ and deterministic.
- **Typed entities**: `UnitState` for waves, emplacements, bunkers and HQ / depot buildings, in deterministic id
  order.
- **`MatchState` gains**: gold, XP and level per seat, the clock, depots, HQs, waves, emplacements, smoke areas and
  statuses.
- **New events**:
  - economy: `gold`, `bounty`, `xp`, `level_up`;
  - shop: `bought`, `equipped`;
  - match: `capture_progress`, `captured`, `wave_spawned`, `unit_destroyed`, `built`, `respawn`, `hq_destroyed`,
    `match_ended` (closes B009 in [BUGS](../BUGS.md));
  - abilities: `ability_used`, `status_applied`, `status_ended`.

## Tests

- **Shop**:
  - buy, refuse (gold, range, gate, cap), skip a tier;
  - refunds; gun swap;
  - kit front vs side changes the face mm and the speed.
- **Gold**: wave share split, assist window edges, bounty formula, depot ticks, passive growth.
- **Support**: build placement rules, decay, caps.
- **Waves**: schedule and growth, path following, AT gun deploy, target priority.
- **Depots and HQ**: capture, contest, decay, heal, HQ immunity switch, `match_ended`.
- **Respawn**: timer by tier.
- **Determinism**: a whole 3v3 bot match twice gives an identical log and hash; a different seed differs.

## Batch metrics (`tools/batch.sh match`)

- **Outcome**: win rate per side (per seat in mirror mode), match length.
- **Per player**: gold and XP curves; tank buys (tier, time, skipped tiers); upgrades bought.
- **Teams**: role mix and cap hits; kills by role and tier; depot holding time.
- **Snowball**: gold lead at 8 min against the win rate.
- **Duel batches**: elite vs stock and elite N vs stock N+1 ([targets](#upgrades-inside-a-tank)).

## Open

- Asymmetry model, final ([QUESTIONS](../QUESTIONS.md) Q1).
- Depot shops and respawns (later).
- Exact unlock times after the first match batches.

## As built

### Data (2.1, tier-data, 2026-11-30)

Schemas and validator checks: [data/README](../../data/README.md) (tank `price` / `upgrades` / `abilities`, gun
`arcing` / elevation / `barrel_length_m` / `default_ammo` / `ammo.heat`, `kits/`, `engines/`, `rosters/`). Tank
`tier` may be 0; roles add `light` and `support` (`scout` = legacy alias of light). All game values are first
guesses (`estimated` / `game`), clean round numbers per the [ADR 0003 amendment](../decisions/0003-numbers-in-data-history-then-fun.md); real values under `historical`.

The tank's `gun` key is the **stock gun** (B044, validator; done in 2.2): pz4g's is now `kwk37_l24`, the duel gets its
L/48 through `view/duel.json default_loadouts`. See [Loadouts and tank composition](#loadouts-and-tank-composition-22-ballistics).

| Gun | Ammo / game pen (mm, game m 0/50/100/150/200) | Damage | Reload s | Shell m/s | Arcing | Elev. deg | Barrel m | Price |
|---|---|---|---|---|---|---|---|---|
| `kwk37_l24` (pz4g stock) | HEAT flat 100 | 120 | 5.0 | 110 | yes | -10/+20 | 2.05 | 0 |
| `kwk40_l43` (unused since 2026-11-30: no configuration fits it) | AP 115/105/95/80/70 | 100 | 4.0 | 235 | no | -10/+20 | 3.8 | (400) |
| `kwk40_l48` (`long_75`'s only gun) | AP 122/111/98/85/74 (unchanged) | 100 | 3.8 | 250 | no | -10/+20 | 4.12 | 0 (inside `long_75`, 400) |
| `m3_75` (m4_75 stock) | AP 92/84/76/69/62 (unchanged) | 100 | 3.5 | 200 | no | -10/+25 | 2.80 (B057, was 2.95) | 0 |
| `m1a1_76` | AP 110/105/100/90/85; APCR (M93) 200/180/150/130/105 | 100 | 4.0 | 250 | no | -12/+25 | 4.2 | 600 |
| `m4_105` (sidegrade) | HE flat 50 | 200 | 7.0 | 90 | yes | -10/+35 | 2.85 | 500 |
| `kwk_105_pz4` (game fit, 2.1b) | HE flat 50 (mirrors `m4_105`) | 200 | 7.0 | 90 | yes | -10/+35 | 2.85 (estimated) | 500 |

Lines (the prices are now the configurations' and gun lines', see [Families and configurations](#families-and-configurations-21b)): pz4g L/24, and L/48 as `long_75`'s only gun; m4_75 M3 -> 76 mm M1A1, and M3 -> 105 mm M4 (sidegrade).

| Kit | Adds (game mm) | speed / accel | Price | Real |
|---|---|---|---|---|
| `pz4_front_plates` (front) | front +10 (whole tank, ADR 0023; was hull +10 / turret +5) | 0.97 / 0.95 | 250 | spare track links (the 30 mm bolted plate is already in the 80 mm base) |
| `pz4_schuerzen` (side) | side +10 | 0.95 / 0.90 | 300 | 5 mm hull, 8 mm turret skirts; HE/HEAT effect later |
| `m4_front_applique` (front) | front +5 | 0.95 / 0.95 | 300 | track links, sandbags, patch plates |
| `m4_side_applique` (side) | side +10 | 0.97 / 0.95 | 250 | 25 mm welded patches over about half the side |

Engines (`source: game`, price 250 each): `pz4_hl120_tune`, `m4_r975_tune`: speed x1.05, accel x1.10, turn x1.05.
Tank price 1500 both. Abilities E (2.1, now per configuration, see 2.1b): pz4g `vision_port_shot` (Zeiss TZF optics; NbK 39 smoke dischargers dropped in
1943), m4_75 `apcr_burst` (US HVAP; smoke mortar rejected as a duplicate of the medium Q). Reasons in each tank's
`historical.abilities_note`. Open points: [BUGS](../BUGS.md) B042-B045.

### Loadouts and tank composition (2.2, ballistics)

> History: the `upgrades.guns` form, kits and engines below were removed by `cleanup-old-paths`; today's composition order and loadout keys are in [progression_overhaul part B](progression_overhaul.md#part-b-composition-and-tree-shop) and [data/README](../../data/README.md).

Code: `sim/core/match_setup.gd`, `match.gd`, `sim/tank/tank_def.gd`; tests `tests/sim/test_loadouts.gd`.

```gdscript
var setup := MatchSetup.new()
setup.add_seat(team, tank_id, {"gun": "kwk40_l48", "kit": "pz4_schuerzen", "engine": "pz4_hl120_tune"})   # every key optional
setup.set_seat_pen_mult(seat_index, 0.98)   # balance knob: scales that seat's gun penetration (batch --pen-mult-b)
var def := TankDef.compose(db, tank_id, loadout, rules, pen_mult := 1.0)   # pure; what Match builds per seat
TankDef.check_loadout(db, tank_id, loadout) -> PackedStringArray            # what Match.check_setup reports
```

- **Composition** (`TankDef.compose`), numbers only from data: the **gun** is the loadout gun, else the stock gun
  (`upgrades.guns` entry with `stock: true`; a tank without `upgrades` has its `gun`); the gun's `barrel_length_m` replaces the
  tank's `shape.muzzle.barrel_length_m`. The **kit**'s `armour_add` is added to the face mm (and `roof`) of the one armour set,
  `speed_mult` scales `max_fwd` and `max_rev`, `accel_mult` the acceleration. The **engine**'s `speed_mult` scales `max_fwd` /
  `max_rev`, `accel_mult` the acceleration, `turn_mult` both turn rates. Optional `shape_override` (ADR 0024) on the gun, then on
  the kit, replaces keys of `shape.hull` / `shape.turret` (the hit boxes, bound radius and turret top follow). `TankDef.loadout`
  records the ids.
- **Validation**: an invalid loadout (unknown key, an id that is not in the tank's `upgrades.guns` / `kits` / `engines`, a gun
  other than its own for a tank without `upgrades`, any kit / engine for such a tank) makes `Match.check_setup` return an error
  (`m.errors`, the match has no tanks; no `push_error`); the batch tool prints it and exits 1. Shop rules (`requires`, price) are
  not checked at setup, they are the shop's.
- **Determinism**: the loadout ids are in `TankState.hash_into`, so another loadout is another match hash; the same setup and seed
  give the same match. Seats with the same tank, loadout and pen multiplier share one def.
- **Duel scene**: `view/duel.json default_loadouts` (`pz4g` -> `kwk40_l48`, `m4_75` -> `m3_75`) is passed to `add_seat`, so
  the duel plays as before the stock-gun change. The pz4g model is the L/48 one: with another gun its muzzle point is the data
  barrel length (view job later).

### Families and configurations (2.1b)

ADR [0026](../decisions/0026-roster-families-configurations.md) / [0028](../decisions/0028-configurations-inside-the-tank-file.md).
Schema and validator: [data/README](../../data/README.md#families-and-configurations). Code: `sim/tank/tank_configs.gd`
(`TankConfigs`, pure statics shared by the validator and `TankDef`), `tank_def.gd`, `tank_state.gd`, `sim/data/data_db.gd`;
tests `tests/unit/test_data_db.gd`, `tests/sim/test_loadouts.gd`.

```gdscript
TankConfigs.list(tank_data) -> Array                    # explicit `configurations`, else one implicit "stock"
TankConfigs.get_config(tank_data, id) -> Dictionary     # {} if none
TankConfigs.stock_id(tank_data) -> String               # the built stock configuration ("stock" when implicit)
TankConfigs.stock_gun_id(tank_data, config_id) -> String
TankConfigs.loadout_problems(tank_data, loadout) -> PackedStringArray   # shared by TankDef.check_loadout and the view/duel.json check
var def := TankDef.compose(db, "pz4g", {"configuration": "long_75", "gun": "kwk40_l48"}, rules)
# def.role, def.ability_e, def.model_hull, def.model_turret, def.loadout["configuration"]
```

- **Loadout** = `{configuration?, gun?, kit?, engine?}`: no configuration = the stock one, no gun = that configuration's stock
  gun; a gun must be in the configuration's `guns`, a kit / engine in the family's `upgrades` and not excluded by it; an unknown or
  planned configuration is an error. A tank without `configurations` has the implicit `stock` configuration (`tiger1`, `pz4h`,
  fixtures). `--loadout-player` / `--loadout-a` take `configuration=ID` too.
- **Composition order**: family -> configuration (`shape`, `casemate` + `gun_arc_deg`, `armour_add`, `mobility` multipliers incl.
  `traverse_mult`) -> gun (`barrel_length_m`, `shape_override`) -> kit (`shape_override` wins, `armour_add`, speed / accel) -> engine.
  The configuration id is in `TankState.hash_into` (the pinned golden hash of `test_shells.gd` was re-pinned for it); `Match`
  shares a def only for seats with the same tank, configuration, gun, kit, engine and pen multiplier.
- **Tier 2 configurations** (the old gun prices became the configuration prices, no balancing):

| Family | Configuration | Role | Price | Gun line | E | Model / other |
|---|---|---|---|---|---|---|
| `pz4g` | `short_75` (stock) | medium | 0 | `kwk37_l24` | `quick_lay` | `game_fit` |
| | `long_75` | medium | 400 | `kwk40_l48` (stock, the only gun; was L/43 stock + L/48 for 600) | `vision_port_shot` | |
| | `howitzer_105` | medium | 500 | `kwk_105_pz4` | `demo_shot` (`deploy` since `arty-match`) | turret `pz4_105` (no model yet: the view keeps the base turret), `game_fit` |
| | `engineer` | support | planned | | `rapid_construction` | the Jagdpanzer IV and the Brummbär are tank families of their own since the split (below) |
| `m4_75` | `gun_75` (stock) | medium | 0 | `m3_75` | `stabilizer` | |
| | `gun_76` | medium | 600 | `m1a1_76` | `hvap` (the gun's M93 `ammo.apcr`) | turret `t23`, turret box 2.47 x 2.06 x 0.78, `box_offset_m` -0.01 |
| | `howitzer_105` | medium | 500 | `m4_105` | `demo_shot` (`deploy` since `arty-match`) | turret `m4_105`, turret length 2.21, `box_offset_m` 0.06, `game_fit` |
| | `jumbo`, `firefly` | heavy / medium | planned | | none, none | `candidate`; the M10 is a tank family of its own since the split, M32 / M36 are planned families |

- **B057 data part** (art_style "Upgrade variants"): `m3_75` barrel 2.95 -> 2.80; `m4_front_applique` `model.hull` `m4a2`,
  `model_parts` `["track_links"]`; `m4_side_applique` hull width 2.82; `pz4_schuerzen` hull width 3.33 and turret 2.55 x 3.05,
  `box_offset_m` -0.37 (kit `shape_override`s). The turret variants are configuration `model.turret`, not gun keys.
- **Rosters** are families per tier (`data/rosters/<side>.json`, from [ROSTER_PROPOSAL](../ROSTER_PROPOSAL.md)): only `pz4g` and
  `m4_75` were built at that time (since then the whole tier 0-2 and the three conversions), the rest planned families with planned configurations; Allies are US / UK only. `tiger1` and `pz4h` are
  not in the roster.
- Not done here: the ability ids are not looked up (`data/abilities.json` is the abilities-crew task); the art check script
  `assets/source/tanks/check_variants.gd` still reads `upgrades.guns` ([BUGS](../BUGS.md) B063).

### Tier 0-2 pickers and greybox view (content-data-t0-2, game/ only)

- **Pickers** (`game/ui/roster_picker.gd`, `RosterPicker`; used by `LoadoutPanel`, so the start panel, the pause-menu
  loadout and the bot's tank): the tank list is every family of `rosters/<side>.json` (allies first), by tier then roster
  order, as "T1 UK · Crusader". A roster entry `{id}` is **built** (its tank file exists; configurations come from the file,
  a `planned` configuration is listed greyed "(later)"); an entry with `planned: true` is listed greyed "(later)" with its
  roster configurations and cannot be picked. Tank files no roster lists (`pz4h`, `tiger1`) are still offered as built
  families of their file's tier. The bot takes any built family + configuration + gun of its configuration, like the player.
- **Greybox** (`TankView`, `GreyboxMesh`): the hull is a prism of `TankDef.hull_profile()` (full length / width / height,
  front and rear lean-back, front faces in the nose colour), the tracks the same profile cut at the track height, the turret
  box spans `ring_height_m` .. + height (none on a casemate), the barrel sits at `muzzle.height_m`; it is the hit box picture.
  **Rule:** a configuration of a modelled family that has no model part of its own (`model.hull` / `model.turret`) and is a
  casemate, overrides `shape.hull`, or overrides `shape.turret` is drawn as the greybox, not the base Pz IV / Sherman glb
  (`TankView.config_needs_greybox`; the conversions had it while they were configurations, they all have their own parts now and are their own tanks). `TankView.setup` takes the raw configuration for it.
- **ALT cards** (`hud.json stat_cards`): the composed armour / HP (configuration `armour` / `hp` included), a magazine line
  (rounds x damage per round, interval, clip reload) and "Casemate, arc ±N°". The sandbox gun lines show "x N" damage and the
  magazine for a magazine gun.

- **Configuration `armour` / `hp`** (content-data-t0-2, `TankDef._apply_configuration`): a built configuration may set `armour` (a full
  replacement set, same form as the tank's) and `hp` (replaces the tank's hp); applied before `armour_add`. The conversions
  (Jagdpanzer IV, Brummbaer, M10) used them with `shape`, `casemate`, `gun_arc_deg` until the split (2026-12-01); no shipped file does now, the mechanism stays (fixture tests). Tests: `tests/sim/test_loadouts.gd`.

### Maps (3.1 / 3.1b greybox, 2026-11-30)

Built for a look and a drive; the match loop (waves, capture, gold, HQ damage) is still to come.

- **Schema**: obstacle `terrain` (`water` / `cliff`), view-only `look` and `ground`, `lanes`, `objectives`
  ([data/README](../../data/README.md#mapsidjson), [ADR 0031](../decisions/0031-map-terrain-objectives-schema.md)).
  `MapDef` gains `water`, `ground`, `lanes` (`LaneDef`), `objectives` (`ObjectiveDef`, team -1 = neutral),
  `objectives_of_kind()`. Water is a separate list (collision and bot steering only); cliffs are `high` obstacles.
- **Maps** (generated, point-symmetric: `tools/maps/gen_maps.py`; plans by `tools/maps/render_map.py`):
  - `front_01` 900 x 600 m: north road, centre bridge, south hedgerow lanes; river with a bridge and two fords;
    6 depots with pillboxes, 2 HQs with 2 AT bunkers each, supply / repair / observation pairs; villages, woods
    (72 trees), hedges, hull-down walls; a canyon and a ridge per half plus rock outcrops at the fords.
    Starts `hq`, `free_roam`, `bridge_duel`.
  - `lanes_01` 600 x 300 m from the draft: village road + S-field, 2 depots, HQ bunkers, a ridge per half for a hidden
    flank. Starts `hq`, `free_roam`, `mid_duel`.
  - `lanes_02` 600 x 300 m (ADR 0029 amendment 2026-12-01, parallel lanes): `lane_north` / `lane_south` fork out of
    each HQ (diagonal to z = -75 / +75, then straight) and meet only at the HQs; two 15 m cliff walls (x -175..175, one along
    each lane; 2026-12-02, replacing the 60 m ridge) hide an **inner route** ~40 m wide between them (not a wave lane;
    S bend, centre z +8 west / -8 east; a 60 m clearing at |x| < 20 with a hedge, low walls and a ruined barn), with
    20 m openings in both walls at x = ±80 (sandbags on the lane side) and a 20 m throat at each HQ end (x = ±175); one depot per lane per half at x = ±130 (4, each with a
    pillbox), one HQ AT bunker per lane mouth; village cover on team 0's north half, hedges / fields / a copse on its
    south half (mirrored). Starts `hq` (5 places per team), `free_roam`, `mid_duel` (both on lane_north). The start
    panel's Mode Match default (first map in `duel.json` `maps` that seats the Teams size); `tools/batch.sh match`
    and the tests keep `lanes_01` as their default (`--map lanes_02`). Bots split by role as on lanes_01 (lane 0 =
    north for both teams) and use neither the openings nor the inner route (B186).
  - Medium (11.5 m/s) scripted drives HQ to HQ: front_01 outer lanes 91 s, centre 66 s; lanes_01 road 43 s, S-field 63 s;
    lanes_02 each lane 52 s, the inner route end to end 41 s (465 m; a shortcut, no fork diagonals), lane to lane
    straight through one opening 13.5 s, north lane -> opening -> route -> other opening -> south lane 29.9 s (`tests/sim/test_maps.gd`).
- **Effects**: the repair yard heals any living tank inside its ring at `heal_frac_s` (front_01: 2 %/s; a third heal
  source next to Repair Aura and Field Repairs). Depots, HQs, supply and observation are **drawn only** (no capture,
  ownership, gold, spotting or HQ gate yet). No `rough` terrain.
- **View**: start panel map choice and opponent `none` (one-seat match); ground decals, road strips with lane names,
  water, rock cliffs, trees (MultiMesh), the structure glbs at bunker / pillbox / sandbag / tank-trap sites, objective
  rings and labels in team colour, minimap (M) with enemies only when seen, camera focus kept inside the map
  (`data/view/world.json` `map`, `minimap.json`, `duel.json` `maps`). `--map=`, `--fps-log`.


### Match core (3.1-3.3, sim)

Code: `sim/units/` (`unit_def.gd`, `unit_state.gd`, `depot_state.gd`, `match_rules.gd`, `lane_path.gd`, `match_world.gd`, `waves.gd`, `unit_fire.gd`,
`depots.gd`, `respawn.gd`, `units.gd`), `sim/ai/wave_brain.gd`, and additions to `match.gd` / `match_state.gd` / `match_setup.gd`, `shells.gd`, `shell_state.gd`,
`collision.gd`, `vision.gd`, `vision_shape.gd`, `abilities.gd` (depot heal), `tank_state.gd` / `tank_def.gd`, `data_db.gd`. Data: `data/units/*.json`
(8 wave vehicles + `at_bunker`, `pillbox`, `hq`) and `data/rules/match.json` ([schema](../../data/README.md#unitsidjson-and-rulesmatchjson-match-core)).
Tests `tests/sim/test_match_core.gd` (45), `tests/unit/test_data_units.gd` (8). Headless smoke: `tools/match_smoke.sh [--map lanes_01] [--minutes 3]
[--seed 1] [--tanks 0|1|2] [--print-events]` (idle tanks, waves fight each other; prints event counts, depots, winner, state hash).

**Switch.** `MatchSetup.match_rules = true` (default false). With it off nothing changes: no new state is hashed (`TankState`, `ShellState` and `MatchState` add
their new fields to the hash only when set / in match mode; the pinned golden hashes are untouched). `Match.check_setup` reports an error when the map has no
lanes / HQ / spawn / depot for a team, a structure objective has no obstacle of the same id, or `rules/match.json` is missing (`duel_arena` is no match map).

**State** (`MatchState`, all hashed in match mode): `match_mode`, `units: Array[UnitState]` (ascending id; structures 0..n-1 in map objective order, wave vehicles after),
`next_unit_id`, `depots: Array[DepotState]`, `winner` (-1 running), `team_sides`, `next_wave[team]`; helpers `unit(id)` (binary search, null when gone),
`structure_of_obstacle(obstacle_id)`, `hq_of(team)`, `depot(id)`. Not state: `match_rules` (`MatchRules`), `unit_defs`, `lane_paths[team][lane]` (`LanePath`).
- `UnitState`: `id`, `team`, `def` (`UnitDef`), `def_id`, `pos`, `heading`, `prev_pos` / `prev_heading` (interpolate), `speed`, `gun_yaw`, `hp`, `max_hp`, `alive`,
  `released` (false while a spawned unit waits for its release tick: not on the map, not hit, not seen, not drawn), `lane` / `wave` (-1 for a structure), `path_s`,
  `reload_left_s`, `deploy_left_s`, `target_kind` (`""` / `unit` / `tank`) + `target_id`, `killed_by_tank` / `killed_by_unit`, `death_tick`, `objective_id` (structures: the map
  objective id = the obstacle id), `is_active()` (alive and released), `is_structure()`, `hull_obb()`, `footprint()`, `muzzle()`. A structure stands at its obstacle's centre
  (the HQ obstacle's centre is 6 m from its objective point). The view reads `def.kind` (`armoured_car`, `halftrack`, `at_halftrack`, `truck`, `bunker`, `hq`), `def_id` (= the model name), `def.length_m` / `width_m` / `height_m`.
- `DepotState`: `id`, `pos`, `radius_m`, `map_team`, `owner`, `progress` (0..1, of the owner's enemy), `report_state` (`idle` / `capturing` / `contested` / `decaying`), `bunker_unit`.
- `TankState` gains `respawn_tick` (-1 alive) and `killed_by_unit`; `TankDef.tier`; `ShellState` gains `owner_unit` (-1 for a tank's shell), `owner_team`, `gun`, `ignore_obstacle`.

**Tick order additions** ([architecture](architecture.md#match-core-sim-31-33) has the full order): 0 respawns; 1c waves spawn / release; 2b wave brain (targets, movement); collision with
wave vehicles; 5b unit weapons; 6 shells (unit and structure hits); 6b heal gets the `depot` source; 6c depots (capture), respawn clock; 7 `unit_removed`.
After `state.winner >= 0`, `Match.step` returns `[]` at once: no events, no tick change, no hash change (the match is frozen; `match_ended` came in the tick the HQ died). **Callers that loop to a tick N must check `state.winner >= 0`** (the tick never reaches N); `tools/match_smoke.gd` does.

**Waves.** From `first_wave_s` every `wave_interval_s` each team whose HQ lives spawns one wave per map lane (`wave_spawned`); per lane the `composition` of `match.json` (armoured car, 2 half-tracks,
AT half-track on every 3rd wave; **no truck for now**, ADR 0043: the `truck` slot, `sides` entries and unit defs stay for later), plus `wave_growth` extras (+1 half-track per lane every 5 min, at most +3). The units are made at once and released one by one every `release_spacing_s` (slot by slot,
lanes interleaved; `unit_spawned`). A team's side = the side of its first seat's tank, else `default_sides`. Unit ids in the data are the model names. Dead vehicles
stay as non-colliding, un-hittable wrecks for `wave_wreck_s` (8 s) and are then removed (`unit_removed`); structures stay (rubble = their obstacle).

**Wave brain** ([`WaveBrain`](../../sim/ai/wave_brain.gd)): on every `think_s` (0.5 s) tick an armed unit picks from what its team sees (`Vision.team_visible_units` / `team_visible_enemies`) and can reach
(range to the near side, inside the weapon arc): enemy vehicles, then bunkers, then the HQ (only while damageable), then tanks; nearest, then lowest id. A unit with a target walks on until the target's near side is within `stop_range_frac` (0.5) of its weapon's range, firing on the way, then stands still (AT half-tracks count `deploy_s` down; it restarts when they move);
without a target it walks its lane at its speed. A wave's units take lane columns side by side (`fan_slots` 3: slot = place in the wave mod 3, on the lane line, then +4 m, -4 m: `fan_spacing_m`), and each column keeps `follow_gap_m` behind the unit released before it in the same column, so a stopped leader blocks only its own column. A unit stays at the end of the path. Trucks never stop for a target (none are in the waves). **Vehicles yield to tanks** (ADR 0043): a tank is never moved, slowed or turned by a unit; a vehicle whose next step would overlap a living tank's hull stays where it is (`Collision.unit_blocked_by_tank`, so a vehicle waits rather than walk into a tank, but see **A tank never blocks a lane** below), and a unit overlapping a tank anyway (the tank drove onto it) is pushed out along the minimum-translation axis by the whole separation (`Collision._units_yield`, after the tank solve: units by id, the pushes of all tanks it overlaps are added and applied once, two passes, so the result does not depend on the tank order). A push never puts the unit into an obstacle, water or out of the map (`Collision.unit_hull_clear`: it slides sideways instead, else it stays; a unit squeezed between a tank and a wall can still overlap the hull, rare). The pushed unit is `displaced` (`UnitState.displaced`): it stays where it was put, does not advance along its path, and `WaveBrain._return_to_path` walks it back to its path position at its own speed (at most `speed x dt` per tick, no teleport; it waits while a tank is in the way, slides along a wall; only when the terrain blocks every step does it jump back once, never into a tank). No clamp on the offset: a tank that keeps driving keeps shoving it, a clamp would put it inside the hull.
**A tank never blocks a lane** ([ADR 0048](../decisions/0048-hud-round-2-minimal-plates-alt-overlay-leashed-aim.md), own and enemy tanks alike; `brain.avoid_*`, `brain.pass_*`): a walking vehicle looks `avoid_look_m` (14 m) ahead along its path with its hull grown by `avoid_margin_m` (0.5 m); when a living tank's hull is in that corridor it picks the smallest sideways offset from its column (steps of `avoid_step_m` 1 m, up to `avoid_max_offset_m` 8 m, the side nearer its current offset first, right on a tie) whose corridor is free of tanks and of obstacles / water / the map edge, and a side is given up at its first offset that meets terrain, so a wall is never crossed. It moves sideways at most `avoid_slope` (0.5) m per metre walked (`WaveBrain._steer`, state `UnitState.lateral_m`; the heading follows the movement), `path_s` advances as usual, and once the corridor on its column is free again the offset eases back to 0. **Held up** = a tank blocked the vehicle's wanted step (`Collision.unit_blocked_by_tank`; also the walk back of a displaced vehicle) on `pass_through_after_s` (1.0 s = 30 ticks) consecutive ticks (`UnitState.held_ticks`; any tick it was not blocked, stopped to fire or waited on the column ahead, resets it). Then it **passes through** the tank(s) blocking it (`UnitState.pass_tanks`, ids ascending): no blocking, no push-out and no steering for that tank, until the vehicle's hull grown by `pass_clear_m` (1 m) all round no longer overlaps the tank (checked every tick, a dead tank ends it); then collision resumes. So a tank in a gap with no room is held for 1 s and passed through, a tank on an open lane is steered round and never touched. Never changed: tanks are not pushed or slowed by units, units still collide with obstacles / water / the map edge, unit-vs-unit is unchanged (no collision, follow gap). Hashed only while non-zero (`lateral_m`, `held_ticks`, `pass_tanks`), so a match that never meets a tank keeps its hash. A vehicle that has a target in range and stands to fire is not "held up" (it is fighting, not blocked). `UnitFire`: traverse within the arc, fire when loaded, deployed, aimed within `aim_tolerance_deg` and in range;
two rng draws per shot (yaw, elevation, within the gun's dispersion), a normal `ShellState` (`owner` -1, `owner_unit`).

**Shells and armour.** Tank and unit shells hit a vehicle's one box (0..height, faces by its heading, `roof` from above) with `Armour.resolve` on its flat plate (slope 0), same pen / damage spread draws. A shell stopped by an obstacle
that is a living enemy structure damages the structure instead (plate `front` of the unit def, square impact, so the front multiplier applies (1.0 since ADR 0052, was 0.8); HE / HEAT per `Armour.resolve`). Unit shells skip units and tanks of their team and the obstacle they were fired from;
tank shells skip the units of their team (they still hit friendly tanks, as before). Crew XP, assists and gold for wave units are not paid (economy task).

**Depots / HQ.** Rules in [`Depots`](../../sim/units/depots.gd): capture by tanks of the owner's enemy, paused when both are inside, decay `capture_decay_per_s`; at 1.0 the depot flips (`captured`) and its living bunker changes team (HQ bunkers never do);
`capture_progress` on a state change and every `progress_event_s` while capturing / decaying. The owner's tanks inside the ring heal `depot_heal_per_s` of max hp per second (`tank_healed.source` `depot`) **only when that is above 0: shipped 0 since [ADR 0052](../decisions/0052-face-damage-reduction-item-depots-super-wave-paint.md) (depots do not heal, the fountain at the HQ does; the code path stays for a later return).**
`hq_needs_depot`: an HQ takes damage only while an enemy holds a depot the map gives its team; else `hq_immune`. A destroyed HQ ends the match, decided after the whole shell phase (`Units.decide_winner`): `state.winner` = the other team (0 / 1), or `MatchState.DRAW` (2) when **both HQs fell in the same tick**; `match_ended {winner, draw, reason}` (`winner` -1 and `draw` true for a draw).
Depot bunker = the nearest free bunker of the same team within `bunker_max_m` (60 m): `pillbox_depot_w` for `depot_w`.

**Respawn** ([`Respawn`](../../sim/units/respawn.gd)): `respawn_s[tier]` = 8 / 11 / 15 / 19 / 22 / 25 s (estimated). By seat order in its team (n = tanks of the team with a lower id): the n-th entry of the map's `hq` start list for the team if it has one, else the team's spawn objective (HQ without one) for n = 0 and on rings of `respawn_ring_m` (8 m, six places per ring) for the rest, so tanks respawning together do not overlap; facing the map centre, full hp, same def / loadout / crew, statuses, cooldowns, bloom, buffers reset, gun loaded. Several wrecks of one tank id work (each expires on its own).

**Sight.** Units and structures are viewers with `sight_m` (line from the centre; a structure's own obstacle, and the obstacle of a structure target, never block): `Vision.unit_viewers(state, team)` (positions + `def.sight_m` for fog holes), `unit_sees_point` / `unit_sees_tank` /
`unit_sees_unit` / `tank_sees_unit` / `team_sees_unit` / `team_visible_units(state, team)`; `team_visible_enemies` and `team_sees_point` now include unit viewers; `VisionShape.team_shapes` appends one polygon per active unit viewer (`unit_shape(state, unit)`); `ShotPreview.view_state` carries the team's units and the enemy units it sees.

**Events** (ints, floats, strings, arrays; `unit` = unit id, `tank` = tank id):
| Event | Payload |
|---|---|
| `wave_spawned` | `team, lane` (index), `lane_id`, `wave` (0-based), `units` (ids) |
| `unit_spawned` | `unit, def, kind, team, lane, wave, pos` (released: now on the map) |
| `unit_shot` | `unit, shell, pos, dir, ammo, hit_height, aim_height, elevation_deg, reachable, clamped, target_kind, target` |
| `shell_hit` (new keys) | `unit` = the unit hit (else absent), `target` -1 for a unit / structure hit, `part` `hull` / `structure`; `owner` -1 and `owner_unit` for a unit shooter (tank hits by a unit carry `owner_unit` too) |
| `unit_destroyed` | `unit, def, kind, team, structure, lane, wave, killer_tank` (-1), `killer_unit` (-1), `pos` |
| `unit_removed` | `unit` (wreck time over) |
| `tank_destroyed` | + `by_unit` when a unit killed the tank (then `by` is -1) |
| `capture_progress` | `depot, owner, team` (the capturing team), `progress, state, tanks` |
| `captured` | `depot, team` (new owner), `previous, tanks, bunker` (unit id or -1) |
| `hq_immune` | `unit, team, shell, owner, owner_unit, point` (the shell also gets its `shell_expired`) |
| `hq_destroyed` | `unit, team, killer_tank, killer_unit` |
| `match_ended` | `winner` (0 / 1, -1 for a draw), `draw`, `reason` |
| `respawn` | `tank, pos, heading, hp, tier` |
| `collision` | a tank in contact with a wave vehicle (the unit yields, the tank is unmoved): `kind` `obstacle`, `obstacle` `unit_<id>`, once when the contact begins |
A structure hit by a shell gives `shell_hit` (no `shell_expired`); a friendly or immune hit gives `shell_expired` on the obstacle. All hits of a tick are simultaneous: a structure alive when the shell phase began takes every shell of that tick (hp clamps at 0, one `unit_destroyed`); only one destroyed in an earlier tick just stops the shell.

**Pile-up fix (wavefix).** Before it, a leader stopped at its weapon's maximum range blocked the whole lane behind it (12 m gaps, out of range and often out of sight), so the columns could not shoot: 3 min 49 vehicles alive, 6 min 106, 12 min 265, 15 min 363 (no tanks, seed 1; 257 of 620 destroyed, 216 ticks/s). Now columns plus the stop range: 3 / 6 / 9 / 12 / 15 min = 21 / 22 / 24 / 31 / 33 alive (seeds 1-3: at most 34), 587-593 of 620 destroyed. The fronts still swing about 100-150 m round the centre as one side wins a wave and the next arrives. `tools/match_smoke.sh --report N` prints the living vehicles per team and lane, who is fighting and the mean x of each side.

**Decisions**: [ADR 0034](../decisions/0034-match-units-in-the-sim.md). Calibration (estimated): MG damage 4 so chips round to 0 on any tank; bunker 700 hp / 80 mm (9 hits of a pen-92 gun), pillbox 500 / 60, HQ 3000 / 60 (38 hits). Units are kinematic (no acceleration), a dead vehicle is a ghost for 8 s, the brain thinks every 0.5 s, no friendly fire on own units (tank shells fly through own units, still hit own tanks).
**Open**: later-war unit bands by time ("waves get later-war units"), wave units' crew XP / gold (economy), whether a tank shell should hit friendly tanks in match mode, call-in / support structures, `front_01` (6 depots, 3 lanes) runs but is not tuned.


### Match core view (3.1-3.3)

**Start a match.** Start panel: pick a map that runs it (`lanes_01`, `front_01`: lanes, HQs, depots; the Match entry of the new **Mode** option is greyed
out for any other map), Mode `Match`, the Opponent (`none` / `still` / `easy` / `normal` / `hard`: the bot is the other team's tank and respawns too),
Start. The Start option is fixed while Match is chosen: a match starts at the HQs (`duel.json` `match_start`). Command line:
`godot --path . -- --autostart --mode=match --map=lanes_01 [--opponent=...] [--ff=900] [--seed=N]` (`--mode=duel|match`, default `duel.json`
`default_mode`; `--start=` still wins over `match_start`). `tools/shot.sh res://game/duel/duel.tscn 12 /tmp/opencode/x.png -- --autostart --mode=match
--map=lanes_01 --ff=1100 --opponent=none` renders a match 37 s in. Duel, sandbox and free roam are untouched (`match_rules` stays false).

**Code.** `game/duel/duel.gd` (mode, `_make_setup` switch, respawn / structure event handling), `game/view/unit_view.gd` + `unit_views.gd` (one view per released
wave vehicle: the glb of `models.json` `units` with `TeamMarker` tinted by friend / enemy, turret or gun yawed to `gun_yaw`, recoil on `unit_shot`, half-track track
scroll, `Wreck` shown on death; a unit without an entry is a box of its def size), `game/ui/match_hud.gd`, `game/view/map_view.gd` (structure nodes by obstacle id,
`mark_destroyed`, `set_structure_team`; the HQ prism is its own mesh), `objective_view.gd` (depot rings in the owner's colour + capture arc, `set_depot`),
`mesh_batch.gd` (`add_flat_arc`), `sight_view.gd` (`seen_units`, `unit_shown`, `unit_was_seen`), `fog_view.gd` (own units in the redraw signature), `minimap.gd`,
`fx_view.gd` / `hud.gd` / `duel_audio.gd` (unit shots, hits, destroyed units), `tank_view.gd` (`detach_wreck`), `start_panel.gd`, `map_math.gd` (`supports_match`).
Tests `tests/unit/test_match_view.gd` (12).

**What the player sees.** Wave vehicles on the lanes with their models, enemies only while the team sees them (`Vision.team_visible_units`, refreshed once per tick in
`SightView`), a wreck keeps the visibility it died with. Fog: the team's units and structures are viewers (holes via `VisionShape.team_shapes`). HUD (top centre):
match clock `m:ss`, "Next wave m:ss" (from `match.json` `first_wave_s` / `wave_interval_s` and `next_wave[team]`; "No more waves" once the own HQ is gone), own HQ bar left
and enemy HQ bar right, one icon per depot (west to east, owner colour, capture arc in the capturer's colour, label = id suffix W / E); "Respawn in N s" in the screen centre
while the own tank is dead (`respawn_tick`); HP bars over damaged wave vehicles and structures (own always, enemies when seen); team squares on far-zoom vehicles; kill feed lines for
the player's kills and every structure; `hq_immune` of the player's shell -> toast "HQ immune: an enemy depot must fall first" (at most every 2 s). Destroyed structures:
a glb shows its `Wreck` mesh, the HQ prism sinks to 20 % and darkens; a depot's bunker takes the new owner's colour on `captured` (marker, ring and label; bunker / pillbox rings are their own meshes like the depot rings, and the minimap square follows the team). Minimap: depots in owner colour with the
capture arc, own units, enemies seen, destroyed structures greyed. End: `match_ended` -> the duel HUD's banner YOU WIN / YOU LOSE (winner vs the player's team), DRAW when both HQs
fell in the same tick (`draw` true or no winner); the duel LOST / WON rule is off in match mode (`tank_destroyed` only feeds the kill feed). R restarts, Esc opens the menu.

**Respawn view.** The sim keeps the tank id. On `tank_destroyed` the view is posed as the wreck at once; on `respawn` the old hull frame (the wreck as drawn) is parked in the world
(`Wrecks`, expires on its own `wreck_expired`, oldest first) and the `TankView` is set up again for the live tank; the own tank's armour outline and forward marker are rebuilt, the camera
snaps to the spawn. While dead the camera stays on the wreck.

**-1 owner / target.** Unit shells have `owner` -1 (`owner_unit`), hits on units `target` -1 (`unit`), unit kills of tanks `by` -1 (`by_unit`): `Hud`, `FxView` and `DuelAudio` route them
separately (never `tanks[-1]`): a unit shot is a tracer + flash where its team may be seen, a hit on a unit shows flash / sparks and (for the player's own shots) a hit marker and log
line, `shell_expired` of a unit shell takes its team and muzzle height from the tracer.

**Known gaps.** No wave-unit crew / gold / XP text; the HQ prism has no model; the depot building roof tint is static; the wreck fire of a tank that stood up again is shared per tank id
(a second death replaces the first fire); no edge arrows for enemy vehicles; the match HUD has no minimap-style key legend.


### Tank family split (2026-12-01)

[ADR 0026 amendment](../decisions/0026-roster-families-configurations.md#amendment-2026-12-01-david-own-role-conversions-are-their-own-tanks): the three
built conversions left their parents and are tank files of their own, stug3 style (one stock configuration at price 0, top-level values = what the old
configuration composed to; checked by dumping every composed `TankDef` field of every configuration x gun x kit x engine before and after: identical, the
Brummbär's baked x0.9 / x0.85 / x0.9 mobility differs only in the last float bits).

| Tank (side, tier, role) | Price | Configuration (gun) | E | Model parts (`models.json` scene) | Kits / engine |
|---|---|---|---|---|---|
| `jagdpanzer_iv` (germany, 2, td, casemate, arc 12) | 2200 = 1500 + 700 | `long_75` (`kwk40_l48`, muzzle 4.36 m) | `smoke_dischargers` | `Hull_` / `Turret_jagdpanzer_iv` in `pz4g_variants.glb` (`pz4g.glb`) | Pz IV G's: front plates 250, Schürzen 300, tune 250 |
| `brummbaer` (germany, 2, heavy, casemate, arc 10, hp 750) | 2300 = 1500 + 800 | `howitzer_150` (`stuh43_150`, muzzle 2.42 m) | `demo_shot` (`deploy` since `arty-core`) | `brummbaer` parts in `pz4g_variants.glb` (`pz4g.glb`) | same as above |
| `m10` (allies, 2, td, open turret, hp 600) | 2200 = 1500 + 700 | `gun_3in` (`m7_3in`) | `fighting_withdrawal` | `m10` parts in `m4_75_variants.glb` (`m4_75.glb`) | none (the Sherman's did not apply) |

- **Parents** keep only gun configurations (+ `engineer` planned; `jumbo`, `firefly` planned on the Sherman). Rosters: the three at tier 2 (germany: `pz4g`,
  `luchs`, `jagdpanzer_iv`, `brummbaer`; allies: `m4_75`, `churchill`, `m24`, `m10`); planned families instead of configurations: `m32` (T2 support), `m36` (T3 td),
  `bergepanther`, `jagdpanther` (T3), `jagdtiger` (T4), `fv4005` (T4, uk).
- **Shop / ownership**: `buy_tank` (tier gate, gold, the td / heavy cap of the tank's own role); `OwnedFamily` is per tank id, so owning `pz4g` does not own
  `jagdpanzer_iv`; the old route (buy pz4g, then `buy_upgrade configuration`) is gone. Nothing in `sim/economy/` or the shop UI changed (the grid cell of a role holds a list).
  Bounty worth is unchanged (family price + upgrades = the same total).
- **Models**: `TankView` looks the tank id up in `models.json`; the new entries name the parent's glb as `scene` (the variants glb follows the scene), the per-configuration
  team plates moved to the entries' top level. `VariantAssembly` picks `Hull_<model.hull>` / `Turret_<model.turret>` from the configuration's `model` as before (kits match by
  hull / turret variant): no missing-part note for any of the three, with or without a kit (`tests/unit/test_greybox.gd`). `check_variants.gd` reads `models.<id>.scene`.
- **Bots**: `data/ai/builds.json` plans: germany heavy `[pz3, brummbaer]`, td `[stug3, stug3 long_75, jagdpanzer_iv]`; allies td `[crusader, m10]`; a step is reached by
  owning the family, so the bot `buy_tank`s the conversion (no parent bought on the way). `sim/ai` unchanged.
- **Command line**: the tank is picked with `--player=ID` / `--target=ID` (sandbox) and `--tank=ID` (match autostart, stock configuration); `--loadout-player=configuration=m10`
  on the Sherman now fails with "configuration 'm10' is now its own tank (ADR 0026 amendment): pick tank m10 (this tank has the configurations: ...)"
  (`TankConfigs.loadout_problems(t, loadout, tank_ids)`, used by `TankDef.check_loadout`, the sandbox settings and the validator's `default_loadouts` check).
- **Kill feed** (B151): the HUD names a tank by its tank file's `name`, so the three show "Jagdpanzer IV", "Brummbär", "M10 tank destroyer"; gun configurations still show the family name.
- Tests: `tests/sim/test_loadouts.gd` (pinned numbers, parents, hint), `test_shop.gd` (buy as a tank, cap, grid), `test_match_bot.gd` (plan buys the tank), `test_greybox.gd`
  (assembly), `test_data_db.gd` (a scene naming another tank's glb is valid).

### Tier 3 tanks (data, 2026-12-02)

Six tier 3 families are built, one tank file each, one stock configuration each (price 0): germany `panther` (medium, `long_75`, gun `kwk42_l70`, hp 750),
`tiger1` (heavy, `gun_88`, `kwk36_l56`, hp 950), `jagdpanther` (td, `gun_88`, `pak43_3_l71`, hp 800); allies `comet` (medium, `gun_77`, `qf77_hv`, hp 750),
`pershing` (heavy, `gun_90`, `m3_90`, hp 900), `m36` (td, `gun_90`, `m3_90`, hp 750). Prices: medium 2400, heavy and td 3200; the Panther Schürzen
(`panther_schuerzen`, 350) is the only kit. The family id `tiger1` replaced the roster draft's `tiger_i` (the Phase 1 tank file became the family); `panther`, `jagdpanther`
and `m36` left the planned list. Still planned: the Panther 105 mm fit (`howitzer_105`), the Tiger `breakthrough` preset, the Pershing `engineer`, the `bergepanther`, the Avenger.
The Pershing's gun has the `apcr` ammo that the `hvap` ability reads. Every number is estimated, no balance pass yet.
- **Pickers**: the roster picker lists built families by data, so the six are pickable in the sandbox; the skirmish Tier option is `data/view/duel.json` `skirmish.tiers`
  (Tier 3 added). The skirmish pick (`SkirmishSeats`) has no role fallback: at tier 3 each side has one medium, one heavy and one td (no light), so a team is role-mixed with
  those three and larger teams repeat them round robin.
- **Shop**: tier 3 unlocks at `economy.json` `tier_unlock_min[3]` (12 min; since `timers-off` 2026-12-03 no timers: open from the start). **Bots**: `builds.json` `shop.plans` end with the tier 3 step per role (medium panther / comet,
  heavy tiger1 / pershing, td jagdpanther / m36; light has none).
- Tests: `tests/sim/test_tier3_tanks.gd` (built, tier 3, one stock configuration and gun, apcr, shop unlock), `test_match_bot.gd`, `test_loadouts.gd`, `test_shop.gd`.

### Economy and shop (3.3 / 3.4, sim)

Decisions: [ADR 0036](../decisions/0036-match-economy-and-shop.md). Code `sim/economy/` (`economy_rules.gd`, `item_def.gd`, `owned_family.gd`,
`tank_economy.gd`, `economy.gd`, `shop.gd`, `items.gd`), hooks in `match.gd`, `shells.gd` (`Economy.on_hit`), `units.gd` / `depots.gd` (crew XP),
`vision.gd` (binoculars). Data `data/economy.json`, `data/items.json`, map `team_size` ([schema](../../data/README.md)). Tests
`tests/sim/test_economy.gd`, `test_shop.gd`, `test_items.gd`, `tests/unit/test_data_economy.gd`. Tick order: [architecture](architecture.md#match-economy-sim-33--34).

- **Only in match mode** with `data/economy.json` present; the duel and its pinned hashes are unchanged. Gold is an int per tank
  (`tank.econ.gold`), survives death; start `start_gold`.
- **Gold**: a destroyed enemy wave vehicle / structure pays `wave_gold[kind]` (a pillbox is kind `bunker`, the HQ 0), split (floor) among
  the living tanks of the other team within `wave_share_radius_m` of it, paid after the shell phase. Bounty = round(`bounty_base` +
  `bounty_worth_mult` x worth), worth = active family price + every upgrade owned in it; the killer gets all of it, the other enemies that
  damaged the victim within `assist_window_s` split floor(bounty x `assist_share`) (floor each); a wave unit's kill pays only the assists
  (`bounty.killer` -1); team kills pay nothing. Passive and depot income tick on the global clock (passive every `passive.tick_s`,
  depots every `depot_tick_s`) to every tank of the team, dead ones too.
- **Ownership**: `econ.owned[family]` (`OwnedFamily`: `configs`, `guns`, `last` loadout; plus tank XP, fees, hull step and rounds since the overhaul); the setup tank and loadout
  are owned at tick 0. No refunds.
- **Shop commands** (`TankCommand.shop_action` / `shop_kind` / `shop_id` / `shop_slot`, one per tick): `buy_tank` (side roster, built,
  gold, cap; stock, full hp; tier timers were removed by `cleanup-old-paths`), `switch_tank` (owned family, its last loadout), `buy_upgrade` kind
  `configuration` / `gun` / `hull` / `ammo` (buying equips it), `equip_config` / `equip_gun` / `equip_ammo` (free, owned; the kit / engine
  kinds and actions were removed by `cleanup-old-paths`), `buy_item` (free slot or stack below `max_stack`), `sell_item` (the whole stack, floor(price x `sell_frac`) each).
  Progression overhaul (part A): `buy_upgrade` of an entry with `xp` costs tank XP + a gold fee (reason `xp`), `sell_tank` sells an owned,
  not active family; see [progression_overhaul](progression_overhaul.md#steps-1b-1d-tu-sim-2026-12-03).
  All need match mode, a living tank, within `shop_radius_m` of the own HQ objective. Refusal reasons, checked in this order: `not_match`, `dead`,
  `out_of_range`, `unknown`, `wrong_side`, `planned`, `owned` (also already equipped), `not_owned`, `gold`, `cap`, `requires`,
  `slots_full`, `empty_slot`. Swaps keep the hp fraction (at least 1 hp); the new def has a loaded gun and full magazine; cooldowns and
  statuses carry over; the gun is reloaded / the magazine refilled only when the family or gun changes (no free reload by
  toggling a kit), `equip_config` restores the configuration's last owned gun (`OwnedFamily.config_gun`), a swap that changes max hp
  ends a running repair kit (`item_ended` reason `swap`). Shop requests and item use of one tick run in tank order rotated by the
  tick (start at `tick % tanks`), so a race for the last capped slot does not always favour the lower id. A carried passive item
  (binoculars) cannot be bought again (`owned`). Match mode always earns crew XP (`crew_xp` forced on). **Caps**: the table whose `max_team_size` fits the map's `team_size` (lanes_01 5, front_01 10); counts the active
  configuration role of the other tanks of the team (dead too); light / medium below `free_below_tier` are neither counted nor checked.
- **Queries** (pure, for the panel and match bots): `Shop.check` (the same reason), `Shop.price`, `Shop.tank_offers` / `tank_grid`,
  `Shop.upgrade_offers`, `Shop.item_offers`, `Shop.inventory`, `Shop.cap_ok` / `cap_status`, `Shop.in_range`; `Economy.bounty_of`,
  `worth_of`; `Items.check`, `Items.cooldown_left_s`, `Items.sight_bonus`.
- **Items** (`use_item` = slot): repair kit heals `heal_frac` of max hp in whole hp spread over `duration_s` (`tank_healed` source
  `repair_kit`), refused at full hp, on cooldown or while running; damage or death ends it (`item_ended` reason `hit`). Binoculars are
  passive: below `still_speed_mps` for `still_delay_s` (turning on the spot counts as still) the tank's own sight gets `sight_add_m` until it
  moves; using its slot is refused `passive`.
- **Crew XP**: [crew_abilities](crew_abilities.md) (wave kill, depot capture).

| Event | Payload |
|---|---|
| `gold` | `tank, amount, reason` (`wave` / `bounty` / `assist` / `depot`), `gold` (new total), `pos`; passive is silent |
| `bounty` | `killer` (-1 for a unit), `victim, amount, assists` |
| `bought` | `tank, action, kind, id, price, gold` (a sale: negative price, `slot`, `count`; equips / switches price 0); tank / upgrade actions also `xp, fee, family` (progression overhaul) |
| `equipped` | `tank, tank_id, loadout, hp, max_hp` |
| `sold` | `tank, action` (`sell_tank`), `kind` (`tank`), `id, family, gold_gained, gold, xp_lost` ([progression_overhaul](progression_overhaul.md#steps-1b-1d-tu-sim-2026-12-03)) |
| `tank_xp` | `tank, family, amount, reason, xp` (only when the data has XP costs; same sources as `crew_xp`) |
| `shop_refused` | `tank, action, kind, id, reason` |
| `item_used` / `item_refused` / `item_ended` | `tank, slot, item` / `tank, slot, reason` / `tank, item, reason` (`hit` / `done`) |
| `binoculars` | `tank, on` |

**Gold curve** (`tools/match_smoke.sh --minutes 15 --tanks 2 --gold-curve [--park mid]`, seed 1, no tank kills, nothing bought): idle at the HQ
168 / 708 / 1128 / 2088 / 3588 gold earned at 1 / 4 / 6 / 10 / 15 min (passive 1498 + depots 590 by 10 min); parked at the main lane's middle
(died twice to waves) 168 / 1498 / 2818 / 4878 / 9048 (wave share 2790 by 10 min). The mid lane earns about twice the idle player: the pacing
target (a tier 2 tank by ~10 min) is reached by both, the mid player much earlier (tier 1 affordable at ~3-4 min). Not tuned (match bots and
batches first).

**Not yet**: the tier 5 cap is tested with an overridden tier. *(Since match-bots: `lanes_01` has five `hq` places per team, `MatchSeats`
builds NvN setups and a 5v5 bot match hash is pinned, B127; [5v5 seats and the match batch](#5v5-seats-and-match-batch-match-bots-2026-12-01).)*

### 5v5 seats and match batch (match-bots, 2026-12-01)

- **Seats** (`sim/units/match_seats.gd`): `MatchSeats.make_setup(db, map, per_team, sides, overrides)` interleaves the teams (seat 2k = team 0's k-th
  tank, 2k + 1 = team 1's), so seat 0 is the player and seat 1 the first opponent as in the 1v1 match; each tank starts in a tier 0 family of its side
  (stock). The k-th tank of a team starts and respawns on the k-th `hq` place of the map (`lanes_01`: five per team, generated by `tools/maps/gen_maps.py`).
- **Game**: start panel Mode Match has Teams `1v1` / `3v3` / `5v5` (`duel.json` `teams`, `default_teams` 3v3 since ADR 0045, was 5v5; `--teams=`; hidden in Duel, greyed with
  Opponent `none`). `MatchTeams.make_setup` (over `MatchSeats`): seat 0 = player (team 0), seat 1 = the opponent pick on the other side, the rest tier 0
  stock tanks of their side; loadout and crew of seats 0 / 1 from the sandbox settings. Every seat but the player's is a `MatchBotController`
  (`MatchBot`) at the Opponent level (`still` = idle tanks, `none` = one seat; 1v1 also uses a MatchBot). HUD: name tags "Bot 3 · heavy" (`hud.json`
  `name_tag`; allies always, enemies only while seen), F3 labels each bot tank (seat / role / lane / mode; enemies only while seen). Sight, fog,
  minimap, kill feed and respawn were already per team. Tests `tests/unit/test_match_teams.gd`.
- **No friendly fire** ([ADR 0034 amendment](../decisions/0034-match-units-in-the-sim.md), [tank_combat as built](tank_combat.md)): shells pass
  through every own tank, wave vehicle and living structure.
- **Batch**: [`tools/batch.sh match`](ai_and_balance.md#match-batch-38-tool-half-toolsmatch_batchgd); first numbers in
  [ai_and_balance](ai_and_balance.md#match-brain-37-sim).

### Skirmish (ADR 0043, sim + data + game)

The first step of "small fights first": 2v2 / 3v3 with bots on the small map `skirmish_01`, no waves, no gold, no shop.
- **Switches, not a new code path.** `MatchSetup.skirmish` (with `match_rules`) makes `Match` run the match core with the rules of
  [`data/rules/skirmish.json`](../../data/rules/skirmish.json) ([`MatchRules.from_skirmish`](../../sim/units/match_rules.gd)): `features {waves, economy}`
  (both `false`: `Waves.step` is not called; whatever the flags, `MatchWorld.setup` builds no lane paths / structure units / depots in a skirmish, no `EconomyRules` so no `econ`, shop,
  items, tier clock or tier-ups), `respawn_s` (one fixed number, seconds, any tier, no growth; the match still runs `Respawn.step` / `schedule`),
  `respawn_ring_m`, `kill_score {team size -> kills}` (estimated: 1v1 3, 2v2 6, 3v3 9, 5v5 15; a size without an entry takes the next smaller one).
  `MatchWorld.check` takes the map without lanes / HQs / depots (it needs `rules/skirmish.json` and as many `hq` start places per team as seats, since
  the tanks respawn there; a feature switched on is refused, only the lane match runs those). `crew_xp` follows the setup (sandbox switch), not the
  match default. The lane match is untouched (`waves_on` etc. default true; its hash did not move).
- **Kill score** ([`Skirmish.after_shell_phase`](../../sim/units/skirmish.gd), called after the shell phase): each `tank_destroyed` with a killer tank of
  the other team counts one for the killer's team in `MatchState.kills` (hashed only in a skirmish; unit kills, team kills and killer-less deaths count
  for nobody). After the whole phase the first team at `kill_target` (`kills_to_win(seats of the larger team)`, set at setup) wins; both at the score in one
  tick: the higher count wins, equal = draw. `match_ended {winner, draw, reason: "kill_score", kills [t0, t1], target}`, `state.winner` set, `Match.step`
  then returns nothing and the tick stops (as for an HQ win). Two tanks that kill each other in one tick both count.
- **Spawn protection** (B193, lane match and skirmish; [`SpawnProtection`](../../sim/units/spawn_protection.gd), `spawn_protection {duration_s, leave_radius_m}`
  in `rules/skirmish.json` and `rules/match.json`, estimated 5 s / 15 m; absent = off): a tank that **respawns** (never the match start, never the duel) takes no
  damage until the first of: it fires its gun (`fired`), it is farther than `leave_radius_m` from the spawn point it respawned on (`left`; exactly on the
  radius is still inside), `duration_s` have passed (`time`). It is protected for exactly `duration_s` of shell phases: the end checks run after movement and collision
  (`Match.step` 3b), the firing check when the shot leaves the barrel (that tick's shells already see it unprotected). The only thing that lowers a tank's hp is a shell
  (tanks, wave vehicles and structures all fire shells; there is no splash or damaging ability), so `Shells._apply_hit` is the one gate: a shell that reaches a
  protected tank is **absorbed** (it does not fly on), `shell_expired` reason `protected` with `target`; no `shell_hit`, no damage, no armour / spread draws, no blinding,
  no assist, no combat timer. Abilities and items do **not** end it (none damages; a smoke or a repair is harmless), a shot of any kind does. `spawn_protection_end
  {tank, reason: fired | left | time}`. State: `TankState.spawn_protect_until_tick` (-1 = none) / `spawn_protect_pos`, hashed while set. Bots: `DuelBot._gunnery` does not fire
  at a protected target (`fire_block` `protected`; the shield is visible to a player too) and shoots again the tick it ends. View: a pale-blue ground ring round every drawn
  protected tank (own, ally, seen enemy; `hud.json` `spawn_shield`) and "Spawn protected" in the message slot's status line for the own tank (`hud.json` `match.spawn_protected`).
  First batch (3v3 tier 2, 4 runs, seed 1): 58 protections ended, 52 by leaving, 4 fired, 2 by time; no shell was absorbed (the bots hold fire).
- **Seats** ([`SkirmishSeats`](../../sim/units/skirmish_seats.gd)): seats interleave the teams as in [`MatchSeats`](#5v5-seats-and-match-batch-match-bots-2026-12-01);
  seat 0 = the player's tank (team 0 is his side); every other seat takes a **stock tank of the chosen tier** from its side's roster: the built families of
  that tier are shuffled by a stream seeded from the match seed and the team, families with a role not yet seen come first (role-mixed as far as the tier
  has roles), the player's family leads his team's list, and the seats take the list round robin. Deterministic in the seed. Tier 0 has one family per side
  (pz2 / stuart), tiers 1 and 2 two and four.
- **Game**: start panel Mode `Skirmish` (data `duel.json` `skirmish`: `map` `skirmish_01`, `start` `hq`, `default_teams` `2v2`, `default_tier` 2 = the tier of the default
  player tank, `tiers`) with Teams (1v1 / 2v2 / 3v3 / 5v5, each mode starts with its own default) and Tier; `--mode=skirmish [--teams=NvN] [--tier=N]`
  ([controls_camera](controls_camera.md#skirmish-adr-0043)). `MatchTeams.make_skirmish_setup`: the player's loadout, his crew for his team and the opponent
  seat's crew for the other. HUD: the kill score in the themed top strip (`TopStrip`, own team first, `hud_layout.json` `strip.skirmish_sub`), the respawn line in the message slot, the
  usual end banner (YOU WIN / YOU LOSE / draw), R restarts; `MatchHud` skips its clock, wave line, HQ bars and depots; no gold counter, item bar or shop
  (no economy). Opponent `none` in Skirmish is refused with the on-screen start error "Skirmish needs bots" (no silent duel).
- **Map fix (2026-12-01)**: on `skirmish_01` the barn that stood 18 m in front of the spawn is now 4 m deep at x -44..-40 (28 m from the place; `wall_w3` moved to (-26, 0)), so every start place has 25 m of straight drive (a `gen_maps.py` check and a drive test in `tests/sim/test_maps.gd`).
- **Bots** ([ai_and_balance](ai_and_balance.md#skirmish-bots-adr-0043-simaiskirmish_botgd-dataaiskirmishjson)). **Batch**: `tools/batch.sh skirmish`.
- Tests `tests/sim/test_skirmish.gd`, `tests/unit/test_skirmish_view.gd`. Not built: a time limit (a stalemate never ends; the batch has `--minutes`), a score for
  structures or waves (none exist here), team-kill rules (no friendly fire, ADR 0034).

### Match pacing (ADR 0042, sim + data + bots)

All three levers are optional keys of `data/rules/match.json` (no key = off; the values are estimated, final tuning of 2026-12-01, see its `note`).
- **Respawn growth** `respawn_growth {after_s 120, per_min_s 2, max_add_s 30}`: delay = `respawn_s[tier]` + `clamp((match_s - after_s) / 60 * per_min_s, 0, max_add_s)`
  (`MatchRules.respawn_ticks(tier, hz, tick)`; `Respawn.schedule` passes the death tick). Tier 0: 8 s early, 34 s at minute 15; tier 3: 19 s early, 45 s at minute 15; the extra is capped at +30 s from minute 17.
- **Super waves** `super_waves {lane_reach_m 40, add [halftrack 1, at_halftrack 1], hp_mult 2, damage_mult 1.5}`: `Waves.super_lane(state, team, lane)` is true while
  the team holds a depot of the enemy's side (`d.map_team == 1 - team and d.owner == team`; a neutral depot does not count) within `lane_reach_m` of that lane's path (on `lanes_01`: lane_main only).
  `Waves._spawn_wave` decides it per lane at the spawn tick: the `add` slots are appended to that lane's wave (extras release last), every unit gets
  `UnitState.super_wave = true`, `max_hp` / `hp` x `hp_mult`, `UnitState.damage_mult` = `damage_mult` (copied to `ShellState.damage_mult` when it fires; applied to the
  gun's base damage in `Shells._apply_hit` / `_damage_unit`). Units already spawned keep it when the depot flips; the next wave after losing the depot is normal.
  **Order in a tick**: `Waves.step` (1c) runs before `Depots.step` (6c), so a wave that spawns in the very tick a depot flips sees the owner of the end of the tick before (a depot gained in that tick starts super waves with the next wave; one lost in it still gives the wave of that tick the super bonus); pinned by tests.
  Events: `wave_spawned.super`, `unit_spawned.super`. `LanePath.distance_to(p)` is the lane distance helper. `UnitState` / unit shells hash the new fields.
- **HQ fountain** `fountain {radius_m 30, heal_per_s 0.08, combat_delay_s 3}`: `Depots.fountain_rate(state, tank)` (source `fountain` in `Abilities._heal`, strongest rate
  wins as before) for an own living tank within `Depots.fountain_radius` of `Depots.fountain_centre` while its HQ unit lives and `state.tick - last_combat_tick >= combat_delay_s`
  (0 = heals in combat too). Enemies and structures get nothing. `Depots.fountain_centre(state, team)` (`Vector2.INF` when off / HQ dead) and `fountain_radius` are for the rule, the bots and the HUD rings.
  `MatchState.hq_points` / `fountain_points` / `heal_point_radii` / the HQ unit are cached at setup (not state), so the per-tank rate check is a few lookups.
  **Heal point (ADR 0055, lanes_03)**: a team-owned `repair` objective of the map is that team's fountain centre (`fountain_points[team]`, set in `MatchWorld` setup; else the HQ point as before) and its `radius_m` the radius in use
  (`heal_point_radii`; the `fountain.radius_m` only for an HQ ring); rate, combat delay and the living-HQ condition are unchanged, the HQ ring of such a team heals nothing. `MapDef.repair_objectives()` (the yards of `Abilities._heal`) is the neutral ones only. Maps without a team-owned `repair` (lanes_01 / 02, front_01, duel_arena, skirmish_01) have **unchanged sim rules** (same heal, same sim state, same hashes in the sim tests; `PINNED_HASH` and the stagger hashes did not move because their 60 s scenarios never trigger the B273 give-up). The **bot event logs of those maps do change** through the B273 give-up rule (below), in matches where a bot is hit for `heal_combat_s` inside a fountain ring. Tests `tests/sim/test_heal_point.gd` (a lanes_01 edited with a heal point).
- **Bots** (`MatchBot._think_recall`): with the fountain on and the own HQ alive the HQ is a heal source like a depot: the bot drives to its spawn spot (or, when the spot lies farther than `depot_hold_frac` of the radius from the HQ, to the point of the ring at that fraction),
  shops on arrival, holds while it is inside the ring until `heal_until_frac`, then goes out with no `recall_cooldown_s` lockout.
  **At a heal point (ADR 0055)** the bot drives to the ring of the heal point (the point `depot_hold_frac` of its radius from the centre toward its spawn spot), holds there until `heal_until_frac` and goes out; it does **not** shop on the way (the shop stays at the HQ: a pending shop visit goes on after the heal; if the heal point lies within `shop_radius_m` of the HQ the shop requests still go out while it holds). **B273**: held in the ring while hit again and again (`brain.heal_combat_s` 6, estimated) it gives the recall up, fights with the duel brain and does not recall for `brain.heal_combat_block_s` (20, estimated). The fountain branch only applies
  when the spawn spot itself lies within the radius; else the old HQ rule (shop, wait `hq_wait_s`, lockout) runs. A depot is only a heal spot while `depot_heal_per_s` > 0 (shipped 0 since ADR 0052): `_heal_spot` then picks the HQ spot.
  **Not built**: "bots value depots more" beyond this recall; the existing depot keepers stay as they were. **Known limitation**: the bots' damage estimate
  (`bot_unit_gun`, `ShotPreview`) ignores a super unit's `damage_mult` (and the HP of super units), so they may under-rate them.
- **HUD** (game/ only, keys in `data/view` `minimap.json` / `hud.json` `match.super` / `world.json` `objective.fountain`): a lane that is super for a team (`Waves.super_lane`) is over-drawn on the minimap in that team's colour, pulsing, with a "SUPER" tag; super wave units are bigger gold-outlined dots there; in the 3D view they are told apart by **paint, not a ring** ([ADR 0052](../decisions/0052-face-damage-reduction-item-depots-super-wave-paint.md): the second paint, `UnitView` + `models.json` `super_paint`, [art_style as built](art_style.md#super-wave-paint-2026-12-03-adr-0052)); a toast when the own side's super wave starts / ends on a lane (from `wave_spawned.super`). Each living HQ with the fountain on gets a dashed team-colour ground ring of `fountain_radius_m` (`ObjectiveView.set_fountain`) and a thin circle on the minimap. No heal-source label: the view shows no `tank_healed` feedback at all yet. The respawn timer reads `TankState.respawn_tick`, so it shows the grown delay.
- Tests `tests/sim/test_match_pacing.gd`; `EconomyTestUtil.new_match` switches the fountain off (its tests stand at the HQ and count hp). `PINNED_HASH` of
  `test_match_bot.gd` re-pinned (new hashed fields + fountain; the final tuning did not move the 60 s value). The tests run on a fixed pacing block
  (`PACING` in the test file), not the shipped numbers; one test reads the shipped keys.

### The match at the game scale (ADR 0045, task short-range-match step 2)

**One map, no new one:** `lanes_01` (600 x 300 m, HQ x = +-260, depots +-130, lane 490 m) and `lanes_02` are unchanged; only the weapon / sight scaled distances moved to the 50 m world
(tank sight 50, guns 35-50 m, wave units sight 45 / weapon 35-40, bunkers 50 / 45; step 1). The match runs at the default `short` preset (`MatchSetup.range_preset`; the lane match accepts every
preset now, units scale with it: `UnitDef` sight x `sight_scale`, gun range x `range_scale`).

| Key | Old | New | Why |
|---|---|---|---|
| `ai/match.json` `levels.fight_m` easy / normal / hard | 70 / 95 / 100 | 27 / 41 / 41 | = the duel bands' `fire_range_m` (the duel brain takes the movement inside the range it fires at; was above it) |
| `brain.lead_late_m` / `hold_back_m` | 30 / 40 | 14 / 18 | distance to the wave front: weapon scale (wave units sight 45) |
| `brain.unit_min_m` / `unit_backoff_m` | 30 / 16 | 14 / 7 | back off from the unit it shoots: weapon scale |
| `brain.struct_stand_m` | 70 | 32 | stand-off at a bunker / the HQ: **inside every gun's range** (35-50 m) minus the structure's half size, so a 40 m howitzer can hit the HQ |
| `brain.capture_gate_m` | 60 | 30 | the wave front near the enemy depot before the bots go in: unit sight scale (the pillbox, 45 m, stands 35 m from the depot) |
| `brain.push_join_m` / `push_fight_m` | 90 / 40 | 40 / 18 | team cohesion / fight radius while pushing: weapon scale |
| `brain.siege_scan_m` / `siege_group_m` | 130 / 80 | 58 / 36 | siege (off in the data): sight / cohesion scale |
| `brain.shop_trip_clear_m` | 55 | 25 | a trip starts once no enemy tank is this close: sight scale |
| `front_offset_m` light / medium / heavy / td / support | 10 / -10 / -5 / -35 / -45 | 5 / -5 / -2 / -16 / -20 | where a role stands to the wave front (the TD behind it by about a gun range): weapon scale |
| `rules/match.json` `brain.stop_range_frac` | 0.5 | 0.7 | a wave unit stops at 0.7 x its weapon range from the target's near side: 25-28 m for the 35-40 m weapons (0.5 would be 17-20 m, head to head) |
| `economy.json` `wave_share_radius_m` | 120 | 60 | wave gold is shared by the tanks within about a sight range |
| **kept** `ai/match.json` `rally_s_m` 60, `defend_range_m` 220, `hq_guard_m` 50, `hq_guard_radius_m` 90, `lane_lateral_m` / `lane_stagger_m` 8, `stall_*`, `soft_range_m` 30, `goal_arrive_m`, `shop_arrive_m`, `view_jump_m`, `via_step_m` | | | **map geometry / tank size / movement** (lanes_01 is unchanged: the HQ bunkers stand 36-40 m from the HQ, depots 130 m from it, the lane is 490 m); `soft_range_m` is steering, not scaled by the presets either |
| **kept** `rules/match.json` `bunker_max_m` 60, `super_waves.lane_reach_m` 40, `fountain.radius_m` 30, `respawn_ring_m` 8, `brain.follow_gap_m` 12, `fan_spacing_m` 4 | | | **map geometry / tank size**: the pillbox stands 35 m from its depot (the HQ bunkers 90+ m: not paired), depots lie on the lane or ~94 m off it, the fountain covers HQ + spawn but not the AT bunkers |
| **kept** `economy.json` `shop_radius_m` 40, depot `radius_m` 22 (map data) | | | HQ geometry, the capture ring; a 22 m ring is bigger than a tank-size fight at this scale (the 45 m pillbox covers most of it: ring points up to 57 m from it): watch in play, not changed |

All new numbers are `estimated` (the `note` of each file says which). Behaviour, not balance: the bots' tank fight is the duel brain at its 50 m bands (step 1).

**Waves option** (`MatchSetup.waves`, default `normal`; checked by `Match.check_setup`, ids = `MatchRules.wave_profile_ids`): `rules/match.json` top-level waves keys are the profile **normal** (30 s first wave, every 30 s, armoured car 1 + half-track 2
per lane + an AT half-track every 3rd wave, +1 half-track per lane per 300 s up to +3, super wave +1 half-track +1 AT half-track); `wave_profiles` holds the others as the keys they replace:
**light** = first wave 30 s, **every 50 s**, armoured car 1 + half-track 1 (+ an AT half-track every 3rd wave), growth +1 half-track per 600 s up to +1, super wave +1 half-track (hp x2 / damage x1.5 stay);
**off** is built in (`MatchRules.waves_on` false: `Waves.step` does not run, no vehicle ever spawns; only structures, depots and tanks; the top strip says "No more waves"). `MatchWorld.setup(..., waves)` builds the rules
(`MatchRules.from_dict(d, hz, waves)`; the profile is merged over a copy). The validator checks every profile like the top-level waves keys (`_check_wave_block`) and `duel.json` `waves` / `default_waves` against the ids.
**Bots with no waves** (`MatchBot._objective_goal`): a strong team's capture gate is open (no wave front to wait for): `strong and (no_waves or front >= depot_s - capture_gate_m)`; the push, siege and the lane goal at the rally spot are unchanged.
**Game**: start panel Waves option (Mode Match), `--waves=`, `tools/batch.sh match --waves off|light|normal --range ...` (default `normal` / `short`); the batch lines carry `waves`, `range`, `first_shot_s`,
`first_tank_hit_s`, `first_unit_hit_s`. **Match defaults** (game): Teams 3v3, Map lanes_02 (ADR 0029 amendment 2026-12-03), Waves light, Range short.

**Observed (batch, 2026-12-02, Allies / Germany `sides`, seed 1, level normal; numbers only, nothing tuned):** first contact on lanes_01 (spawn to the first shot of a tank): 63.1 s with any wave profile
(the tanks leave the HQ at once and meet on the centre line; the first hit on a wave vehicle at 63.2 s, on an enemy tank at 65.7 s), 19.1 s with no waves (the bots go for the enemy depot at once and meet at the centre). **The match does not reliably end at this scale** (see ai_and_balance
"Match bots at the game scale"): 3v3 normal 3 / 6 HQ kills in 25 min (894-1425 s), 3v3 light 0 / 6, 3v3 off 0 / 6 (all six took a depot, median 581 s), 5v5 normal 0 / 6 (old scale, 5v5 normal: 10 / 12, median 21 min).

### Match economy view (3.3 / 3.4, game/)

In Mode Match the player's tank list shows only the tier 0 families of both sides (`MatchPick`, from the rosters, stock configuration, loadout
controls greyed); the pick decides your side, and the opponent moves to the other side if it was on yours. The HUD (`EconomyHud`) shows gold,
the bounty on your tank, the tank line, "+N" popups (wave gold at the unit's position; bounty, assist and depot gold as lines under the
counter, merged by `ShopModel.add_popup`), "B: Shop" while `Shop.in_range`, a "Tier N unlocked" banner and toasts for `shop_refused`,
`item_refused` and `item_ended`; the kill feed line gets the bounty. The item slots sit in the tank cluster (`TankCluster`, ADR 0044; 6 slots since ADR 0040, keys `controls.json` `item_keys`, click to use)
with count, cooldown, repair ring and a binoculars passive / ON tag; while a crew level-up offer is open, 1-3 pick cards and 4 still uses item 4.
The `ShopPanel` (the side drawer, see [Match shop drawer](#match-shop-drawer-shop-redesign-2026-12-06)) has Tanks, Upgrades and
Items tabs, all built from `Shop.tank_offers`, `upgrade_offers`, `item_offers` and `inventory`; the sim's `reason` becomes the greyed row's
words (`hud.json` `shop.reasons`), no rule lives in the view. Requests go through
`PlayerController.queue_shop` / `queue_item` into the next `TankCommand`, one per tick, FIFO up to 4. On `equipped` the tank's `TankView` is set
up again (`duel.gd _setup_tank_view`, shared with build and respawn), for the own tank also the outline, forward marker and sight ring; fx /
audio calibre follow. CLI: `--tank=<family>` (stock configuration), `--open-shop[=tab]`. Numbers and texts: `hud.json` `economy` / `hud_layout.json` `cluster` /
`shop`, `controls.json` `shop_key` / `item_keys`. Tests `tests/unit/test_shop_view.gd` (23). Gaps: the new view keys are not in the view schema
validator; the pause menu's loadout panel stays free in match mode ([BUGS](../BUGS.md)).

### Match shop drawer (shop-redesign, 2026-12-06)

[ADR 0058](../decisions/0058-match-ui-side-drawer-shop-dock-hud.md) (direction C of the [mockups](../concepts/shop_redesign_2026-12-06/README.md)); game/ and `hud.json` `shop` only, the one sim
change is the `remote` flag below. Piece (a) of the match UI redesign; the HUD is untouched (piece (b), the corner dock).
- **What opens where**: B (or `--open-shop[=tab]`) opens the drawer **anywhere** for a living tank; B, Esc or its X close it; a dead tank closes it (death is the only auto-close; leaving
  the radius no longer closes it). It hugs the right edge under the top strip, 700 px wide at the 1080 base (`shop.drawer`; it scales with the height like the rest of the UI),
  and ends above the tank cluster (`bottom_px`), so the bottom HUD stays visible until the dock moves it. On an ultrawide window (aspect >= `drawer.wide_aspect`) it widens to 1190 px and
  gets a **detail column** (the hovered / clicked row: chips, numbers, XP and gold fee against what you have, the verdict) with a "fitted now" block (hull, configuration, gun, loaded
  round, the carried items by name, and their summed stat bonuses on a line of their own).
- **Look**: the faction skin's menu panel and fonts ([`HudSkin`](../../game/ui/hud_skin.gd)), gold / XP in the skin's number field, state colours as before (blue fitted, green owned, gold
  buyable, grey locked, dark outlined `refused`). Tabs Tanks / Upgrades / Items; every row is a **dense two-line ledger row**: name + chips (role, provenance tag) over the numbers,
  state, XP / gold cost and a state chip (Buy / Equip / Load / Switch / Sell) on the right. Tanks: by tier (`T0`..), role chip, price or state, "later: ..." lines for unbuilt families, the
  two-click Sell under an owned tank you do not drive (same rule and texts as before). Upgrades: hull steps, configurations, the guns of the active configuration with their rounds
  indented. Items: recipes as kit + its two parts (half cells) + the upgraded kit, plain parts, upgrade chains, consumables, then the six inventory slots with sell; the lists scroll.
- **View only (away from the HQ)**: `ShopPanel` asks `Shop.in_range` each refresh and the mode follows the tank live. A stamp "VIEW ONLY - go back to your HQ to buy" with
  `Shop.hq_distance` ("HQ 212 m away") shows under the header, every state chip is greyed and **no row sends anything** (`ShopPanel.is_actionable`). The row colours are the sim's answer **as if
  at the HQ**: `Shop.tank_offers / tank_grid / upgrade_offers / item_offers(..., remote := false)` take a `remote` flag (default false = the real answer; true = `Shop.check` without the range test).
  The panel always asks with `remote = true`, so a gold frame = "you could buy this at the HQ now", grey with "need N more" otherwise; the real check still refuses the command.
- **Refusal footer (B288)**: hovering a refused row, or clicking it (the click outlines the row and keeps the footer until another click or tab), writes "CAN'T BUY  <name>: <reason> . <what is missing>" in the
  drawer's footer: the reason is the sim's (`hud.json` `shop.reasons`), the detail is "gold 1250 / 1300", "Tank XP 45 / 60" or "HQ 212 m away" (`shop.footer`; [`ShopModel.refusal`](../../game/ui/shop_model.gd)).
  An action the sim would allow at the HQ gets the real check's `out_of_range`. Nothing is invented: no reason without a sim answer.
- **Compare deltas (B321)**: each Upgrades row shows what it changes **against what is fitted / loaded now** (hull steps against the fitted step, configurations / guns against the fitted gun with its
  **loaded round**, rounds against the loaded round; green better, red worse, "same as fitted"); the fitted / loaded node shows its own numbers (and "- <round> loaded" when not the standard round).
  `UpgradeTree` rows carry `parts` for it (`numbers` stays the absolute text). The gun name "10.5 cm howitzer (game fit)" stays whole on one line (the role is a chip).
- **B295 shop part**: a configuration name with arrows ("3.7 cm KwK 36 -> 5 cm KwK 39 L/60", "M36 Jackson (3-inch -> 90 mm M3)") shows as its title plus a "guns: a, b" line
  ([`ShopModel.split_arrow`](../../game/ui/shop_model.gd); the data names are unchanged); buying or switching a tank toasts "Now driving <tank>" (`EconomyHud`, `hud.json` `economy.texts.now_driving`).
- **Input while it is open** is in [controls_camera](controls_camera.md#shop-drawer-input-shop-redesign-2026-12-06). Screenshots: `--open-shop=1` at the HQ; with `--player-at=-200,0,0` (lanes_03, 100 m from the HQ) it opens view only.
- **Not done**: keyboard navigation of the rows (no free keys: 1-6 are the item keys, Tab is taken), the XP bars of the A mockup, a tank thumbnail per row.
- Tests: `tests/unit/test_shop_drawer.gd` (names, refusal words, deltas, view only, footer, live mode switch, toast), `tests/sim/test_shop.gd` (`remote` flag), `test_upgrade_tree.gd`, `test_shop_view.gd`, `test_shop_items_view.gd`.

### lanes_03 v2 front line and structure scaling (2026-12-08)

Built for the [lanes_03 v2 proposal](../proposals/map_lanes_03_v2.md) (David approved 2026-12-08); numbers are `estimated`
([stats](../proposals/maps/lanes_03v2_pillbox_stats.md)). Code: [`Depots`](../../sim/units/depots.gd), [`MatchWorld`](../../sim/units/match_world.gd),
[`Structures`](../../sim/units/structures.gd), [`Shells`](../../sim/combat/shells.gd) `_damage_unit`, [`ShotPreview`](../../sim/combat/shot_preview.gd); data keys in
[data/README](../../data/README.md#unitsidjson-and-rulesmatchjson-match-core). Tests: `tests/sim/test_front_line.gd`, `tests/sim/test_structure_scaling.gd`,
`tests/sim/test_unit_hull_clear.gd` (wave vehicles and the 540-obstacle map: the box prefilter of `Collision.unit_hull_clear` equals the SAT, edge and corner cases), `tests/sim/test_bot_front_line.gd` (the bots'
group siege), `tests/unit/test_forest_view.gd`, `tests/unit/test_front_line_view.gd` (view), `tests/unit/test_match_batch.gd` (the front-line batch metrics: gate kills, unlocks, `locked_ring_s`).

- **Front pillbox** = a map `bunker` objective with `gates: ["<depot id>", ...]` (depots of the **same team**; validator checks the ids, no duplicates, and that `gates` and the label go together on a map). Label `Front pillbox` maps to the unit
  `front_pillbox` through `rules/match.json structures.labels`; gold is that of a `bunker` (`wave_gold.bunker`).
- **Depot lock.** `MatchWorld.setup` gives each depot `DepotState.gate_units` (the unit ids of the front pillboxes naming it). Every tick `Depots.step` sets `DepotState.locked` =
  at least one of them is alive **and belongs to the depot's owner** (`gates_alive` counts them; a depot without gates is never locked; a team that holds the depot again never
  meets its own gates). While locked the enemy tanks in the ring count as nobody: no capture progress, existing progress decays at `capture_decay_per_s`, the owner's presence changes
  nothing. A depot unlocks the tick its last gate dies (the shell phase comes first) and then captures as usual (`capture_s` of presence).
- **Events.** `depot_lock {depot, owner, locked, gates_alive}` at the first tick for a locked depot (none for an unlocked one) and whenever `locked` or `gates_alive` changes.
  The "capture refused" message is **folded into `capture_progress`**: while an enemy tank stands in a locked ring its `state` is `locked` (sent on the change and every
  `progress_event_s`, like `capturing`; `tanks` = the blocked tanks) and every `capture_progress` carries `locked` and `gates_alive`. (One throttled stream, no extra event type.)
  `locked`, `gates_alive`, `lock_reported` and `gate_units` are in the state hash only for a depot that has gates.
- **Never flips.** `MatchWorld` leaves bunkers with `gates` out of the depot pairing (nearest free same-team bunker within `bunker_max_m`); a capture flips only the paired depot pillbox.
- **`tank_damage_mult`** (structure unit files, (0, 1], default 1): `Shells._damage_unit` multiplies the base damage by it when `shell.owner >= 0` (a tank's shell: direct hit,
  deployed howitzer splash), before spread and `Armour.resolve`; wave unit shells (`owner` -1) are unchanged. `ShotPreview._unit_result` mirrors it for a structure target.
  `BotUnitGun.structure_hit_damage` / `hurts` compare the tank's gun with the plate **without** it (a bot judges whether its gun pens, not how much the structure absorbs; with it the bots
  would stop firing). Live values: `front_pillbox` 0.5, `at_bunker` 0.75, `pillbox` and `hq` none.
- **Time scaling** (`scaling {step_s, max_steps, hp_pct, damage_pct, pen_pct}` on a structure unit): `Structures.step` runs in `Match.step` just before `UnitFire`. At every match tick
  `t > 0` with `t % roundi(step_s x tick_hz) == 0` each **living** structure with scaling and `step < max_steps` takes a step: `step += 1`; `max_hp = roundi(base_hp x (1 + hp_pct/100 x step))`;
  `hp = roundi(hp x new_max / old_max)` (at least 1); `UnitState.damage_mult = 1 + damage_pct/100 x step`; `UnitState.pen_mult = 1 + pen_pct/100 x step`. Both factors are copied to the
  structure's shells by `UnitFire` (`ShellState.damage_mult`, new `ShellState.pen_mult`; `Shells._hit_tank` / `_damage_unit` use `gun.pen_of(ammo) x shell.pen_mult`). No rng, no clock; rubble never
  steps; a flipped depot pillbox keeps its step (it steps on). Event `structure_stepped {unit, objective, team, step, max_hp, hp, damage_mult, pen_mult}`. Hash: `step`, `max_hp`,
  `pen_mult` of a unit only while `step > 0`, `pen_mult` of a unit shell only while not 1, so a match that never reaches the first step (300 s) hashes as before.
  Live: `pillbox` 300 s / 4 steps / hp 60 / damage 30 / pen 30 %, `at_bunker` 25 / 15 / 10, `front_pillbox` 15 / 10 / 0, `hq` none (stats table in the proposal).
- **Map schema**: obstacle `look` `forest` (a `high` convex poly, drawn as woods; the sim treats it as any high obstacle) and the objective key `gates`.
- **Built on top**: the bots' group siege of the front pillboxes ([ai_and_balance](ai_and_balance.md#match-bots-on-the-front-line-lanes_03-v2-adr-0062-2026-12-08));
  the HUD / minimap lock display, the structure step numeral and cue, and the forest view ([art_style](art_style.md#forest-blocks-and-trees-at-real-size-2026-12-08)).
- **Live tuning (interim, 2026-12-09)**: `front_pillbox` hp **600** and the bots' `gate_group_min` **1**. In live 3v3 batches at hp 1750 / 1200 no
  front pillbox fell in 25 min; at 600 + group 1 the first fall came at 7.9-15.4 min (median 11.3), depots rarely unlocked and **no match ended in 25 min**
  (waves park just outside the lane pillbox's range; only the AT half-track hurts it; tier 2 guns arrive at ~7.7 min). Merged so David can play it;
  the rule change (options A-E) is his open decision ([STATUS](../STATUS.md), [balance report](../proposals/maps/lanes_03v2_balance_live.md)).

### Wave roles (ADR 0063)

Sim + data (task `wave-roles`, 2026-12-09); the lane-vs-lane wave batch, the balancer pass and the models follow ([ADR 0063](../decisions/0063-wave-roles-siege-autocannons.md) "Order"). Every number is a first guess (`estimated`).

**Rules (all optional data keys; with none of them present behaviour and event logs are exactly as before):**
- `weapon.structure_damage_mult` (unit file, > 0, default 1): the shell of that unit does this factor of damage to a bunker / HQ, direct hit and splash. The structure's own `tank_damage_mult` scales tank shells only (`shell.owner >= 0`); a unit shell gets only this factor, never both (`Shells._damage_unit`; copied onto `ShellState.structure_damage_mult` at the shot, hashed only when not 1). `ShotPreview` mirrors tank shells only and needs nothing.
- **Splash on a unit gun**: top-level `splash_radius_m` + `splash_damage_frac` in `weapon.gun` (`GunDef.from_dict`; a tank gun still gets splash only from `deployed`), needs `default_ammo` `he` (`ammo.he.pen_mm`); it goes through `Shells._splash` (enemy tanks, wave units, structures; no friendly splash; the directly hit target takes no splash on top).
- **Magazine**: `weapon.gun.magazine {rounds, interval_s}` is honoured by `UnitFire` like the tank rule (ADR 0033): `UnitState.mag_left`, `interval_s` between rounds, `reload_s` after the last (a full clip then); each round makes its own two rng draws; `mag_left` is hashed only for a magazine gun. A gun without `magazine` fires as before.
- **Reach past own sight**: `weapon.reach_past_sight` true lets `max_range_m` exceed `sight_m` and the 50 m tank sight (the validator skips the range-vs-sight check for it; any other unit keeps the ADR 0045 rule). The wave brain was already team-vision based: a target (tank, wave unit, **structure**) is picked only from `Vision.team_visible_units` / `team_visible_enemies`, so a siege alone beyond its sight does not fire at a pillbox and does with a team-mate (tank or wave unit) that sees it (`tests/sim/test_wave_roles.gd`). When the team loses sight the target stays until the next think (up to `think_s`, 0.5 s), as for any wave unit.
- `weapon.stop_range_frac` (0 < x <= 1) replaces `brain.stop_range_frac` for that unit (siege 0.95: it stops at ~its reach from a seen target).
- `weapon.target_priority`: the classes `vehicle`, `structure` (bunkers, the HQ right after them and only while damageable), `tank` in the unit's order (unlisted ones follow in the default order); within a class nearest first, then lowest id. Absent = vehicle, bunker, hq, tank as before (`UnitDef.target_rank`, `WaveBrain._pick`).
- **Composition** entries gain `from_s` (default 0), `until_s` (default none) = match time of the wave's spawn tick, in when `from_s <= t < until_s`, and `wave_offset` k (`0 <= k < every_n_waves`): the entry comes on the 1-based waves `w` with `w % n == k` (0 = every n-th wave as before; 2 = the 2nd, 5th, ...). Not on `wave_growth`.
- New kinds / slots `fast`, `autocannon`, `light_siege`, `heavy_siege` (`UnitDef.KIND_*`, validator `UNIT_KINDS` / `_MATCH_SLOTS`); `halftrack` and `truck` stay in `sides` and have unit files, in no composition. `economy.json wave_gold` gets the four kinds; `ai/match.json unit_priority` puts the siege first.
- **Slot parity** is validated: `rules/match.json identical_slots: true` makes `DataDB` compare the two sides' unit files of every slot any composition / growth / super wave (top level or profile) uses (everything but id, name, side, historical, note, source, estimated, refs, gun name, caliber, ammo reference tables). It is a flag so that the frozen `data_snapshot` (old, unequal numbers) stays valid. A used slot also needs its `sides` entries and `wave_gold`.

**Composition as built** (`rules/match.json`): normal = fast 1, armoured car 1, autocannon 2 (growth +1 per 300 s, max +3) every wave; AT half-track every 3rd wave (3, 6, ...); light siege every 3rd wave offset 2 (2, 5, ...); heavy siege every 3rd wave offset 1 (1, 4, 7, ...) from 420 s (first one: wave 16 at 480 s; light: wave 10 at 480 s); super waves add an autocannon and an AT half-track. `light` = fast 1, armoured car 1, autocannon 1 (growth +1 per 600 s, max +1), the same AT / siege entries, super adds one autocannon.

**Numbers per slot** (identical on both sides; hp, plates front/side/rear/roof, speed m/s, sight m; gun: damage, pen mm, range m, reload s, shell speed m/s, dispersion base/moving deg):

| Slot (DE / US) | hp | armour | speed | sight | weapon |
|---|---|---|---|---|---|
| `fast` (kubelwagen / willys_jeep) | 100 | 6/4/4/3 | 12 | 45 | MG: dmg 4, pen 12, range 35, reload 0.2, 600, disp 1.0/1.0 |
| `armoured_car` (sdkfz222 / m8_greyhound) | 200 | 16/9/9/6 | 9 | 45 | dmg 30, pen 36, range 38, reload 1.5, 480, disp 0.6/1.0 |
| `autocannon` (sdkfz251_17 / m15a1) | 160 | 14/8/8/3 | 7.5 | 45 | dmg 15, pen 32, range 40, magazine 5 x 0.25 s, mag reload 3.0, 550, disp 0.8/1.2; structure x0.5; priority vehicle, tank, structure |
| `at_halftrack` (sdkfz251_22 / t48_gmc) | 130 | 12/7/7/3 | 7 | 45 | dmg 90, pen 100, range 40, reload 3.5, 240, disp 0.5/2.0, deploy 3 s, arc 40, traverse 20; priority tank, vehicle, structure |
| `light_siege` (sdkfz251_9 / m3_75_hmc) | 150 | 12/7/7/3 | 7 | 42 | HE: dmg 60, pen 30, range 62, reload 5, 250, disp 0.6/2.0, splash 5 m x0.6; structure x4.0; stop 0.95; priority structure, vehicle, tank; arc 90 |
| `heavy_siege` (maultier_pzw42 / cckw_rocket) | 140 | 5/3/3/3 | 7 | 42 | HE rockets: dmg 40, pen 20, range 65, magazine 8 x 0.3 s, mag reload 15, 170, disp 2.5/1.0, splash 6 m x0.7; structure x3.0; stop 0.95; priority structure, vehicle, tank; arc 120 |

Shapes (mean of the two real vehicles) and muzzle data are identical per slot too. HE rule check: an HE round that does not penetrate does at least `he_min_mult` (30 %) of its damage, so a siege HE hit (pen 30 / 20) on a 60 mm pillbox plate is a partial hit for 30 % x its `structure_damage_mult`: never 0 (light siege 60 x 0.3 x 4.0 = 72 per direct hit), no rule change was needed. No sim rule reads a unit gun's `caliber_mm` (only `game/` fx and audio do), so it may differ per side.

**Balancer pass (2026-12-10, `tools/batch.sh waves`, ~2 h):** mirror rosters 48.5-50.1 % (all inside the CI; per lane
lopsided, B356); sides roster Germany 48 %; waves without siege never took a front pillbox in 15 min; with the siege
and nothing opposing, the first front pillbox fell at 695 s (wave 12) with the first guesses and at 561 s with the chosen
values (light siege `structure_damage_mult` 3.0 -> 4.0, heavy siege `from_s` 540 -> 420); equal waves wipe each other at
the centre, so in a mirror nobody reaches a pillbox; a parked/bot tier 0-1 defender dies 0.10-0.22 times per minute;
the HQ never fell to waves alone in 20 min (`--hq-open on`). Wave gold lowered to fast 30, autocannon 70,
light_siege 120, heavy_siege 150 (a whole light wave pays ~612, the old one 443). 3v3 bot match on lanes_03 (12 runs,
25 min): 0 ended before and after (first front pillbox fall median 764 s / 847 s; STATUS baseline 678 s), B357.
